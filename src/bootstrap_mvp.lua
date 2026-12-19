-- Compiled after local module declarations by tools/build_mvp.py.
-- Layered V0.1 add-on: unlock is in DB; this file reconciles Diaochan,
-- settlement-free survival (reusing 190E's regionless bundle), independence
-- and war with Dong Zhuo after 190E's own start has run.
local env = getfenv(1)
local config = fgll_config
local mvp = config.mvp
local adapter = fgll_mvp_adapter(env)
local state_codec = fgll_state
local character_guard = fgll_character_guard
local diplomacy_reconcile = fgll_diplomacy_reconcile
local landless_survival = fgll_landless_survival
local start_guard = fgll_start_guard

local TAG = '[FGLL 190 MVP]'
local runtime = {first_tick = false, listener_registered = false, bootstrap_armed = false,
                 bootstrap_running = false, incident_running = false}

local function log(message)
    local line = TAG .. ' ' .. tostring(message)
    if type(env.ModLog) == 'function' then
        local ok = pcall(env.ModLog, line)
        if ok then return end
    end
    if type(env.out) == 'function' then pcall(env.out, line) end
end

local companion_spec = nil
for _, spec in ipairs(mvp.characters) do
    if spec.role == 'companion' then companion_spec = spec end
end

local function player_session()
    local ok, session = pcall(adapter.session, config)
    if not ok or type(session) ~= 'table' then
        return nil, 'session_query_failed:' .. tostring(session)
    end
    if session.campaign ~= config.campaign then
        return nil, 'wrong_campaign:' .. tostring(session.campaign)
    end
    if session.multiplayer then return nil, 'multiplayer_unsupported' end
    if session.local_faction ~= config.faction then
        return nil, 'target_not_player:' .. tostring(session.local_faction)
    end
    return session
end

local function character_plan(snapshot, spec, allow_create)
    if spec == nil then return {action = 'block', reason = 'spec_missing'} end
    local entry = snapshot.characters[spec.template]
    return character_guard.plan(config.faction, entry,
        allow_create == true and spec.allow_create == true)
end

local function diplomacy_spec()
    return {
        target = config.faction,
        enemy = config.enemy,
        independence_deal = mvp.diplomacy.independence_deal,
        independence_target = mvp.diplomacy.independence_target,
    }
end

local function survival_spec()
    return {
        bundle = mvp.survival.regionless_bundle,
        duration = mvp.survival.duration,
        apply_if_missing = mvp.survival.apply_if_missing_at_start == true,
    }
end

local function guard_config()
    return {faction = config.faction, enemy = config.enemy, mvp = mvp}
end

local function load_state()
    local info = adapter.load_state(config)
    if info.error then return nil, 'state_read_failed:' .. tostring(info.error) end
    if not info.exists then
        return {state = state_codec.new(mvp.state.version), raw_exists = false}
    end
    if info.invalid then return nil, 'state_invalid_type:' .. tostring(info.invalid) end
    local state, ok, reason = state_codec.parse(info.raw, mvp.state.version)
    if not ok then return nil, tostring(reason) end
    return {state = state, raw_exists = true}
end

local function persist(state)
    local raw, err = state_codec.serialize(state)
    if not raw then
        log('BLOCKER state_serialize_failed:' .. tostring(err))
        return false
    end
    local ok, save_err = pcall(adapter.save_state, config, raw)
    if not ok then
        log('BLOCKER state_save_failed:' .. tostring(save_err))
        return false
    end
    return true
end

-- Apply one character plan and confirm the post-condition from a fresh scan.
local function apply_character_plan(snapshot, spec, plan)
    if plan.action == 'none' then return true, 'already_in_faction' end
    if plan.action == 'block' then return false, plan.reason end
    if plan.action == 'move' then
        local ok, err = adapter.move_character(config, spec.template)
        if not ok then return false, 'move_failed:' .. tostring(err) end
        local after = adapter.snapshot(config)
        if after.error then return false, 'post_move_snapshot_failed:' .. tostring(after.error) end
        local check = character_guard.plan(config.faction, after.characters[spec.template], false)
        if check.action ~= 'none' or check.reason ~= 'already_in_faction' then
            return false, 'move_not_confirmed:' .. tostring(check.reason)
        end
        return true, 'moved'
    end
    if plan.action == 'create' then
        local ok, err = adapter.create_character(config, spec)
        if not ok then return false, 'create_failed:' .. tostring(err) end
        local after = adapter.snapshot(config)
        if after.error then return false, 'post_create_snapshot_failed:' .. tostring(after.error) end
        local check = character_guard.plan(config.faction, after.characters[spec.template], false)
        if check.action ~= 'none' or check.reason ~= 'already_in_faction' then
            return false, 'create_not_confirmed:' .. tostring(check.reason)
        end
        return true, 'created'
    end
    return false, 'unknown_action:' .. tostring(plan.action)
end

-- Read-only verification. Never mutates model state or saved state; opening
-- outcomes recorded at bootstrap are historical and may legitimately change
-- during play (peace, captured settlements, character death).
local function run_verify(reason)
    local session, gate_err = player_session()
    if not session then
        log('SKIP verify reason=' .. tostring(reason) .. ' blocker=' .. tostring(gate_err))
        return
    end
    local loaded, state_err = load_state()
    if not loaded then
        log('BLOCKER verify_state reason=' .. tostring(reason) .. ' detail=' .. tostring(state_err))
        return
    end
    local snapshot = adapter.snapshot(config)
    if snapshot.error then
        log('BLOCKER verify_snapshot_incomplete:' .. tostring(snapshot.error))
        return
    end
    local assessment = start_guard.evaluate(guard_config(), snapshot)
    for _, blocker in ipairs(assessment.blockers) do
        log('VERIFY_NOTE ' .. tostring(blocker))
    end
    local state_text = 'absent'
    if loaded.raw_exists then state_text = tostring(state_codec.serialize(loaded.state)) end
    local target = snapshot.target or {}
    log('VERIFY reason=' .. tostring(reason) .. ' turn=' .. tostring(session.turn)
        .. ' state=' .. state_text
        .. ' regions=' .. tostring(target.regions)
        .. ' bundle=' .. tostring(target.regionless_bundle)
        .. ' vassal_master=' .. tostring(snapshot.diplomacy.vassal_master)
        .. ' at_war=' .. tostring(snapshot.diplomacy.at_war)
        .. ' opening_ready=' .. tostring(assessment.ready))
end

-- Retain Diaochan for Lu Bu when the Dong Zhuo chain incident fires.
local function run_incident(incident)
    if runtime.incident_running then return end
    runtime.incident_running = true
    local ok, err = pcall(function()
        local session, gate_err = player_session()
        if not session then
            log('SKIP incident blocker=' .. tostring(gate_err))
            return
        end
        if companion_spec == nil then
            log('BLOCKER incident_companion_spec_missing')
            return
        end
        local loaded, state_err = load_state()
        if not loaded then
            log('BLOCKER incident_state detail=' .. tostring(state_err))
            return
        end
        local state = loaded.raw_exists and loaded.state or nil
        local snapshot = adapter.snapshot(config)
        if snapshot.error then
            log('BLOCKER incident_snapshot_incomplete:' .. tostring(snapshot.error))
            return
        end
        local plan = character_plan(snapshot, companion_spec, true)
        if plan.action == 'none' then
            log('INCIDENT retain incident=' .. tostring(incident) .. ' companion=already_in_faction turn='
                .. tostring(session.turn))
        elseif plan.action == 'block' then
            log('BLOCKER incident_companion_blocked:' .. tostring(plan.reason))
        else
            local applied, result = apply_character_plan(snapshot, companion_spec, plan)
            if applied then
                log('INCIDENT retain incident=' .. tostring(incident) .. ' companion=' .. tostring(result)
                    .. ' turn=' .. tostring(session.turn))
            else
                log('BLOCKER incident_companion_failed:' .. tostring(result))
            end
        end
        if state then
            state.incident_count = (state.incident_count or 0) + 1
            state.last_incident_turn = session.turn
            local after = adapter.snapshot(config)
            if after.error then
                state.last_incident_result = 'blocked'
                log('BLOCKER incident_post_snapshot_incomplete:' .. tostring(after.error))
            else
                local check = character_plan(after, companion_spec, false)
                state.last_incident_result = (check.action == 'none') and 'ok' or 'blocked'
            end
            persist(state)
            log('END incident state=' .. tostring(state_codec.serialize(state)))
        end
    end)
    if not ok then log('BLOCKER incident_unexpected_error:' .. tostring(err)) end
    runtime.incident_running = false
end

-- One-time opening bootstrap. No mutation before all plans/preflight pass.
local function run_bootstrap(reason)
    if runtime.bootstrap_running then return end
    runtime.bootstrap_running = true
    local ok, err = pcall(function()
        local session, gate_err = player_session()
        if not session then
            log('SKIP bootstrap reason=' .. tostring(reason) .. ' blocker=' .. tostring(gate_err))
            return
        end
        if session.turn ~= 1 then
            log('SKIP bootstrap turn=' .. tostring(session.turn) .. ' requires_new_campaign_turn_1')
            return
        end
        local loaded, state_err = load_state()
        if not loaded then
            log('BLOCKER bootstrap_state detail=' .. tostring(state_err))
            return
        end
        if loaded.raw_exists then
            log('SKIP bootstrap existing_state version=' .. tostring(loaded.state.version))
            run_verify('existing_state')
            return
        end
        local state = loaded.state
        local snapshot = adapter.snapshot(config)
        if snapshot.error then
            log('BLOCKER snapshot_incomplete:' .. tostring(snapshot.error))
            return
        end

        local preflight = start_guard.preflight(guard_config(), snapshot)
        local dip_plan = diplomacy_reconcile.plan(diplomacy_spec(), snapshot)
        local companion_plan = character_plan(snapshot, companion_spec, true)
        local survival_plan = landless_survival.plan(survival_spec(), snapshot)

        local blockers = {}
        for _, blocker in ipairs(preflight.blockers) do blockers[#blockers + 1] = blocker end
        for _, blocker in ipairs(dip_plan.blockers) do blockers[#blockers + 1] = blocker end
        for _, blocker in ipairs(survival_plan.blockers) do blockers[#blockers + 1] = blocker end
        if companion_plan.action == 'block' then
            blockers[#blockers + 1] = 'companion:' .. tostring(companion_plan.reason)
        end
        if #blockers > 0 or not preflight.ready or not dip_plan.ready
                or survival_plan.action == 'block' then
            for _, blocker in ipairs(blockers) do log('BLOCKER preflight ' .. tostring(blocker)) end
            log('END bootstrap applied=false ready=false reason=preflight_blocked')
            return
        end

        log('BEGIN bootstrap reason=' .. tostring(reason) .. ' turn=' .. tostring(session.turn)
            .. ' state_version=' .. tostring(mvp.state.version))
        state.version = mvp.state.version
        state.bootstrap_turn = session.turn
        local blocked = false

        -- 1. Diaochan: move from another court or create only if never created.
        local companion_ok, companion_result = apply_character_plan(
            snapshot, companion_spec, companion_plan)
        log('STEP companion action=' .. tostring(companion_plan.action)
            .. ' ok=' .. tostring(companion_ok) .. ' result=' .. tostring(companion_result))
        if companion_ok then
            state.diaochan = 'ok'
        else
            state.diaochan = 'blocked'
            blocked = true
            log('BLOCKER companion_apply_failed:' .. tostring(companion_result))
        end

        -- 2. Settlement-free survival: reuse 190E's regionless free-force bundle.
        if not blocked then
            if survival_plan.action == 'none' then
                state.survival = 'ok'
                log('STEP survival action=none bundle=' .. tostring(survival_plan.reason))
            else
                local applied, detail = adapter.apply_effect_bundle(config, survival_plan)
                log('STEP survival action=apply applied=' .. tostring(applied)
                    .. ' detail=' .. tostring(detail))
                local after = adapter.snapshot(config)
                if after.error then
                    state.survival = 'blocked'
                    blocked = true
                    log('BLOCKER survival_snapshot_failed:' .. tostring(after.error))
                elseif after.target.regionless_bundle ~= true then
                    state.survival = 'blocked'
                    blocked = true
                    log('BLOCKER survival_bundle_not_applied')
                else
                    state.survival = 'ok'
                end
            end
        else
            state.survival = 'blocked'
        end

        -- 3. Independence from Dong Zhuo, then war. Stop at first failure.
        if not blocked then
            local dip_blocked = false
            for _, step in ipairs(dip_plan.steps) do
                if step.action == 'break_vassalage' then
                    local applied, detail = adapter.break_vassalage(config, step)
                    log('STEP break_vassalage applied=' .. tostring(applied) .. ' detail=' .. tostring(detail))
                    local after = adapter.diplomacy(config)
                    if after.error then
                        state.vassalage = 'blocked'
                        dip_blocked = true
                        log('BLOCKER diplomacy_query_failed:' .. tostring(after.error))
                    elseif after.vassal_master == config.enemy then
                        state.vassalage = 'blocked'
                        dip_blocked = true
                        log('BLOCKER vassalage_not_broken')
                    elseif after.vassal_master ~= nil and after.vassal_master ~= config.faction then
                        state.vassalage = 'blocked'
                        dip_blocked = true
                        log('BLOCKER unexpected_vassal_master:' .. tostring(after.vassal_master))
                    else
                        state.vassalage = 'ok'
                    end
                elseif step.action == 'declare_war' then
                    local now = adapter.diplomacy(config)
                    if now.error then
                        state.war = 'blocked'
                        dip_blocked = true
                        log('BLOCKER diplomacy_query_failed:' .. tostring(now.error))
                    elseif now.vassal_master ~= nil then
                        state.war = 'blocked'
                        dip_blocked = true
                        log('BLOCKER vassalage_present_before_war:' .. tostring(now.vassal_master))
                    elseif now.at_war then
                        state.war = 'ok'
                    else
                        local applied, detail = adapter.declare_war(config, step)
                        log('STEP declare_war applied=' .. tostring(applied) .. ' detail=' .. tostring(detail))
                        local after = adapter.diplomacy(config)
                        if after.error then
                            state.war = 'blocked'
                            dip_blocked = true
                            log('BLOCKER diplomacy_query_failed:' .. tostring(after.error))
                        elseif after.at_war then
                            state.war = 'ok'
                        else
                            state.war = 'blocked'
                            dip_blocked = true
                            log('BLOCKER war_not_confirmed')
                        end
                    end
                end
                if dip_blocked then break end
            end
            if state.vassalage == nil then
                state.vassalage = (snapshot.diplomacy.vassal_master == nil) and 'ok' or 'blocked'
            end
            if state.war == nil then
                state.war = (snapshot.diplomacy.at_war == true) and 'ok' or 'blocked'
            end
            if dip_blocked then blocked = true end
        else
            state.vassalage = 'blocked'
            state.war = 'blocked'
        end

        state.reconciled_turn = session.turn
        local final = adapter.snapshot(config)
        local assessment
        if final.error then
            log('BLOCKER final_snapshot_incomplete:' .. tostring(final.error))
            assessment = {ready = false, blockers = {'final_snapshot_incomplete'}}
            state.diaochan = 'blocked'
            state.survival = 'blocked'
            state.vassalage = 'blocked'
            state.war = 'blocked'
        else
            assessment = start_guard.evaluate(guard_config(), final)
            if companion_spec then
                local check = character_plan(final, companion_spec, false)
                state.diaochan = (check.action == 'none') and 'ok' or 'blocked'
            end
            local survival_check = landless_survival.evaluate(survival_spec(), final)
            state.survival = survival_check.ready and 'ok' or 'blocked'
            state.vassalage = (final.diplomacy.vassal_master == nil) and 'ok' or 'blocked'
            state.war = (final.diplomacy.at_war == true) and 'ok' or 'blocked'
            for _, blocker in ipairs(assessment.blockers) do
                log('BLOCKER opening ' .. tostring(blocker))
            end
            for _, blocker in ipairs(survival_check.blockers) do
                log('BLOCKER opening_survival ' .. tostring(blocker))
            end
        end
        persist(state)
        log('END bootstrap state=' .. tostring(state_codec.serialize(state))
            .. ' ready=' .. tostring(assessment.ready))
        adapter.callback(function()
            local verify_ok, verify_err = pcall(run_verify, 'post_bootstrap')
            if not verify_ok then log('BLOCKER post_bootstrap_verify_error:' .. tostring(verify_err)) end
        end, mvp.timing.verify_delay)
    end)
    if not ok then log('BLOCKER bootstrap_unexpected_error:' .. tostring(err)) end
    runtime.bootstrap_running = false
end

local function register_incident_listener()
    if runtime.listener_registered then return end
    env.core:add_listener(
        config.namespace .. '_190_retain_companion',
        'IncidentOccuredEvent',
        function(context)
            local ok, matched = pcall(function()
                if context:incident() ~= mvp.diaochan.incident then return false end
                return player_session() ~= nil
            end)
            return ok and matched == true
        end,
        function(context)
            local ok, incident = pcall(function() return context:incident() end)
            local key = (ok and incident) or mvp.diaochan.incident
            adapter.callback(function()
                local handled, err = pcall(run_incident, key)
                if not handled then log('BLOCKER incident_callback_error:' .. tostring(err)) end
            end, mvp.timing.incident_delay)
        end,
        false
    )
    runtime.listener_registered = true
end

local function register_bootstrap_turn_listener()
    if runtime.bootstrap_armed then return end
    env.core:add_listener(
        config.namespace .. '_190_bootstrap_turn_start',
        'FactionTurnStart',
        function(context)
            local ok, matched = pcall(function()
                return context:query_model():turn_number() == 1
                    and context:faction():name() == config.faction
                    and context:faction():is_human()
            end)
            return ok and matched == true
        end,
        function(context)
            adapter.callback(function()
                local started, err = pcall(run_bootstrap, 'turn_start')
                if not started then log('BLOCKER bootstrap_callback_error:' .. tostring(err)) end
            end, mvp.timing.bootstrap_delay)
        end,
        false
    )
    runtime.bootstrap_armed = true
end

local function on_first_tick()
    if runtime.first_tick then return end
    runtime.first_tick = true
    local session, gate_err = player_session()
    if not session then
        log('SKIP first_tick blocker=' .. tostring(gate_err) .. ' (no listeners registered)')
        return
    end
    register_incident_listener()
    if session.turn == 1 then
        local loaded, state_err = load_state()
        if not loaded then
            log('BLOCKER first_tick_state detail=' .. tostring(state_err))
            return
        end
        if loaded.raw_exists then
            log('FIRST_TICK existing_state turn=1; verification only')
            adapter.callback(function()
                local verify_ok, verify_err = pcall(run_verify, 'load_existing_state')
                if not verify_ok then log('BLOCKER load_verify_error:' .. tostring(verify_err)) end
            end, mvp.timing.load_verify_delay)
        else
            register_bootstrap_turn_listener()
            log('FIRST_TICK armed turn=1 singleplayer')
        end
    else
        log('FIRST_TICK turn=' .. tostring(session.turn) .. ' loaded campaign; verification only')
        adapter.callback(function()
            local verify_ok, verify_err = pcall(run_verify, 'load_existing_campaign')
            if not verify_ok then log('BLOCKER load_verify_error:' .. tostring(verify_err)) end
        end, mvp.timing.load_verify_delay)
    end
end

env.cm:add_first_tick_callback(function()
    local ok, err = pcall(on_first_tick)
    if not ok then log('BLOCKER first_tick_unexpected_error:' .. tostring(err)) end
end)
