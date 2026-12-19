-- V0.2.1 opening corrections. Host-only operations observed in 190E scripts.
-- Runtime call shapes are statically sourced and require manual verification.
return function(env)
    local A = {}

    local function valid(value)
        if value == nil then return false end
        local ok, result = pcall(function() return value:is_null_interface() end)
        return ok and not result
    end

    local function living(key)
        local ok, value = pcall(function() return env.cm:query_faction(key) end)
        if not ok or not valid(value) or value:is_dead() then return nil end
        return value
    end

    function A.ensure_regionless(config)
        local f = living(config.faction)
        if not f then return false, 'host_missing' end
        if f:has_effect_bundle(config.observed_regionless_bundle) then
            return true, 'already_present'
        end
        local ok, err = pcall(function()
            env.cm:modify_faction(config.faction):apply_effect_bundle(
                config.observed_regionless_bundle, -1)
        end)
        if not ok then return false, tostring(err) end
        local after = living(config.faction)
        if not after or not after:has_effect_bundle(config.observed_regionless_bundle) then
            return false, 'bundle_not_confirmed'
        end
        return true, 'applied'
    end

    function A.ensure_leader_and_deployable(config)
        local ok, err = pcall(function()
            local model = env.cm:query_model()
            local lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
            if not valid(lu_bu) or lu_bu:is_dead() then error('lu_bu_missing') end
            if lu_bu:faction():name() ~= config.faction then
                env.cm:modify_character(lu_bu:cqi()):move_to_faction_and_make_recruited(config.faction)
            end
            lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
            local modified = env.cm:modify_character(lu_bu:cqi())
            modified:set_is_deployable(true)
            modified:replenish_action_points()
            modified:assign_faction_leader()
        end)
        if not ok then return false, tostring(err) end
        local model = env.cm:query_model()
        local lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
        local f = living(config.faction)
        if not valid(lu_bu) or not f or lu_bu:is_dead()
            or lu_bu:faction():name() ~= config.faction then
            return false, 'lu_bu_not_confirmed_in_host'
        end
        local leader = f:faction_leader()
        if not valid(leader) or leader:generation_template_key()
            ~= '3k_main_template_historical_lu_bu_hero_fire' then
            return false, 'leader_not_confirmed'
        end
        return true, 'leader_ready'
    end

    function A.ensure_starting_army(config)
        local ok, detail = pcall(function()
            local model = env.cm:query_model()
            local lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
            if not valid(lu_bu) or lu_bu:is_dead() then error('lu_bu_missing') end

            local force
            if lu_bu:has_military_force() then
                force = lu_bu:military_force()
            elseif lu_bu:commanded_military_force_retinue() ~= nil then
                force = lu_bu:commanded_military_force_retinue():owning_military_force()
            end

            if not force or force:is_null_interface() then
                local host = living(config.faction)
                if not host then error('host_missing') end
                local regions = host:region_list()
                if regions:num_items() > 0 then
                    local region = regions:item_at(0)
                    local region_key = region:name()
                    local found, x, y = host:get_valid_spawn_location_in_region(region_key, false)
                    if not found or type(x) ~= 'number' or type(y) ~= 'number' then
                        error('no_valid_spawn_location')
                    end
                    env.cm:create_force_with_existing_general(
                        lu_bu:cqi(), config.faction, config.mvp.opening.unit_list,
                        region_key, x, y, 'new_general', nil, 100)
                    lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
                    if not valid(lu_bu) or not lu_bu:has_military_force() then
                        error('starting_army_not_created')
                    end
                    force = lu_bu:military_force()
                else
                    local forces = host:military_force_list()
                    if forces:num_items() < 1 then error('host_has_no_force') end
                    force = forces:item_at(0)
                    env.cm:modify_model():get_modify_military_force(force)
                        :add_existing_character_as_retinue(
                            env.cm:modify_model():get_modify_character(lu_bu), true)
                    lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
                    if not valid(lu_bu) then error('lu_bu_missing_after_force_attach') end
                end
            end

            local unit_count = force:unit_list():num_items()
            if unit_count < config.mvp.opening.min_units then
                -- Do not invent replacement unit APIs; preserve existing force and report below.
                return {unit_count = unit_count, result = 'existing_force_below_target'}
            end
            return {unit_count = unit_count, result = 'army_ready'}
        end)
        if not ok then return false, tostring(detail) end
        if not detail then return false, 'army_result_missing' end
        if detail.result == 'army_ready' or detail.unit_count >= 1 then
            return true, detail.result .. ':' .. tostring(detail.unit_count)
        end
        return false, 'army_not_ready'
    end

    function A.ensure_companions(config)
        local results = {}
        local model = env.cm:query_model()
        local lu_bu = model:character_for_template('3k_main_template_historical_lu_bu_hero_fire')
        if not valid(lu_bu) or lu_bu:is_dead() then return false, 'lu_bu_missing' end

        for _, template in ipairs({
            '3k_main_template_historical_lady_diao_chan_hero_water',
            '3k_main_template_historical_gao_shun_hero_fire',
        }) do
            local ok, err = pcall(function()
                local character = env.cm:query_model():character_for_template(template)
                if not valid(character) or character:is_dead() then error('companion_missing:' .. template) end
                if character:faction():name() ~= config.faction then
                    env.cm:modify_character(character:cqi()):move_to_faction_and_make_recruited(config.faction)
                end
                character = env.cm:query_model():character_for_template(template)
                env.cm:modify_character(character:cqi()):set_is_deployable(true)
                env.cm:modify_character(character:cqi()):replenish_action_points()

                if lu_bu:has_military_force() and not character:has_military_force()
                    and not character:is_embedded_in_military_force() then
                    env.cm:modify_model():get_modify_military_force(lu_bu:military_force())
                        :add_existing_character_as_retinue(
                            env.cm:modify_model():get_modify_character(character), true)
                end
            end)
            if not ok then return false, tostring(err) end
            results[#results + 1] = template
        end
        return true, table.concat(results, ',')
    end

    function A.ensure_treasury(config)
        local spec = config.mvp.opening
        local state_group, state_key = spec.state_group, spec.state_key
        if env.cm:saved_value_exists(state_key .. '_funds', state_group) then
            return true, 'funds_once_marker_present'
        end
        local f = living(config.faction)
        if not f then return false, 'host_missing' end
        local ok, err = pcall(function()
            local modify = env.cm:modify_faction(config.faction)
            if f:treasury() < spec.treasury_target then
                modify:increase_treasury(spec.treasury_grant_once)
            end
        end)
        if not ok then return false, tostring(err) end
        env.cm:set_saved_value(state_key .. '_funds', 'complete', state_group)
        local after = living(config.faction)
        if not after or after:treasury() < spec.treasury_target then
            return false, 'treasury_target_not_confirmed'
        end
        return true, 'treasury_ready'
    end

    function A.reassert_zero_regions(config, host_transition)
        local host = living(config.faction)
        if not host then return false, 'host_missing' end
        if host:region_list():num_items() == 0 then
            if host:military_force_list():num_items() < 1 then
                return false, 'host_has_no_force'
            end
            return true, 'already_zero_regions'
        end
        local recipient = living(host_transition.recipient)
        if not recipient then return false, 'recipient_missing' end
        local ok, err = pcall(function()
            local region_list = host:region_list()
            for i = region_list:num_items() - 1, 0, -1 do
                local region = region_list:item_at(i)
                env.cm:modify_model():get_modify_region(region)
                    :settlement_gifted_as_if_by_payload(
                        env.cm:modify_faction(host_transition.recipient))
            end
        end)
        if not ok then return false, tostring(err) end
        local after = living(config.faction)
        if not after or after:region_list():num_items() ~= 0 then
            return false, 'regions_still_owned'
        end
        if after:military_force_list():num_items() < 1 then
            return false, 'host_force_lost'
        end
        return true, 'regions_transferred'
    end

    return A
end
