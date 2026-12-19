-- V0.2.1 opening corrections; appends to V0.2 host conversion and never edits V0.2.
local env = getfenv(1)
local config = fgll_config
local mvp = config.mvp
local opening = mvp.opening

if opening then
    local adapter = fgll_mvp_adapter(env)
    local host_adapter = fgll_host_transition_adapter(env)
    local opening_adapter = fgll_opening_adapter(env)
    local host_transition = mvp.host_transition

    local function log(message)
        local line = '[FGLL 190 V021 OPENING] ' .. tostring(message)
        if type(env.ModLog) == 'function' then
            local ok = pcall(env.ModLog, line)
            if ok then return end
        end
        if type(env.out) == 'function' then pcall(env.out, line) end
    end

    local running = false

    local function prepare_opening()
        if running then return end
        running = true
        local ok, err = pcall(function()
            local session = adapter.session(config)
            if not session or session.campaign ~= config.campaign
                or session.multiplayer or session.local_faction ~= config.faction
                or session.turn ~= 1 then
                log('SKIP wrong_session_or_turn')
                return
            end

            local snapshot = adapter.snapshot(config)
            if snapshot.error then error('snapshot_incomplete:' .. tostring(snapshot.error)) end

            local leader_ok, leader_detail = opening_adapter.ensure_leader_and_deployable(config)
            log('STEP leader ok=' .. tostring(leader_ok) .. ' result=' .. tostring(leader_detail))
            if not leader_ok then error('leader_failed:' .. tostring(leader_detail)) end

            local army_ok, army_detail = opening_adapter.ensure_starting_army(config)
            log('STEP army ok=' .. tostring(army_ok) .. ' result=' .. tostring(army_detail))
            if not army_ok then error('army_failed:' .. tostring(army_detail)) end

            -- Reassert zero settlements after the starting force exists.
            if host_transition and host_transition.enabled then
                local regions_ok, regions_detail = opening_adapter.reassert_zero_regions(
                    config, host_transition)
                log('STEP regions ok=' .. tostring(regions_ok)
                    .. ' result=' .. tostring(regions_detail))
                if not regions_ok then error('region_reassert_failed:' .. tostring(regions_detail)) end
            end

            local companions_ok, companions_detail = opening_adapter.ensure_companions(config)
            log('STEP companions ok=' .. tostring(companions_ok)
                .. ' result=' .. tostring(companions_detail))
            if not companions_ok then error('companions_failed:' .. tostring(companions_detail)) end

            local funds_ok, funds_detail = opening_adapter.ensure_treasury(config)
            log('STEP funds ok=' .. tostring(funds_ok) .. ' result=' .. tostring(funds_detail))
            if not funds_ok then error('funds_failed:' .. tostring(funds_detail)) end

            local bundle_ok, bundle_detail = opening_adapter.ensure_regionless(config)
            log('STEP survival ok=' .. tostring(bundle_ok)
                .. ' result=' .. tostring(bundle_detail))
            if not bundle_ok then error('survival_failed:' .. tostring(bundle_detail)) end

            local diplomacy = adapter.diplomacy(config)
            if diplomacy.error then error('diplomacy_snapshot_failed:' .. tostring(diplomacy.error)) end
            if diplomacy.vassal_master ~= nil then
                error('unexpected_vassal_master:' .. tostring(diplomacy.vassal_master))
            end
            if diplomacy.at_war ~= true then
                local war_ok, war_detail = adapter.declare_war(config, {
                    primary = config.faction,
                    target = config.enemy,
                })
                log('STEP war ok=' .. tostring(war_ok) .. ' result=' .. tostring(war_detail))
                if not war_ok then error('war_failed:' .. tostring(war_detail)) end
                diplomacy = adapter.diplomacy(config)
                if diplomacy.error or diplomacy.at_war ~= true then
                    error('war_not_confirmed')
                end
            end

            env.cm:set_saved_value(opening.state_key, 'complete', opening.state_group)
            local final = adapter.snapshot(config)
            if final.error then error('post_opening_snapshot_failed:' .. tostring(final.error)) end
            log('END complete regions=' .. tostring(final.target.regions)
                .. ' forces=' .. tostring(final.target.forces)
                .. ' at_war=' .. tostring(final.diplomacy.at_war))
        end)
        if not ok then log('BLOCKER ' .. tostring(err)) end
        running = false
    end

    env.cm:add_first_tick_callback(function()
        local session = adapter.session(config)
        if not session or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            return
        end
        core:add_listener(
            'fgll_v021_opening_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == config.faction
                    and context:faction():is_human()
            end,
            function()
                env.cm:callback(prepare_opening, mvp.timing.opening_delay or 0.8)
            end,
            false
        )
    end)
end
