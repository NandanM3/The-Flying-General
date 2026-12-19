-- V0.2.5 ordered opening (diagnostic candidate). Runs once on turn 1 for the
-- human Gao Gan host before the shared bootstrap. Same fail-closed order as
-- V0.2.4: leader -> force -> companions -> independence -> war -> landless
-- support -> active-force gate -> settlement transfer -> final verification.
--
-- Change from V0.2.4: after requesting Lu Bu's force the opening no longer
-- aborts if the force is not visible in the same tick. It polls with
-- cm:callback (bounded) and continues only once the force is confirmed. Every
-- stage also emits read-only PROBE lines, and the host treasury is logged at
-- the start of the first few player turns, so one manual run shows exactly
-- where the opening stops and what the treasury does.
local fgll_v025_env = getfenv(1)
local fgll_v025_config = fgll_config
local fgll_v025_mvp = fgll_v025_config.mvp
local fgll_v025_host = fgll_v025_mvp.host_transition
local fgll_v025_opening = fgll_v025_mvp.opening

if fgll_v025_host and fgll_v025_opening then
    local fgll_v025_adapter = fgll_mvp_adapter(fgll_v025_env)
    local fgll_v025_opening_adapter = fgll_opening_adapter(fgll_v025_env)
    local fgll_v025_character_guard = fgll_character_guard
    local fgll_v025_diplomacy = fgll_diplomacy_reconcile
    local fgll_v025_start_guard = fgll_start_guard
    local fgll_v025_opening_sequence = fgll_opening_sequence
    local fgll_v025_running = false
    local fgll_v025_done_this_session = false
    local fgll_v025_timing = fgll_v025_mvp.timing or {}
    local fgll_v025_poll_delay = fgll_v025_timing.force_poll_delay or 0.5
    local fgll_v025_poll_attempts = fgll_v025_timing.force_poll_attempts or 8

    local function fgll_v025_log(message)
        -- Drop Lua chunk positions ('[string "..."]:123: ') so lines stay short
        -- and identical between builds; the error text itself is kept.
        local text = tostring(message):gsub('%[string ".-"%]:%d+: ', '')
        local line = '[FGLL 190 V025 HOST] ' .. text
        if type(fgll_v025_env.ModLog) == 'function' then
            local ok = pcall(fgll_v025_env.ModLog, line)
            if ok then return end
        end
        if type(fgll_v025_env.out) == 'function' then pcall(fgll_v025_env.out, line) end
    end

    local function fgll_v025_leader_template()
        for _, spec in ipairs(fgll_v025_mvp.characters) do
            if spec.role == 'leader' then return spec.template end
        end
    end

    -- Read-only state line; a failing probe never affects the opening.
    local function fgll_v025_probe(stage)
        local ok, text = pcall(fgll_v025_opening_adapter.probe,
            fgll_v025_config, fgll_v025_leader_template())
        fgll_v025_log('PROBE stage=' .. tostring(stage) .. ' '
            .. (ok and tostring(text) or ('probe_error=' .. tostring(text))))
    end

    local function fgll_v025_diplomacy_spec()
        return {
            target = fgll_v025_config.faction,
            enemy = fgll_v025_config.enemy,
            independence_deal = fgll_v025_mvp.diplomacy.independence_deal,
            independence_target = fgll_v025_mvp.diplomacy.independence_target,
        }
    end

    -- Runs fn inside pcall. Any error is logged as the single opening BLOCKER
    -- and releases the running flag. fn returns 'pending' to keep it held.
    local function fgll_v025_guarded(stage, fn)
        local ok, result = pcall(fn)
        if not ok then
            fgll_v025_log('BLOCKER host_prepare ' .. tostring(result))
            fgll_v025_probe('blocked_at_' .. tostring(stage))
            fgll_v025_running = false
            return
        end
        if result ~= 'pending' then fgll_v025_running = false end
    end

    -- Steps 3-10, identical in order and checks to V0.2.4.
    local function fgll_v025_after_force(ctx)
        local leader_spec, companion_specs = ctx.leader_spec, ctx.companion_specs
        local required_templates, dip_plan = ctx.required_templates, ctx.dip_plan

        -- 3. Place required companions in the host and verify attachment.
        for _, spec in ipairs(companion_specs) do
            local placed, place_detail = fgll_v025_opening_adapter.ensure_character_in_host(
                fgll_v025_config, spec)
            fgll_v025_log('STEP place_character role=' .. tostring(spec.role)
                .. ' ok=' .. tostring(placed) .. ' result=' .. tostring(place_detail))
            if not placed then
                error('character_place_failed:' .. tostring(spec.role)
                    .. ':' .. tostring(place_detail))
            end
            local attached, attach_detail = fgll_v025_opening_adapter.attach_character(
                fgll_v025_config, leader_spec, spec)
            fgll_v025_log('STEP attach_companion role=' .. tostring(spec.role)
                .. ' ok=' .. tostring(attached)
                .. ' result=' .. tostring(attach_detail))
            if not attached then
                error('companion_attach_failed:' .. tostring(spec.role)
                    .. ':' .. tostring(attach_detail))
            end
        end
        fgll_v025_probe('after_companions')

        -- 4. Advanced inherited court/force cleanup is still deferred.
        fgll_v025_log('STEP transfer_unwanted_characters ok=true result=deferred_by_v025_scope')

        -- 5/6. Break Yuan Shao vassalage, then declare war on Dong Zhuo.
        for _, step in ipairs(dip_plan.steps) do
            if step.action == 'break_vassalage' then
                local broken, detail = fgll_v025_adapter.break_vassalage(
                    fgll_v025_config, step)
                fgll_v025_log('STEP break_vassalage ok=' .. tostring(broken)
                    .. ' result=' .. tostring(detail))
                if not broken then
                    error('vassalage_break_failed:' .. tostring(detail))
                end
                local after = fgll_v025_adapter.diplomacy(fgll_v025_config)
                if after.error then
                    error('diplomacy_query_failed:' .. tostring(after.error))
                end
                if after.vassal_master ~= nil then
                    error('vassalage_break_not_confirmed:'
                        .. tostring(after.vassal_master))
                end
            elseif step.action == 'declare_war' then
                local now = fgll_v025_adapter.diplomacy(fgll_v025_config)
                if now.error then
                    error('diplomacy_query_failed:' .. tostring(now.error))
                end
                if now.vassal_master ~= nil then
                    error('vassalage_present_before_war:'
                        .. tostring(now.vassal_master))
                end
                if now.at_war ~= true then
                    local war_ok, detail = fgll_v025_adapter.declare_war(
                        fgll_v025_config, step)
                    fgll_v025_log('STEP declare_war ok=' .. tostring(war_ok)
                        .. ' result=' .. tostring(detail))
                    if not war_ok then error('war_failed:' .. tostring(detail)) end
                    local after = fgll_v025_adapter.diplomacy(fgll_v025_config)
                    if after.error or after.at_war ~= true then
                        error('war_not_confirmed')
                    end
                else
                    fgll_v025_log('STEP declare_war ok=true result=already_at_war')
                end
            end
        end
        local dip_check = fgll_v025_adapter.diplomacy(fgll_v025_config)
        if dip_check.error then
            error('diplomacy_query_failed:' .. tostring(dip_check.error))
        end
        if dip_check.vassal_master ~= nil then
            error('vassalage_break_not_confirmed:' .. tostring(dip_check.vassal_master))
        end
        if dip_check.at_war ~= true then error('war_not_confirmed') end
        fgll_v025_probe('after_diplomacy')

        -- 7. Reuse 190E's regionless free-force bundle and opening funds.
        local bundle_ok, bundle_detail = fgll_v025_opening_adapter.ensure_regionless(
            fgll_v025_config)
        fgll_v025_log('STEP apply_landless_support ok=' .. tostring(bundle_ok)
            .. ' result=' .. tostring(bundle_detail))
        if not bundle_ok then error('survival_failed:' .. tostring(bundle_detail)) end
        local funds_ok, funds_detail = fgll_v025_opening_adapter.ensure_treasury(
            fgll_v025_config)
        fgll_v025_log('STEP funds ok=' .. tostring(funds_ok)
            .. ' result=' .. tostring(funds_detail))
        if not funds_ok then error('funds_failed:' .. tostring(funds_detail)) end

        -- 8. Verify Lu Bu's active force and required attachments before transfer.
        local active_ok, active_detail = fgll_v025_opening_adapter.verify_active_force(
            fgll_v025_config, required_templates)
        fgll_v025_log('STEP verify_active_force ok=' .. tostring(active_ok)
            .. ' result=' .. tostring(active_detail))
        if not active_ok then
            error('active_force_failed:' .. tostring(active_detail))
        end

        local before_transfer = fgll_v025_adapter.snapshot(fgll_v025_config)
        if before_transfer.error then
            error('pre_transfer_snapshot_failed:' .. tostring(before_transfer.error))
        end
        if (before_transfer.target.regions or 0) > 0 then
            local gate = fgll_v025_opening_sequence.may_transfer_final_region(
                before_transfer, required_templates, leader_spec.template,
                fgll_v025_mvp.survival.regionless_bundle)
            if not gate.ready then
                error('transfer_gate_blocked:' .. table.concat(gate.blockers, ','))
            end
            -- 9. Transfer settlements only after the active-force gate passes.
            local transferred, transfer_detail =
                fgll_v025_opening_adapter.transfer_regions_to_recipient(
                    fgll_v025_config, fgll_v025_host.recipient, required_templates)
            fgll_v025_log('STEP transfer_regions ok=' .. tostring(transferred)
                .. ' result=' .. tostring(transfer_detail))
            if not transferred then
                error('region_transfer_failed:' .. tostring(transfer_detail))
            end
        else
            fgll_v025_log('STEP transfer_regions ok=true result=already_zero_regions')
        end

        -- 10. Verify the final landless opening.
        local final_active_ok, final_active_detail =
            fgll_v025_opening_adapter.verify_active_force(
                fgll_v025_config, required_templates)
        fgll_v025_log('STEP verify_active_force_final ok=' .. tostring(final_active_ok)
            .. ' result=' .. tostring(final_active_detail))
        if not final_active_ok then
            error('active_force_failed_after_transfer:' .. tostring(final_active_detail))
        end
        local final_snapshot = fgll_v025_adapter.snapshot(fgll_v025_config)
        if final_snapshot.error then
            error('post_transition_snapshot_failed:' .. tostring(final_snapshot.error))
        end
        local assessment = fgll_v025_start_guard.evaluate({
            faction = fgll_v025_config.faction,
            enemy = fgll_v025_config.enemy,
            mvp = fgll_v025_mvp,
        }, final_snapshot)
        if not assessment.ready then
            error('post_opening_preflight:' .. table.concat(assessment.blockers, ','))
        end

        fgll_v025_env.cm:set_saved_value(
            fgll_v025_host.state_key, 'complete', fgll_v025_host.state_group)
        fgll_v025_env.cm:set_saved_value(
            fgll_v025_opening.state_key, 'complete', fgll_v025_opening.state_group)
        fgll_v025_done_this_session = true
        fgll_v025_probe('complete')
        fgll_v025_log('END host_prepare complete=true regions='
            .. tostring(final_snapshot.target.regions)
            .. ' forces=' .. tostring(final_snapshot.target.forces)
            .. ' at_war=' .. tostring(final_snapshot.diplomacy.at_war))
    end

    -- Bounded wait for an asynchronously created force. Never re-requests the
    -- force: one creation call per opening, then read-only confirmation.
    local function fgll_v025_poll_force(ctx, attempt)
        fgll_v025_env.cm:callback(function()
            fgll_v025_guarded('force_poll', function()
                local ok, detail = fgll_v025_opening_adapter.confirm_lu_bu_force(
                    fgll_v025_config, ctx.leader_spec)
                fgll_v025_log('POLL lu_bu_force attempt=' .. tostring(attempt)
                    .. '/' .. tostring(fgll_v025_poll_attempts)
                    .. ' ok=' .. tostring(ok) .. ' result=' .. tostring(detail))
                if ok then
                    fgll_v025_log('STEP confirm_lu_bu_force ok=true result=' .. tostring(detail)
                        .. ' after_polls=' .. tostring(attempt))
                    fgll_v025_probe('after_force')
                    fgll_v025_after_force(ctx)
                    return
                end
                if attempt >= fgll_v025_poll_attempts then
                    error('army_failed:lu_bu_force_not_created_after_wait:' .. tostring(detail))
                end
                fgll_v025_poll_force(ctx, attempt + 1)
                return 'pending'
            end)
        end, fgll_v025_poll_delay)
    end

    -- Preflight plus steps 1-2 (all checks identical to V0.2.4).
    local function fgll_v025_begin()
        local session = fgll_v025_adapter.session(fgll_v025_config)
        if not session or session.campaign ~= fgll_v025_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v025_config.faction
            or session.turn ~= 1 then
            fgll_v025_log('SKIP host_prepare wrong_session_or_turn')
            return
        end

        local host_marker = fgll_v025_env.cm:saved_value_exists(
            fgll_v025_host.state_key, fgll_v025_host.state_group)
        local opening_marker = fgll_v025_env.cm:saved_value_exists(
            fgll_v025_opening.state_key, fgll_v025_opening.state_group)
        if host_marker or opening_marker then
            fgll_v025_done_this_session = true
            fgll_v025_log('SKIP host_prepare already_recorded')
            return
        end

        local caps_ok, caps = pcall(fgll_v025_opening_adapter.capabilities, fgll_v025_config)
        fgll_v025_log('CAPABILITY ' .. (caps_ok and tostring(caps)
            or ('capability_error=' .. tostring(caps))))
        fgll_v025_probe('before_opening')

        local snapshot = fgll_v025_adapter.snapshot(fgll_v025_config)
        if snapshot.error then error('snapshot_incomplete:' .. tostring(snapshot.error)) end
        local target = snapshot.target or {}
        local enemy = snapshot.enemy or {}
        local recipient = snapshot.recipient or {}
        if not target.exists or target.dead or target.is_human ~= true then
            error('host_missing_dead_or_not_human')
        end
        if not enemy.exists or enemy.dead then error('dong_zhuo_missing_or_dead') end
        if not recipient.exists or recipient.dead then
            error('region_recipient_missing_or_dead')
        end
        if fgll_v025_host.recipient == fgll_v025_config.faction
            or fgll_v025_host.recipient == fgll_v025_config.enemy then
            error('unsafe_region_recipient')
        end
        fgll_v025_log('START_STATE vassal_master=' .. tostring(snapshot.diplomacy.vassal_master)
            .. ' at_war_with_enemy=' .. tostring(snapshot.diplomacy.at_war)
            .. ' recipient_at_war=' .. tostring(recipient.at_war))

        local order = fgll_v025_opening_sequence.plan({
            faction = fgll_v025_config.faction,
            enemy = fgll_v025_config.enemy,
            recipient = fgll_v025_host.recipient,
            expected_master = fgll_v025_mvp.diplomacy.independence_target,
        }, snapshot)
        if not order.ready then
            error('opening_order_preflight:' .. table.concat(order.blockers, ','))
        end

        for _, spec in ipairs(fgll_v025_mvp.characters) do
            local plan = fgll_v025_character_guard.plan(
                fgll_v025_config.faction,
                snapshot.characters[spec.template],
                spec.allow_create == true)
            if plan.action == 'block' then
                error('character_preflight:' .. tostring(spec.role)
                    .. ':' .. tostring(plan.reason))
            end
        end

        local dip_plan = fgll_v025_diplomacy.plan(
            fgll_v025_diplomacy_spec(), snapshot)
        if not dip_plan.ready then
            error('diplomacy_preflight:' .. table.concat(dip_plan.blockers, ','))
        end

        local ctx = {dip_plan = dip_plan, companion_specs = {}, required_templates = {}}
        for _, spec in ipairs(fgll_v025_mvp.characters) do
            ctx.required_templates[#ctx.required_templates + 1] = spec.template
            if spec.role == 'leader' then
                ctx.leader_spec = spec
            else
                ctx.companion_specs[#ctx.companion_specs + 1] = spec
            end
        end
        if ctx.leader_spec == nil then error('leader_spec_missing') end

        fgll_v025_log('BEGIN host_prepare faction=' .. fgll_v025_config.faction
            .. ' recipient=' .. fgll_v025_host.recipient)

        -- 1. Establish Lu Bu as human host leader and deployable.
        local leader_ok, leader_detail = fgll_v025_opening_adapter.ensure_leader(
            fgll_v025_config, ctx.leader_spec)
        fgll_v025_log('STEP establish_lu_bu_leadership ok=' .. tostring(leader_ok)
            .. ' result=' .. tostring(leader_detail))
        fgll_v025_probe('after_leader')
        if not leader_ok then error('leader_failed:' .. tostring(leader_detail)) end

        -- 2. Request Lu Bu's force BEFORE any settlement transfer.
        local force_ok, status, force_detail = fgll_v025_opening_adapter.request_lu_bu_force(
            fgll_v025_config, ctx.leader_spec)
        fgll_v025_log('STEP create_or_reuse_lu_bu_force ok=' .. tostring(force_ok)
            .. ' status=' .. tostring(status) .. ' result=' .. tostring(force_detail))
        fgll_v025_probe('after_force_request')
        if not force_ok then error('army_failed:' .. tostring(force_detail)) end
        if status == 'ready' then
            fgll_v025_after_force(ctx)
            return
        end
        fgll_v025_poll_force(ctx, 1)
        return 'pending'
    end

    local function fgll_v025_prepare_opening()
        if fgll_v025_running or fgll_v025_done_this_session then return end
        fgll_v025_running = true
        fgll_v025_guarded('begin', fgll_v025_begin)
    end

    -- Read-only treasury trace for the first few host turns. Independent of
    -- opening success so a broken treasury can be diagnosed on its own.
    local function fgll_v025_treasury_trace(turn)
        local ok, text = pcall(function()
            local host = fgll_v025_env.cm:query_faction(fgll_v025_config.faction)
            local value = host:treasury()
            local bundle = fgll_v025_mvp.survival.regionless_bundle
            return 'turn=' .. tostring(turn) .. ' treasury=' .. tostring(value)
                .. ' regions=' .. tostring(host:region_list():num_items())
                .. ' forces=' .. tostring(host:military_force_list():num_items())
                .. ' regionless_bundle=' .. tostring(host:has_effect_bundle(bundle))
        end)
        fgll_v025_log('TREASURY ' .. (ok and tostring(text) or ('error=' .. tostring(text))))
    end

    fgll_v025_env.cm:add_first_tick_callback(function()
        local ok, session = pcall(fgll_v025_adapter.session, fgll_v025_config)
        if not ok or type(session) ~= 'table'
            or session.campaign ~= fgll_v025_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v025_config.faction then
            return
        end
        core:add_listener(
            'fgll_v025_opening_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == fgll_v025_config.faction
                    and context:faction():is_human()
            end,
            function()
                fgll_v025_env.cm:callback(fgll_v025_prepare_opening,
                    fgll_v025_timing.host_transition_delay or 0.2)
            end,
            false
        )
        local trace_turns = (fgll_v025_mvp.diagnostics or {}).treasury_turns or 0
        if trace_turns > 0 then
            core:add_listener(
                'fgll_v025_treasury_trace',
                'FactionTurnStart',
                function(context)
                    local turn = context:query_model():turn_number()
                    return turn <= trace_turns
                        and context:faction():name() == fgll_v025_config.faction
                        and context:faction():is_human()
                end,
                function(context)
                    fgll_v025_treasury_trace(context:query_model():turn_number())
                end,
                true
            )
        end
    end)
end
