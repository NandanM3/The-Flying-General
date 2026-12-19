-- V0.2 host conversion, run before the shared V0.1 bootstrap listener.
-- The player selects existing 190E Gao Gan; this script transfers existing
-- characters, assigns Lu Bu as leader, then gifts the host's regions to Yuan Shao.
local fgll_v02_env = getfenv(1)
local fgll_v02_config = fgll_config
local fgll_v02_mvp = fgll_v02_config.mvp
local fgll_v02_host = fgll_v02_mvp.host_transition

if fgll_v02_host and fgll_v02_host.enabled == true then
    local fgll_v02_adapter = fgll_mvp_adapter(fgll_v02_env)
    local fgll_v02_host_adapter = fgll_host_transition_adapter(fgll_v02_env)
    local fgll_v02_character_guard = fgll_character_guard
    local fgll_v02_diplomacy = fgll_diplomacy_reconcile
    local fgll_v02_running = false
    local fgll_v02_done_this_session = false

    local function fgll_v02_log(message)
        local line = '[FGLL 190 V02 HOST] ' .. tostring(message)
        if type(fgll_v02_env.ModLog) == 'function' then
            local ok = pcall(fgll_v02_env.ModLog, line)
            if ok then return end
        end
        if type(fgll_v02_env.out) == 'function' then pcall(fgll_v02_env.out, line) end
    end

    local function fgll_v02_diplomacy_spec()
        return {
            target = fgll_v02_config.faction,
            enemy = fgll_v02_config.enemy,
            independence_deal = fgll_v02_mvp.diplomacy.independence_deal,
            independence_target = fgll_v02_mvp.diplomacy.independence_target,
        }
    end

    local function fgll_v02_character_plan(snapshot, spec)
        local entry = snapshot.characters[spec.template]
        return fgll_v02_character_guard.plan(
            fgll_v02_config.faction, entry, spec.allow_create == true)
    end

    local function fgll_v02_apply_character(spec, plan)
        if plan.action == 'none' then return true, 'already_in_host' end
        if plan.action == 'move' then
            local ok, detail = fgll_v02_adapter.move_character(fgll_v02_config, spec.template)
            if not ok then return false, detail end
        elseif plan.action == 'create' then
            local ok, detail = fgll_v02_adapter.create_character(fgll_v02_config, spec)
            if not ok then return false, detail end
        else
            return false, plan.reason or 'character_plan_blocked'
        end
        local after = fgll_v02_adapter.snapshot(fgll_v02_config)
        if after.error then return false, 'post_character_snapshot_failed:' .. tostring(after.error) end
        local check = fgll_v02_character_plan(after, spec)
        if check.action ~= 'none' or check.reason ~= 'already_in_faction' then
            return false, 'character_not_in_host:' .. tostring(check.reason)
        end
        return true, plan.action .. 'd'
    end

    local function fgll_v02_prepare_host()
        if fgll_v02_running or fgll_v02_done_this_session then return end
        fgll_v02_running = true
        local ok, err = pcall(function()
            local session = fgll_v02_adapter.session(fgll_v02_config)
            if session.campaign ~= fgll_v02_config.campaign
                or session.multiplayer
                or session.local_faction ~= fgll_v02_config.faction
                or session.turn ~= 1 then
                fgll_v02_log('SKIP host_prepare wrong_session_or_turn')
                return
            end

            local marker_exists = fgll_v02_env.cm:saved_value_exists(
                fgll_v02_host.state_key, fgll_v02_host.state_group)
            if marker_exists then
                fgll_v02_done_this_session = true
                fgll_v02_log('SKIP host_prepare already_recorded')
                return
            end

            local snapshot = fgll_v02_adapter.snapshot(fgll_v02_config)
            if snapshot.error then error('snapshot_incomplete:' .. tostring(snapshot.error)) end
            local target = snapshot.target or {}
            local enemy = snapshot.enemy or {}
            if not target.exists or target.dead or target.is_human ~= true then
                error('host_missing_dead_or_not_human')
            end
            if not enemy.exists or enemy.dead then error('dong_zhuo_missing_or_dead') end
            if type(target.regions) ~= 'number' or target.regions < 0 then
                error('host_region_count_unknown')
            end
            if type(target.forces) ~= 'number' or target.forces < 1 then
                error('host_starting_force_missing')
            end

            local recipient = fgll_v02_env.cm:query_faction(fgll_v02_host.recipient)
            if recipient == nil or recipient:is_null_interface() or recipient:is_dead() then
                error('region_recipient_missing_or_dead')
            end
            if fgll_v02_host.recipient == fgll_v02_config.faction
                or fgll_v02_host.recipient == fgll_v02_config.enemy then
                error('unsafe_region_recipient')
            end

            local commander_template, commander_err =
                fgll_v02_host_adapter.force_commander_template(fgll_v02_config)
            if not commander_template then error('host_force_commander:' .. tostring(commander_err)) end

            local plans = {}
            for _, spec in ipairs(fgll_v02_mvp.characters) do
                local plan = fgll_v02_character_plan(snapshot, spec)
                if plan.action == 'block' then
                    error('character_preflight:' .. tostring(spec.role) .. ':' .. tostring(plan.reason))
                end
                plans[#plans + 1] = {spec = spec, plan = plan}
            end

            local dip_plan = fgll_v02_diplomacy.plan(fgll_v02_diplomacy_spec(), snapshot)
            if not dip_plan.ready then
                error('diplomacy_preflight:' .. table.concat(dip_plan.blockers, ','))
            end

            fgll_v02_log('BEGIN host_prepare faction=' .. fgll_v02_config.faction
                .. ' recipient=' .. fgll_v02_host.recipient)
            for _, item in ipairs(plans) do
                local applied, detail = fgll_v02_apply_character(item.spec, item.plan)
                fgll_v02_log('STEP character role=' .. tostring(item.spec.role)
                    .. ' ok=' .. tostring(applied) .. ' result=' .. tostring(detail))
                if not applied then error('character_apply_failed:' .. tostring(detail)) end
            end

            local leader_ok, leader_detail = fgll_v02_host_adapter.assign_faction_leader(
                fgll_v02_config, '3k_main_template_historical_lu_bu_hero_fire')
            fgll_v02_log('STEP assign_leader ok=' .. tostring(leader_ok)
                .. ' result=' .. tostring(leader_detail))
            if not leader_ok then error('leader_assignment_failed:' .. tostring(leader_detail)) end

            local gao_shun = fgll_v02_env.cm:query_model():character_for_template(
                '3k_main_template_historical_gao_shun_hero_fire')
            if gao_shun == nil or gao_shun:is_null_interface() or gao_shun:is_dead() then
                error('gao_shun_missing_after_transfer')
            end
            if not gao_shun:has_military_force() then
                local attached, detail = fgll_v02_host_adapter.add_to_host_force(
                    fgll_v02_config, commander_template,
                    '3k_main_template_historical_gao_shun_hero_fire')
                fgll_v02_log('STEP attach_gao_shun ok=' .. tostring(attached)
                    .. ' result=' .. tostring(detail))
                if not attached then error('gao_shun_force_failed:' .. tostring(detail)) end
            end

            for _, step in ipairs(dip_plan.steps) do
                if step.action == 'break_vassalage' then
                    local broken, detail = fgll_v02_adapter.break_vassalage(fgll_v02_config, step)
                    fgll_v02_log('STEP break_vassalage ok=' .. tostring(broken)
                        .. ' result=' .. tostring(detail))
                    if not broken then error('vassalage_break_failed:' .. tostring(detail)) end
                    local diplomacy = fgll_v02_adapter.diplomacy(fgll_v02_config)
                    if diplomacy.error then error('diplomacy_query_failed:' .. tostring(diplomacy.error)) end
                    if diplomacy.vassal_master ~= nil then
                        error('vassalage_break_not_confirmed:' .. tostring(diplomacy.vassal_master))
                    end
                end
            end

            local transferred, transfer_detail = fgll_v02_host_adapter.transfer_regions_to_recipient(
                fgll_v02_config, fgll_v02_host.recipient)
            fgll_v02_log('STEP transfer_regions ok=' .. tostring(transferred)
                .. ' result=' .. tostring(transfer_detail))
            if not transferred then error('region_transfer_failed:' .. tostring(transfer_detail)) end

            local after = fgll_v02_adapter.snapshot(fgll_v02_config)
            if after.error then error('post_transition_snapshot_failed:' .. tostring(after.error)) end
            local assessment = fgll_start_guard.preflight(
                {faction = fgll_v02_config.faction, enemy = fgll_v02_config.enemy, mvp = fgll_v02_mvp},
                after)
            if not assessment.ready then
                error('post_transition_preflight:' .. table.concat(assessment.blockers, ','))
            end

            fgll_v02_env.cm:set_saved_value(
                fgll_v02_host.state_key, 'complete', fgll_v02_host.state_group)
            fgll_v02_done_this_session = true
            fgll_v02_log('END host_prepare complete=true regions=' .. tostring(after.target.regions)
                .. ' forces=' .. tostring(after.target.forces))
        end)
        if not ok then fgll_v02_log('BLOCKER host_prepare ' .. tostring(err)) end
        fgll_v02_running = false
    end

    fgll_v02_env.cm:add_first_tick_callback(function()
        local ok, session = pcall(fgll_v02_adapter.session, fgll_v02_config)
        if not ok or type(session) ~= 'table'
            or session.campaign ~= fgll_v02_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v02_config.faction then
            return
        end
        core:add_listener(
            'fgll_v02_host_prepare_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == fgll_v02_config.faction
                    and context:faction():is_human()
            end,
            function()
                fgll_v02_env.cm:callback(fgll_v02_prepare_host,
                    fgll_v02_config.mvp.timing.host_transition_delay or 0.2)
            end,
            false
        )
    end)
end
