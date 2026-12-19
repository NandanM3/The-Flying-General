-- V0.2.4 ordered opening fix. Runs once on turn 1 for the human Gao Gan host
-- before the shared bootstrap. Creates Lu Bu's force while the host still owns
-- a region, verifies companions by force identity, handles diplomacy, applies
-- landless support, verifies the active force, and only then transfers regions.
local fgll_v024_env = getfenv(1)
local fgll_v024_config = fgll_config
local fgll_v024_mvp = fgll_v024_config.mvp
local fgll_v024_host = fgll_v024_mvp.host_transition
local fgll_v024_opening = fgll_v024_mvp.opening

if fgll_v024_host and fgll_v024_opening then
    local fgll_v024_adapter = fgll_mvp_adapter(fgll_v024_env)
    local fgll_v024_opening_adapter = fgll_opening_adapter(fgll_v024_env)
    local fgll_v024_character_guard = fgll_character_guard
    local fgll_v024_diplomacy = fgll_diplomacy_reconcile
    local fgll_v024_start_guard = fgll_start_guard
    local fgll_v024_opening_sequence = fgll_opening_sequence
    local fgll_v024_running = false
    local fgll_v024_done_this_session = false

    local function fgll_v024_log(message)
        local line = '[FGLL 190 V024 HOST] ' .. tostring(message)
        if type(fgll_v024_env.ModLog) == 'function' then
            local ok = pcall(fgll_v024_env.ModLog, line)
            if ok then return end
        end
        if type(fgll_v024_env.out) == 'function' then pcall(fgll_v024_env.out, line) end
    end

    local function fgll_v024_diplomacy_spec()
        return {
            target = fgll_v024_config.faction,
            enemy = fgll_v024_config.enemy,
            independence_deal = fgll_v024_mvp.diplomacy.independence_deal,
            independence_target = fgll_v024_mvp.diplomacy.independence_target,
        }
    end

    local function fgll_v024_prepare_opening()
        if fgll_v024_running or fgll_v024_done_this_session then return end
        fgll_v024_running = true
        local ok, err = pcall(function()
            local session = fgll_v024_adapter.session(fgll_v024_config)
            if not session or session.campaign ~= fgll_v024_config.campaign
                or session.multiplayer
                or session.local_faction ~= fgll_v024_config.faction
                or session.turn ~= 1 then
                fgll_v024_log('SKIP host_prepare wrong_session_or_turn')
                return
            end

            local host_marker = fgll_v024_env.cm:saved_value_exists(
                fgll_v024_host.state_key, fgll_v024_host.state_group)
            local opening_marker = fgll_v024_env.cm:saved_value_exists(
                fgll_v024_opening.state_key, fgll_v024_opening.state_group)
            if host_marker or opening_marker then
                fgll_v024_done_this_session = true
                fgll_v024_log('SKIP host_prepare already_recorded')
                return
            end

            local snapshot = fgll_v024_adapter.snapshot(fgll_v024_config)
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
            if fgll_v024_host.recipient == fgll_v024_config.faction
                or fgll_v024_host.recipient == fgll_v024_config.enemy then
                error('unsafe_region_recipient')
            end

            local order = fgll_v024_opening_sequence.plan({
                faction = fgll_v024_config.faction,
                enemy = fgll_v024_config.enemy,
                recipient = fgll_v024_host.recipient,
                expected_master = fgll_v024_mvp.diplomacy.independence_target,
            }, snapshot)
            if not order.ready then
                error('opening_order_preflight:' .. table.concat(order.blockers, ','))
            end

            local plans = {}
            for _, spec in ipairs(fgll_v024_mvp.characters) do
                local plan = fgll_v024_character_guard.plan(
                    fgll_v024_config.faction,
                    snapshot.characters[spec.template],
                    spec.allow_create == true)
                if plan.action == 'block' then
                    error('character_preflight:' .. tostring(spec.role)
                        .. ':' .. tostring(plan.reason))
                end
                plans[#plans + 1] = {spec = spec, plan = plan}
            end

            local dip_plan = fgll_v024_diplomacy.plan(
                fgll_v024_diplomacy_spec(), snapshot)
            if not dip_plan.ready then
                error('diplomacy_preflight:' .. table.concat(dip_plan.blockers, ','))
            end

            local leader_spec = nil
            local companion_specs = {}
            local required_templates = {}
            for _, spec in ipairs(fgll_v024_mvp.characters) do
                required_templates[#required_templates + 1] = spec.template
                if spec.role == 'leader' then
                    leader_spec = spec
                else
                    companion_specs[#companion_specs + 1] = spec
                end
            end
            if leader_spec == nil then error('leader_spec_missing') end

            fgll_v024_log('BEGIN host_prepare faction=' .. fgll_v024_config.faction
                .. ' recipient=' .. fgll_v024_host.recipient)

            -- 1. Establish Lu Bu as human host leader and deployable.
            local leader_ok, leader_detail = fgll_v024_opening_adapter.ensure_leader(
                fgll_v024_config, leader_spec)
            fgll_v024_log('STEP establish_lu_bu_leadership ok=' .. tostring(leader_ok)
                .. ' result=' .. tostring(leader_detail))
            if not leader_ok then error('leader_failed:' .. tostring(leader_detail)) end

            -- 2. Create/reuse Lu Bu's force BEFORE any settlement transfer.
            local force_ok, force_detail = fgll_v024_opening_adapter.ensure_lu_bu_force(
                fgll_v024_config, leader_spec)
            fgll_v024_log('STEP create_or_reuse_lu_bu_force ok=' .. tostring(force_ok)
                .. ' result=' .. tostring(force_detail))
            if not force_ok then error('army_failed:' .. tostring(force_detail)) end

            -- 3. Place required companions in the host and verify attachment.
            for _, spec in ipairs(companion_specs) do
                local placed, place_detail = fgll_v024_opening_adapter.ensure_character_in_host(
                    fgll_v024_config, spec)
                fgll_v024_log('STEP place_character role=' .. tostring(spec.role)
                    .. ' ok=' .. tostring(placed) .. ' result=' .. tostring(place_detail))
                if not placed then
                    error('character_place_failed:' .. tostring(spec.role)
                        .. ':' .. tostring(place_detail))
                end
                local attached, attach_detail = fgll_v024_opening_adapter.attach_character(
                    fgll_v024_config, leader_spec, spec)
                fgll_v024_log('STEP attach_companion role=' .. tostring(spec.role)
                    .. ' ok=' .. tostring(attached)
                    .. ' result=' .. tostring(attach_detail))
                if not attached then
                    error('companion_attach_failed:' .. tostring(spec.role)
                        .. ':' .. tostring(attach_detail))
                end
            end

            -- 4. Advanced inherited court/force cleanup is deferred in V0.2.4.
            fgll_v024_log('STEP transfer_unwanted_characters ok=true result=deferred_by_v024_scope')

            -- 5/6. Break Yuan Shao vassalage, then declare war on Dong Zhuo.
            for _, step in ipairs(dip_plan.steps) do
                if step.action == 'break_vassalage' then
                    local broken, detail = fgll_v024_adapter.break_vassalage(
                        fgll_v024_config, step)
                    fgll_v024_log('STEP break_vassalage ok=' .. tostring(broken)
                        .. ' result=' .. tostring(detail))
                    if not broken then
                        error('vassalage_break_failed:' .. tostring(detail))
                    end
                    local after = fgll_v024_adapter.diplomacy(fgll_v024_config)
                    if after.error then
                        error('diplomacy_query_failed:' .. tostring(after.error))
                    end
                    if after.vassal_master ~= nil then
                        error('vassalage_break_not_confirmed:'
                            .. tostring(after.vassal_master))
                    end
                elseif step.action == 'declare_war' then
                    local now = fgll_v024_adapter.diplomacy(fgll_v024_config)
                    if now.error then
                        error('diplomacy_query_failed:' .. tostring(now.error))
                    end
                    if now.vassal_master ~= nil then
                        error('vassalage_present_before_war:'
                            .. tostring(now.vassal_master))
                    end
                    if now.at_war ~= true then
                        local war_ok, detail = fgll_v024_adapter.declare_war(
                            fgll_v024_config, step)
                        fgll_v024_log('STEP declare_war ok=' .. tostring(war_ok)
                            .. ' result=' .. tostring(detail))
                        if not war_ok then error('war_failed:' .. tostring(detail)) end
                        local after = fgll_v024_adapter.diplomacy(fgll_v024_config)
                        if after.error or after.at_war ~= true then
                            error('war_not_confirmed')
                        end
                    else
                        fgll_v024_log('STEP declare_war ok=true result=already_at_war')
                    end
                end
            end
            local dip_check = fgll_v024_adapter.diplomacy(fgll_v024_config)
            if dip_check.error then
                error('diplomacy_query_failed:' .. tostring(dip_check.error))
            end
            if dip_check.vassal_master ~= nil then
                error('vassalage_break_not_confirmed:' .. tostring(dip_check.vassal_master))
            end
            if dip_check.at_war ~= true then error('war_not_confirmed') end

            -- 7. Reuse 190E's regionless free-force bundle and opening funds.
            local bundle_ok, bundle_detail = fgll_v024_opening_adapter.ensure_regionless(
                fgll_v024_config)
            fgll_v024_log('STEP apply_landless_support ok=' .. tostring(bundle_ok)
                .. ' result=' .. tostring(bundle_detail))
            if not bundle_ok then error('survival_failed:' .. tostring(bundle_detail)) end
            local funds_ok, funds_detail = fgll_v024_opening_adapter.ensure_treasury(
                fgll_v024_config)
            fgll_v024_log('STEP funds ok=' .. tostring(funds_ok)
                .. ' result=' .. tostring(funds_detail))
            if not funds_ok then error('funds_failed:' .. tostring(funds_detail)) end

            -- 8. Verify Lu Bu's active force and required attachments before transfer.
            local active_ok, active_detail = fgll_v024_opening_adapter.verify_active_force(
                fgll_v024_config, required_templates)
            fgll_v024_log('STEP verify_active_force ok=' .. tostring(active_ok)
                .. ' result=' .. tostring(active_detail))
            if not active_ok then
                error('active_force_failed:' .. tostring(active_detail))
            end

            local before_transfer = fgll_v024_adapter.snapshot(fgll_v024_config)
            if before_transfer.error then
                error('pre_transfer_snapshot_failed:' .. tostring(before_transfer.error))
            end
            if (before_transfer.target.regions or 0) > 0 then
                local gate = fgll_v024_opening_sequence.may_transfer_final_region(
                    before_transfer, required_templates, leader_spec.template,
                    fgll_v024_mvp.survival.regionless_bundle)
                if not gate.ready then
                    error('transfer_gate_blocked:' .. table.concat(gate.blockers, ','))
                end
                -- 9. Transfer settlements only after the active-force gate passes.
                local transferred, transfer_detail =
                    fgll_v024_opening_adapter.transfer_regions_to_recipient(
                        fgll_v024_config, fgll_v024_host.recipient, required_templates)
                fgll_v024_log('STEP transfer_regions ok=' .. tostring(transferred)
                    .. ' result=' .. tostring(transfer_detail))
                if not transferred then
                    error('region_transfer_failed:' .. tostring(transfer_detail))
                end
            else
                fgll_v024_log('STEP transfer_regions ok=true result=already_zero_regions')
            end

            -- 10. Verify the final landless opening.
            local final_active_ok, final_active_detail =
                fgll_v024_opening_adapter.verify_active_force(
                    fgll_v024_config, required_templates)
            fgll_v024_log('STEP verify_active_force_final ok=' .. tostring(final_active_ok)
                .. ' result=' .. tostring(final_active_detail))
            if not final_active_ok then
                error('active_force_failed_after_transfer:' .. tostring(final_active_detail))
            end
            local final_snapshot = fgll_v024_adapter.snapshot(fgll_v024_config)
            if final_snapshot.error then
                error('post_transition_snapshot_failed:' .. tostring(final_snapshot.error))
            end
            local assessment = fgll_v024_start_guard.evaluate({
                faction = fgll_v024_config.faction,
                enemy = fgll_v024_config.enemy,
                mvp = fgll_v024_mvp,
            }, final_snapshot)
            if not assessment.ready then
                error('post_opening_preflight:' .. table.concat(assessment.blockers, ','))
            end

            fgll_v024_env.cm:set_saved_value(
                fgll_v024_host.state_key, 'complete', fgll_v024_host.state_group)
            fgll_v024_env.cm:set_saved_value(
                fgll_v024_opening.state_key, 'complete', fgll_v024_opening.state_group)
            fgll_v024_done_this_session = true
            fgll_v024_log('END host_prepare complete=true regions='
                .. tostring(final_snapshot.target.regions)
                .. ' forces=' .. tostring(final_snapshot.target.forces)
                .. ' at_war=' .. tostring(final_snapshot.diplomacy.at_war))
        end)
        if not ok then fgll_v024_log('BLOCKER host_prepare ' .. tostring(err)) end
        fgll_v024_running = false
    end

    fgll_v024_env.cm:add_first_tick_callback(function()
        local ok, session = pcall(fgll_v024_adapter.session, fgll_v024_config)
        if not ok or type(session) ~= 'table'
            or session.campaign ~= fgll_v024_config.campaign
            or session.multiplayer
            or session.local_faction ~= fgll_v024_config.faction then
            return
        end
        core:add_listener(
            'fgll_v024_opening_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == fgll_v024_config.faction
                    and context:faction():is_human()
            end,
            function()
                fgll_v024_env.cm:callback(fgll_v024_prepare_opening,
                    fgll_v024_config.mvp.timing.host_transition_delay or 0.2)
            end,
            false
        )
    end)
end
