-- V0.2.7 staged opening. Runs once, on turn 1, for the human Gao Gan host.
--
-- Unlike V0.2.4-V0.2.6, stages are independent and each logs its own
-- 'STAGE <name> ok=<bool> result=<detail>' line:
--   independence -> war_with_enemy -> anchor_army -> lu_bu_leader ->
--   lu_bu_join_army (+ optional gao_shun) -> funds -> landless
-- A failed stage never undoes or skips an unrelated one. Only the landless
-- stage depends on the others: it gifts settlements away only when
-- independence, the anchor army, Lu Bu's leadership and his place in that
-- army are all confirmed and the recipient is at peace with the host.
-- Otherwise the settlements are kept and the campaign stays playable.
--
-- No army is created (V0.2.6: default_force_orientation_angle is nil at
-- runtime). An attempt marker is saved before the first mutation, so a
-- reload never repeats a half-finished opening.
local fgll_v027_env = getfenv(1)
local fgll_v027_config = fgll_config
local fgll_v027_mvp = fgll_v027_config.mvp
local fgll_v027_opening = fgll_v027_mvp.opening
local fgll_v027_host = fgll_v027_mvp.host_transition

if fgll_v027_opening and fgll_v027_host then
    local fgll_v027_session = fgll_mvp_adapter(fgll_v027_env)
    local fgll_v027_adapter = fgll_opening_adapter(fgll_v027_env)
    local fgll_v027_character_guard = fgll_character_guard
    local fgll_v027_timing = fgll_v027_mvp.timing or {}
    local fgll_v027_diagnostics = fgll_v027_mvp.diagnostics or {}
    local fgll_v027_poll_delay = fgll_v027_timing.deploy_poll_delay or 0.5
    local fgll_v027_poll_attempts = fgll_v027_timing.deploy_poll_attempts or 8
    local fgll_v027_running = false
    local fgll_v027_done_this_session = false

    local function fgll_v027_log(message)
        -- Drop Lua chunk positions so lines stay short and stable between builds.
        local text = tostring(message):gsub('%[string ".-"%]:%d+: ', '')
        local line = '[FGLL 190 V027] ' .. text
        if type(fgll_v027_env.ModLog) == 'function' then
            local ok = pcall(fgll_v027_env.ModLog, line)
            if ok then return end
        end
        if type(fgll_v027_env.out) == 'function' then pcall(fgll_v027_env.out, line) end
    end

    local function fgll_v027_stage(name, ok, detail)
        fgll_v027_log('STAGE ' .. name .. ' ok=' .. tostring(ok and true or false)
            .. ' result=' .. tostring(detail))
    end

    local function fgll_v027_probe(stage)
        local ok, text = pcall(fgll_v027_adapter.probe, fgll_v027_config)
        fgll_v027_log('PROBE stage=' .. tostring(stage) .. ' '
            .. (ok and tostring(text) or ('probe_error=' .. tostring(text))))
    end

    local function fgll_v027_spec(role)
        for _, spec in ipairs(fgll_v027_mvp.characters) do
            if spec.role == role then return spec end
        end
    end

    -- Runs fn inside pcall. An unexpected error is logged as a BLOCKER and
    -- releases the running flag; fn returns 'pending' to keep it held.
    local function fgll_v027_guarded(stage, fn)
        local ok, result = pcall(fn)
        if not ok then
            fgll_v027_log('BLOCKER opening stage=' .. tostring(stage) .. ' ' .. tostring(result))
            fgll_v027_probe('blocked_at_' .. tostring(stage))
            fgll_v027_running = false
            return
        end
        if result ~= 'pending' then fgll_v027_running = false end
    end

    -- Stages 6-7 and the summary.
    local function fgll_v027_finish(ctx)
        local leader = fgll_v027_spec('leader')

        -- 6. Opening funds (independent of every other stage).
        local funds_ok, funds_detail = fgll_v027_adapter.ensure_treasury(fgll_v027_config)
        fgll_v027_stage('funds', funds_ok, funds_detail)

        -- 7. Landless start, guarded by a living army that Lu Bu is part of.
        local recipient_key = fgll_v027_host.recipient
        local blockers = {}
        local function block(reason) blockers[#blockers + 1] = reason end
        if not (ctx.independence and ctx.independence.confirmed) then
            block('independence_not_confirmed')
        end
        if not (ctx.anchor and ctx.anchor.ok) then
            block('no_anchor_army')
        else
            local anchor_ok, anchor_detail = fgll_v027_adapter.anchor_status(
                fgll_v027_config, ctx.anchor.cqi)
            if not anchor_ok then block('anchor_army_not_ready:' .. tostring(anchor_detail)) end
        end
        if not fgll_v027_adapter.is_leader(fgll_v027_config, leader.template) then
            block('lu_bu_not_leader')
        end
        if ctx.lu_bu_attached ~= true then block('lu_bu_not_in_anchor_army') end
        if recipient_key == fgll_v027_config.faction or recipient_key == fgll_v027_config.enemy then
            block('unsafe_region_recipient')
        end
        local recipient = fgll_v027_adapter.recipient_status(fgll_v027_config, recipient_key)
        if not recipient.alive then
            block('recipient_missing_or_dead')
        elseif recipient.at_war ~= false then
            block('recipient_at_war_with_host:' .. tostring(recipient.at_war))
        end
        local regions = fgll_v027_adapter.region_count(fgll_v027_config)
        local landless
        if #blockers > 0 then
            landless = 'blocked'
            fgll_v027_stage('landless', false, 'gate_blocked:' .. table.concat(blockers, ',')
                .. ';settlements_kept=' .. tostring(regions))
        elseif regions == 0 then
            landless = 'already_zero_regions'
            fgll_v027_stage('landless', true, landless)
        else
            local support_ok, support_detail = fgll_v027_adapter.ensure_regionless(fgll_v027_config)
            fgll_v027_stage('landless_support', support_ok, support_detail)
            if not support_ok then
                landless = 'support_failed'
                fgll_v027_stage('landless', false, 'support_failed;settlements_kept='
                    .. tostring(regions))
            else
                local function still_ready()
                    local a_ok, a_detail = fgll_v027_adapter.anchor_status(
                        fgll_v027_config, ctx.anchor.cqi)
                    if not a_ok then return false, a_detail end
                    local l_ok, l_detail = fgll_v027_adapter.deploy_status(
                        fgll_v027_config, leader.template, ctx.anchor.cqi)
                    if not l_ok then return false, 'lu_bu_left_anchor:' .. tostring(l_detail) end
                    if not fgll_v027_adapter.is_leader(fgll_v027_config, leader.template) then
                        return false, 'lu_bu_not_leader'
                    end
                    return true
                end
                local t_ok, t_detail = fgll_v027_adapter.transfer_regions_to_recipient(
                    fgll_v027_config, recipient_key, still_ready)
                landless = t_ok and 'done' or 'transfer_failed'
                fgll_v027_stage('landless', t_ok, tostring(t_detail) .. ';regions_now='
                    .. tostring(fgll_v027_adapter.region_count(fgll_v027_config)))
            end
        end

        -- Read-only patron evidence for the mercenary stage; offers nothing.
        local patrons = (fgll_v027_mvp.patron_probe or {}).candidates or {}
        for _, key in ipairs(patrons) do
            local ok, text = pcall(fgll_v027_adapter.patron_probe, fgll_v027_config, key)
            fgll_v027_log('PATRON ' .. (ok and tostring(text) or ('error=' .. tostring(text))))
        end

        fgll_v027_env.cm:set_saved_value(
            fgll_v027_opening.state_key, 'complete', fgll_v027_opening.state_group)
        fgll_v027_done_this_session = true
        fgll_v027_probe('complete')
        local independence = ctx.independence or {}
        local lieutenant_result = ctx.lieutenant_result
        if lieutenant_result == nil then lieutenant_result = 'skipped' end
        fgll_v027_log('END opening'
            .. ' independence=' .. tostring(independence.confirmed == true)
            .. ' war_with_enemy=' .. tostring(ctx.war_ok == true)
            .. ' anchor_army=' .. tostring(ctx.anchor and ctx.anchor.ok and ctx.anchor.cqi or 'none')
            .. ' lu_bu_leader=' .. tostring(fgll_v027_adapter.is_leader(
                fgll_v027_config, leader.template))
            .. ' lu_bu_in_army=' .. tostring(ctx.lu_bu_attached == true)
            .. ' gao_shun_in_army=' .. tostring(lieutenant_result)
            .. ' funds=' .. tostring(funds_ok and true or false)
            .. ' landless=' .. tostring(landless)
            .. ' regions=' .. tostring(fgll_v027_adapter.region_count(fgll_v027_config)))
    end

    -- Bounded read-only wait for the retinue attachment(s). The join was
    -- requested once; this only observes.
    local function fgll_v027_poll_join(ctx, attempt)
        fgll_v027_env.cm:callback(function()
            fgll_v027_guarded('join_poll', function()
                local leader = fgll_v027_spec('leader')
                local lieutenant = fgll_v027_spec('lieutenant')
                local lu_ok, lu_detail = fgll_v027_adapter.deploy_status(
                    fgll_v027_config, leader.template, ctx.anchor.cqi)
                local lt_ok, lt_detail = nil, nil
                if ctx.lieutenant_requested then
                    lt_ok, lt_detail = fgll_v027_adapter.deploy_status(
                        fgll_v027_config, lieutenant.template, ctx.anchor.cqi)
                end
                fgll_v027_log('POLL join attempt=' .. tostring(attempt) .. '/'
                    .. tostring(fgll_v027_poll_attempts)
                    .. ' lu_bu=' .. tostring(lu_ok) .. ':' .. tostring(lu_detail)
                    .. (ctx.lieutenant_requested
                        and (' gao_shun=' .. tostring(lt_ok) .. ':' .. tostring(lt_detail)) or ''))
                local settled = lu_ok and (not ctx.lieutenant_requested or lt_ok)
                if settled or attempt >= fgll_v027_poll_attempts then
                    ctx.lu_bu_attached = lu_ok and true or false
                    fgll_v027_stage('lu_bu_join_army', lu_ok, tostring(lu_detail)
                        .. ';after_polls=' .. tostring(attempt))
                    if ctx.lieutenant_requested then
                        ctx.lieutenant_result = lt_ok and true or false
                        fgll_v027_stage('gao_shun_join_army', lt_ok, tostring(lt_detail)
                            .. ';after_polls=' .. tostring(attempt))
                    end
                    fgll_v027_probe('after_join')
                    fgll_v027_finish(ctx)
                    return
                end
                fgll_v027_poll_join(ctx, attempt + 1)
                return 'pending'
            end)
        end, fgll_v027_poll_delay)
    end

    local function fgll_v027_begin()
        local session = fgll_v027_session.session(fgll_v027_config)
        if not session or session.campaign ~= fgll_v027_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v027_config.faction
            or session.turn ~= 1 then
            fgll_v027_log('SKIP opening wrong_session_or_turn')
            return
        end
        local cm = fgll_v027_env.cm
        if cm:saved_value_exists(fgll_v027_opening.attempt_key, fgll_v027_opening.state_group)
            or cm:saved_value_exists(fgll_v027_opening.state_key, fgll_v027_opening.state_group) then
            fgll_v027_done_this_session = true
            fgll_v027_log('SKIP opening already_attempted')
            return
        end

        local caps_ok, caps = pcall(fgll_v027_adapter.capabilities, fgll_v027_config)
        fgll_v027_log('CAPABILITY ' .. (caps_ok and tostring(caps)
            or ('capability_error=' .. tostring(caps))))
        fgll_v027_probe('before_opening')

        -- Read-only preflight. Nothing has been changed if this raises.
        local snapshot = fgll_v027_session.snapshot(fgll_v027_config)
        if snapshot.error then error('snapshot_incomplete:' .. tostring(snapshot.error)) end
        local target = snapshot.target or {}
        local enemy = snapshot.enemy or {}
        if not target.exists or target.dead or target.is_human ~= true then
            error('host_missing_dead_or_not_human')
        end
        if not enemy.exists or enemy.dead then error('dong_zhuo_missing_or_dead') end
        fgll_v027_log('START_STATE vassal_master=' .. tostring(snapshot.diplomacy.vassal_master)
            .. ' at_war_with_enemy=' .. tostring(snapshot.diplomacy.at_war)
            .. ' recipient_at_war=' .. tostring(snapshot.recipient and snapshot.recipient.at_war)
            .. ' regions=' .. tostring(target.regions) .. ' forces=' .. tostring(target.forces))

        local ctx = {plans = {}}
        for _, spec in ipairs(fgll_v027_mvp.characters) do
            local plan = fgll_v027_character_guard.plan(fgll_v027_config.faction,
                snapshot.characters[spec.template], spec.allow_create == true)
            ctx.plans[spec.role] = plan
            fgll_v027_log('PREFLIGHT role=' .. tostring(spec.role) .. ' action='
                .. tostring(plan.action) .. ' reason=' .. tostring(plan.reason))
        end

        -- First mutation follows: record the attempt before it.
        cm:set_saved_value(fgll_v027_opening.attempt_key, 'attempted',
            fgll_v027_opening.state_group)
        fgll_v027_log('BEGIN opening faction=' .. fgll_v027_config.faction
            .. ' recipient=' .. tostring(fgll_v027_host.recipient))

        -- 1. Independence: no character or army involved.
        local ind = fgll_v027_adapter.independence(fgll_v027_config)
        ctx.independence = ind
        fgll_v027_stage('independence', ind.ok, tostring(ind.detail)
            .. ';master_before=' .. tostring(ind.master_before)
            .. ';precheck=' .. tostring(ind.precheck)
            .. ';returned=' .. tostring(ind.returned)
            .. ';master_after=' .. tostring(ind.master_after)
            .. ';is_vassal_after=' .. tostring(ind.is_vassal_after)
            .. ';war_with_former_master=' .. tostring(ind.war_with_master_after)
            .. ';war_with_enemy=' .. tostring(ind.war_with_enemy_after))
        fgll_v027_probe('after_independence')

        -- 2. War with Dong Zhuo: kept if present, declared otherwise.
        local war_ok, war_detail = fgll_v027_adapter.ensure_war(fgll_v027_config)
        ctx.war_ok = war_ok
        fgll_v027_stage('war_with_enemy', war_ok, war_detail)

        -- 3. Anchor army: an existing living host army (read-only choice).
        local anchor = fgll_v027_adapter.select_anchor(fgll_v027_config)
        ctx.anchor = anchor
        for i, line in ipairs(anchor.lines or {}) do
            if i <= (fgll_v027_diagnostics.max_army_lines or 6) then fgll_v027_log('ARMY ' .. line) end
        end
        fgll_v027_stage('anchor_army', anchor.ok, anchor.detail)

        -- 4. Lu Bu into the host as faction leader.
        local leader = fgll_v027_spec('leader')
        local leader_plan = ctx.plans.leader
        local leader_ok = false
        if leader_plan.action == 'block' or leader_plan.action == 'create' then
            fgll_v027_stage('lu_bu_leader', false, 'preflight_' .. tostring(leader_plan.action)
                .. ':' .. tostring(leader_plan.reason))
        else
            local detail
            leader_ok, detail = fgll_v027_adapter.ensure_leader(fgll_v027_config, leader)
            fgll_v027_stage('lu_bu_leader', leader_ok, detail)
        end
        fgll_v027_probe('after_leader')

        -- 5. Lu Bu (then optionally Gao Shun) joins the anchor army.
        if not anchor.ok then
            fgll_v027_stage('lu_bu_join_army', false, 'skipped:no_anchor_army')
        elseif not leader_ok then
            fgll_v027_stage('lu_bu_join_army', false, 'skipped:lu_bu_not_leader')
        else
            local req_ok, req_detail = fgll_v027_adapter.request_retinue(
                fgll_v027_config, leader, anchor.cqi)
            fgll_v027_stage('lu_bu_join_army_request', req_ok, req_detail)
            ctx.lu_bu_requested = req_ok
            if not req_ok then
                fgll_v027_stage('lu_bu_join_army', false, 'request_failed')
            end

            local lieutenant = fgll_v027_spec('lieutenant')
            local lieutenant_plan = lieutenant and ctx.plans.lieutenant
            if lieutenant then
                local used = (req_ok and tostring(req_detail):find('^requested') ~= nil) and 1 or 0
                local max_retinues = fgll_v027_opening.max_retinues_per_force or 3
                local skip = nil
                if not req_ok then
                    skip = 'lu_bu_request_failed'
                elseif lieutenant_plan.action == 'block' or lieutenant_plan.action == 'create' then
                    skip = 'preflight_' .. tostring(lieutenant_plan.action) .. ':'
                        .. tostring(lieutenant_plan.reason)
                elseif type(anchor.retinues) ~= 'number' then
                    skip = 'retinue_capacity_unknown'
                elseif anchor.retinues + used + 1 > max_retinues then
                    skip = 'no_free_retinue_slot'
                end
                if skip then
                    ctx.lieutenant_result = 'skipped'
                    fgll_v027_stage('gao_shun_join_army', false, 'skipped:' .. skip)
                else
                    local placed, place_detail = fgll_v027_adapter.ensure_character_in_host(
                        fgll_v027_config, lieutenant)
                    fgll_v027_stage('gao_shun_move', placed, place_detail)
                    if placed then
                        local lt_ok, lt_detail = fgll_v027_adapter.request_retinue(
                            fgll_v027_config, lieutenant, anchor.cqi)
                        fgll_v027_stage('gao_shun_join_army_request', lt_ok, lt_detail)
                        ctx.lieutenant_requested = lt_ok
                        if not lt_ok then ctx.lieutenant_result = false end
                    else
                        ctx.lieutenant_result = false
                    end
                end
            end

            if req_ok then
                fgll_v027_poll_join(ctx, 1)
                return 'pending'
            end
        end
        fgll_v027_finish(ctx)
    end

    local function fgll_v027_prepare_opening()
        if fgll_v027_running or fgll_v027_done_this_session then return end
        fgll_v027_running = true
        fgll_v027_guarded('begin', fgll_v027_begin)
    end

    -- Read-only per-turn trace for the first few host turns. Independent of
    -- the opening, so treasury and vassalage can be read on later turns.
    local function fgll_v027_turn_trace(turn)
        local ok, text = pcall(function()
            local host = fgll_v027_env.cm:query_faction(fgll_v027_config.faction)
            local bundle = fgll_v027_mvp.survival.regionless_bundle
            local master = fgll_v027_env.diplomacy_manager:get_vassal_master(fgll_v027_config.faction)
            local master_name = 'nil'
            if master ~= nil then
                local ok_name, name = pcall(function() return master:name() end)
                master_name = ok_name and tostring(name) or 'err'
            end
            return 'turn=' .. tostring(turn) .. ' treasury=' .. tostring(host:treasury())
                .. ' regions=' .. tostring(host:region_list():num_items())
                .. ' forces=' .. tostring(host:military_force_list():num_items())
                .. ' regionless_bundle=' .. tostring(host:has_effect_bundle(bundle))
                .. ' vassal_master=' .. master_name
        end)
        fgll_v027_log('TREASURY ' .. (ok and tostring(text) or ('error=' .. tostring(text))))
    end

    fgll_v027_env.cm:add_first_tick_callback(function()
        local ok, session = pcall(fgll_v027_session.session, fgll_v027_config)
        if not ok or type(session) ~= 'table'
            or session.campaign ~= fgll_v027_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v027_config.faction then
            return
        end
        fgll_v027_log('FIRST_TICK armed turn=' .. tostring(session.turn) .. ' singleplayer')
        core:add_listener(
            'fgll_v027_opening_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == fgll_v027_config.faction
                    and context:faction():is_human()
            end,
            function()
                fgll_v027_env.cm:callback(fgll_v027_prepare_opening,
                    fgll_v027_timing.host_transition_delay or 0.2)
            end,
            false
        )
        local trace_turns = fgll_v027_diagnostics.treasury_turns or 0
        if trace_turns > 0 then
            core:add_listener(
                'fgll_v027_turn_trace',
                'FactionTurnStart',
                function(context)
                    local turn = context:query_model():turn_number()
                    return turn <= trace_turns
                        and context:faction():name() == fgll_v027_config.faction
                        and context:faction():is_human()
                end,
                function(context)
                    fgll_v027_turn_trace(context:query_model():turn_number())
                end,
                true
            )
        end
    end)
end
