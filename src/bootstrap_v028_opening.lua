-- V0.2.8 opening. Runs once, on turn 1, for the human Gao Gan host.
--
-- Accepted compromise (docs/NEXT_INCREMENT.md): the settlement is kept and
-- Lu Bu is deployed manually by the player, so V0.2.7's landless gift and
-- automatic Lu Bu army join are gone. Stages, each logging
-- 'STAGE <name> ok=<bool> result=<detail>':
--   independence -> war_with_enemy -> anchor_army (read-only) -> lu_bu_leader
--   -> lu_bu_deploy (manual, report only) -> gao_shun_move -> gao_shun_join_army
--   -> diaochan -> funds
-- A failed stage never undoes or skips an unrelated one. An attempt marker is
-- saved before the first mutation; a reload never repeats the opening.
-- At the end, fgll_v028_shared.after_opening hands over to the turn loop.
local fgll_v028_shared = {}

do
    local env = getfenv(1)
    local config = fgll_config
    local mvp = config.mvp
    local opening = mvp.opening
    local session_adapter = fgll_mvp_adapter(env)
    local adapter = fgll_opening_adapter(env)
    local employment_adapter = fgll_employment_adapter(env)
    local guard = fgll_character_guard
    local timing = mvp.timing or {}
    local diagnostics = mvp.diagnostics or {}
    local running, done_this_session = false, false

    local function log(message)
        local text = tostring(message):gsub('%[string ".-"%]:%d+: ', '')
        local line = '[FGLL 190 V028] ' .. text
        if type(env.ModLog) == 'function' then
            local ok = pcall(env.ModLog, line)
            if ok then return end
        end
        if type(env.out) == 'function' then pcall(env.out, line) end
    end
    fgll_v028_shared.log = log

    local function stage(name, ok, detail)
        log('STAGE ' .. name .. ' ok=' .. tostring(ok and true or false) .. ' result=' .. tostring(detail))
    end

    local function probe(at)
        local ok, text = pcall(adapter.probe, config)
        log('PROBE stage=' .. tostring(at) .. ' ' .. (ok and tostring(text) or ('probe_error=' .. tostring(text))))
    end

    local function spec_for(role)
        for _, spec in ipairs(mvp.characters) do
            if spec.role == role then return spec end
        end
    end
    fgll_v028_shared.spec_for = spec_for

    -- Diaochan: living instances across all factions by template. Moves one
    -- living instance, creates only if the template was never created, blocks
    -- on duplicates, a dead template (no resurrection) or inconsistent scans.
    local function living_in(snapshot, template)
        local entry = snapshot.characters and snapshot.characters[template]
        return entry, entry and entry.living or {}
    end

    function fgll_v028_shared.place_companion(spec)
        local snapshot = session_adapter.snapshot(config)
        if snapshot.error then return false, 'snapshot_incomplete:' .. tostring(snapshot.error) end
        local entry = living_in(snapshot, spec.template)
        local plan = guard.plan(config.faction, entry, spec.allow_create == true)
        local applied, detail = true, plan.reason
        if plan.action == 'block' then
            return false, 'blocked:' .. tostring(plan.reason)
                .. (plan.matches and (';matches=' .. tostring(plan.matches)) or '')
        elseif plan.action == 'move' then
            applied, detail = session_adapter.move_character(config, spec.template)
            detail = 'move_from:' .. tostring(plan.from) .. ':' .. tostring(detail)
        elseif plan.action == 'create' then
            applied, detail = session_adapter.create_character(config, spec)
            detail = 'create:' .. tostring(detail)
        end
        if not applied then return false, detail end
        local after = session_adapter.snapshot(config)
        if after.error then return false, detail .. ';verify_snapshot_incomplete:' .. tostring(after.error) end
        local _, living = living_in(after, spec.template)
        if #living ~= 1 then return false, detail .. ';verify_living=' .. tostring(#living) end
        if living[1].faction ~= config.faction then
            return false, detail .. ';verify_faction=' .. tostring(living[1].faction)
        end
        return true, detail .. ';verified_cqi=' .. tostring(living[1].cqi), plan.action
    end

    local function guarded(at, fn)
        local ok, result = pcall(fn)
        if not ok then
            log('BLOCKER opening stage=' .. tostring(at) .. ' ' .. tostring(result))
            probe('blocked_at_' .. tostring(at))
            running = false
            return
        end
        if result ~= 'pending' then running = false end
    end

    local function finish(ctx)
        local leader = spec_for('leader')

        -- Diaochan (independent of every other stage; never blocks the opening).
        local companion = spec_for('companion')
        if companion then
            local placed, detail, action = fgll_v028_shared.place_companion(companion)
            ctx.diaochan = placed
            stage('diaochan', placed, detail)
            if placed then
                -- Marks her as ours: only then may the turn loop move her back.
                env.cm:set_saved_value('diaochan', 'joined', opening.state_group)
                ctx.diaochan_action = action
            end
        end

        -- Opening funds (one-time; V0.2.7 user report: 3000 -> 8000).
        local funds_ok, funds_detail = adapter.ensure_treasury(config)
        ctx.funds = funds_ok
        stage('funds', funds_ok, funds_detail)

        env.cm:set_saved_value(opening.state_key, 'complete', opening.state_group)
        done_this_session = true
        probe('complete')
        local independence = ctx.independence or {}
        log('END opening'
            .. ' independence=' .. tostring(independence.confirmed == true)
            .. ' war_with_enemy=' .. tostring(ctx.war_ok == true)
            .. ' lu_bu_leader=' .. tostring(adapter.is_leader(config, leader.template))
            .. ' lu_bu_deploy=manual'
            .. ' gao_shun=' .. tostring(ctx.gao_shun or 'skipped')
            .. ' diaochan=' .. tostring(ctx.diaochan == true)
            .. ' funds=' .. tostring(funds_ok and true or false)
            .. ' regions=' .. tostring(adapter.region_count(config)))
        if type(fgll_v028_shared.after_opening) == 'function' then
            local ok, err = pcall(fgll_v028_shared.after_opening, ctx)
            if not ok then log('BLOCKER after_opening ' .. tostring(err)) end
        end
    end

    local function check_gao_shun(ctx)
        env.cm:callback(function()
            guarded('gao_shun_check', function()
                local lieutenant = spec_for('lieutenant')
                local ok, detail = adapter.deploy_status(config, lieutenant.template, ctx.anchor.cqi)
                ctx.gao_shun = ok and 'in_army' or 'in_court'
                stage('gao_shun_join_army', ok, tostring(detail))
                finish(ctx)
            end)
        end, timing.deploy_check_delay or 2.0)
    end

    local function begin()
        local session = session_adapter.session(config)
        if not session or session.campaign ~= config.campaign or session.multiplayer
            or session.local_faction ~= config.faction or session.turn ~= 1 then
            log('SKIP opening wrong_session_or_turn')
            return
        end
        local cm = env.cm
        if cm:saved_value_exists(opening.attempt_key, opening.state_group)
            or cm:saved_value_exists(opening.state_key, opening.state_group) then
            done_this_session = true
            log('SKIP opening already_attempted')
            return
        end
        local caps_ok, caps = pcall(adapter.capabilities, config)
        log('CAPABILITY ' .. (caps_ok and tostring(caps) or ('capability_error=' .. tostring(caps))))
        local caps2_ok, caps2 = pcall(employment_adapter.capabilities, config)
        log('CAPABILITY ' .. (caps2_ok and tostring(caps2) or ('capability_error=' .. tostring(caps2))))
        log('RECORDS packed=' .. tostring(fgll_records.packed) .. ' detail=' .. tostring(fgll_records.detail))
        probe('before_opening')

        local snapshot = session_adapter.snapshot(config)
        if snapshot.error then error('snapshot_incomplete:' .. tostring(snapshot.error)) end
        local target, enemy = snapshot.target or {}, snapshot.enemy or {}
        if not target.exists or target.dead or target.is_human ~= true then error('host_missing_dead_or_not_human') end
        if not enemy.exists or enemy.dead then error('dong_zhuo_missing_or_dead') end
        log('START_STATE vassal_master=' .. tostring(snapshot.diplomacy.vassal_master)
            .. ' at_war_with_enemy=' .. tostring(snapshot.diplomacy.at_war)
            .. ' former_master_at_war=' .. tostring(snapshot.recipient and snapshot.recipient.at_war)
            .. ' regions=' .. tostring(target.regions) .. ' forces=' .. tostring(target.forces)
            .. ' treasury=' .. tostring(target.treasury))

        local ctx = {plans = {}}
        for _, spec in ipairs(mvp.characters) do
            local plan = guard.plan(config.faction, snapshot.characters[spec.template], spec.allow_create == true)
            ctx.plans[spec.role] = plan
            log('PREFLIGHT role=' .. tostring(spec.role) .. ' action=' .. tostring(plan.action)
                .. ' reason=' .. tostring(plan.reason))
        end

        cm:set_saved_value(opening.attempt_key, 'attempted', opening.state_group)
        log('BEGIN opening faction=' .. config.faction)

        local ind = adapter.independence(config)
        ctx.independence = ind
        stage('independence', ind.ok, tostring(ind.detail)
            .. ';master_before=' .. tostring(ind.master_before)
            .. ';precheck=' .. tostring(ind.precheck)
            .. ';returned=' .. tostring(ind.returned)
            .. ';master_after=' .. tostring(ind.master_after)
            .. ';is_vassal_after=' .. tostring(ind.is_vassal_after)
            .. ';war_with_former_master=' .. tostring(ind.war_with_master_after)
            .. ';war_with_enemy=' .. tostring(ind.war_with_enemy_after))

        local war_ok, war_detail = adapter.ensure_war(config)
        ctx.war_ok = war_ok
        stage('war_with_enemy', war_ok, war_detail)

        local anchor = adapter.select_anchor(config)
        ctx.anchor = anchor
        for i, line in ipairs(anchor.lines or {}) do
            if i <= (diagnostics.max_army_lines or 6) then log('ARMY ' .. line) end
        end
        stage('anchor_army', anchor.ok, anchor.detail)

        local leader = spec_for('leader')
        local leader_plan = ctx.plans.leader
        if leader_plan.action == 'block' or leader_plan.action == 'create' then
            stage('lu_bu_leader', false, 'preflight_' .. tostring(leader_plan.action) .. ':' .. tostring(leader_plan.reason))
        else
            local ok, detail = adapter.ensure_leader(config, leader)
            stage('lu_bu_leader', ok, detail)
        end
        -- Accepted compromise: the player deploys Lu Bu (V0.2.7: swap offered for 3000).
        stage('lu_bu_deploy', true, 'manual_by_player')

        local lieutenant = spec_for('lieutenant')
        local lt_plan = lieutenant and ctx.plans.lieutenant
        local pending = false
        if lieutenant then
            if lt_plan.action == 'block' or lt_plan.action == 'create' then
                ctx.gao_shun = 'skipped'
                stage('gao_shun_move', false, 'preflight_' .. tostring(lt_plan.action) .. ':' .. tostring(lt_plan.reason))
            else
                local placed, place_detail = adapter.ensure_character_in_host(config, lieutenant)
                stage('gao_shun_move', placed, place_detail)
                ctx.gao_shun = placed and 'in_court' or 'move_failed'
                local max_retinues = opening.max_retinues_per_force or 3
                if not placed then
                    stage('gao_shun_join_army', false, 'skipped:move_failed')
                elseif not anchor.ok then
                    stage('gao_shun_join_army', false, 'skipped:no_anchor_army')
                elseif type(anchor.retinues) ~= 'number' or anchor.retinues + 1 > max_retinues then
                    stage('gao_shun_join_army', false, 'skipped:no_free_retinue_slot:' .. tostring(anchor.retinues))
                else
                    local req_ok, req_detail = adapter.request_retinue(config, lieutenant, anchor.cqi)
                    stage('gao_shun_join_army_request', req_ok, req_detail)
                    if req_ok then
                        pending = true
                    else
                        stage('gao_shun_join_army', false, 'request_failed')
                    end
                end
            end
        end
        if pending then
            check_gao_shun(ctx)
            return 'pending'
        end
        finish(ctx)
    end

    local function prepare()
        if running or done_this_session then return end
        running = true
        guarded('begin', begin)
    end

    env.cm:add_first_tick_callback(function()
        local ok, session = pcall(session_adapter.session, config)
        if not ok or type(session) ~= 'table' or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            return
        end
        log('FIRST_TICK armed turn=' .. tostring(session.turn) .. ' singleplayer')
        core:add_listener(
            'fgll_v028_opening_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == config.faction
                    and context:faction():is_human()
            end,
            function()
                env.cm:callback(prepare, timing.host_transition_delay or 0.2)
            end,
            false
        )
    end)
end
