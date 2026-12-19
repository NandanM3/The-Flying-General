-- V0.2.3 original Momentum engine adapter. All mutations are guarded and statically sourced.
return function(env)
    local A = {}

    local function valid(value)
        if value == nil then return false end
        local ok, is_null = pcall(function() return value:is_null_interface() end)
        return ok and not is_null
    end

    function A.load_state(config)
        local spec = config.mvp.momentum
        local ok, result = pcall(function()
            if not env.cm:saved_value_exists(spec.state_key, spec.state_group) then
                return {exists=false}
            end
            local raw = env.cm:get_saved_value(spec.state_key, spec.state_group)
            return {exists=true, raw=raw}
        end)
        if not ok then return {error=tostring(result)} end
        return result
    end

    function A.save_state(config, raw)
        local spec = config.mvp.momentum
        env.cm:set_saved_value(spec.state_key, raw, spec.state_group)
        return true
    end

    function A.replenish_leader(config)
        local ok, err = pcall(function()
            local lu_bu = env.cm:query_model():character_for_template(
                '3k_main_template_historical_lu_bu_hero_fire')
            if not valid(lu_bu) or lu_bu:is_dead() then error('lu_bu_missing') end
            env.cm:modify_character(lu_bu:cqi()):replenish_action_points()
        end)
        if not ok then return false, tostring(err) end
        return true, 'leader_action_points_replenished'
    end

    function A.grant_treasury(config, amount)
        local ok, err = pcall(function()
            env.cm:modify_faction(config.faction):increase_treasury(amount)
        end)
        if not ok then return false, tostring(err) end
        return true, 'treasury_granted:' .. tostring(amount)
    end

    function A.raid_count(config)
        local ok, count = pcall(function()
            local faction = env.cm:query_faction(config.faction)
            if not valid(faction) then return 0 end
            local forces = faction:military_force_list()
            local raids = 0
            for i=0, forces:num_items()-1 do
                local force = forces:item_at(i)
                if valid(force) and force:active_stance() == 'MILITARY_FORCE_ACTIVE_STANCE_TYPE_LAND_RAID' then
                    raids = raids + 1
                end
            end
            return raids
        end)
        if not ok then return nil end
        return count
    end

    return A
end
