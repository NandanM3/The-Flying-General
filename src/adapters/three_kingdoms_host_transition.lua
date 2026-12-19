-- V0.2 host-only engine operations, isolated from reusable rules.
-- Call shapes below are statically observed in base/190E scripts and remain
-- runtime-unverified for this exact host transition.
return function(env)
    local A = {}

    local function valid(object)
        if object == nil then return false end
        local ok, is_null = pcall(function() return object:is_null_interface() end)
        return ok and not is_null
    end

    local function living_faction(key)
        local result = env.cm:query_faction(key)
        if not valid(result) or result:is_dead() then return nil end
        return result
    end

    function A.force_commander_template(config)
        local host = living_faction(config.faction)
        if not host then return nil, 'host_missing_or_dead' end
        local leader = host:faction_leader()
        if valid(leader) and not leader:is_dead() and leader:has_military_force() then
            return leader:generation_template_key()
        end
        local characters = host:character_list()
        for i = 0, characters:num_items() - 1 do
            local character = characters:item_at(i)
            if valid(character) and not character:is_dead() and character:has_military_force() then
                return character:generation_template_key()
            end
        end
        return nil, 'host_has_no_force_commander'
    end

    function A.assign_faction_leader(config, template)
        local ok, err = pcall(function()
            local character = env.cm:query_model():character_for_template(template)
            if not valid(character) or character:is_dead() then error('leader_missing_or_dead') end
            if character:faction():name() ~= config.faction then error('leader_not_in_host_faction') end
            env.cm:modify_character(character:cqi()):assign_faction_leader()
        end)
        if not ok then return false, tostring(err) end
        local host = living_faction(config.faction)
        if not host then return false, 'host_missing_after_leader_assignment' end
        local leader = host:faction_leader()
        if not valid(leader) or leader:generation_template_key() ~= template then
            return false, 'leader_assignment_not_confirmed'
        end
        return true, 'leader_assigned'
    end

    function A.add_to_host_force(config, commander_template, character_template)
        local ok, err = pcall(function()
            local model = env.cm:query_model()
            local commander = model:character_for_template(commander_template)
            local character = model:character_for_template(character_template)
            if not valid(commander) or commander:is_dead() then error('commander_missing_or_dead') end
            if not valid(character) or character:is_dead() then error('retinue_missing_or_dead') end
            if commander:faction():name() ~= config.faction
                or character:faction():name() ~= config.faction then
                error('force_members_not_in_host')
            end
            if not commander:has_military_force() then error('commander_has_no_force') end
            if not character:has_military_force() then
                local modify_model = env.cm:modify_model()
                local modify_force = modify_model:get_modify_military_force(commander:military_force())
                modify_force:add_existing_character_as_retinue(
                    modify_model:get_modify_character(character), true)
            end
        end)
        if not ok then return false, tostring(err) end
        local model = env.cm:query_model()
        local commander = model:character_for_template(commander_template)
        local character = model:character_for_template(character_template)
        if not valid(commander) or not valid(character) or not character:has_military_force() then
            return false, 'retinue_attachment_not_confirmed'
        end
        return true, 'attached_or_already_in_force'
    end

    function A.transfer_regions_to_recipient(config, recipient_key)
        local ok, result = pcall(function()
            local host = living_faction(config.faction)
            local recipient = living_faction(recipient_key)
            if not host then error('host_missing_or_dead') end
            if not recipient then error('recipient_missing_or_dead') end
            if recipient_key == config.faction or recipient_key == config.enemy then
                error('unsafe_region_recipient')
            end
            if host:military_force_list():num_items() < 1 then error('host_has_no_force') end

            local region_list = host:region_list()
            local regions = {}
            for i = 0, region_list:num_items() - 1 do
                local region = region_list:item_at(i)
                if not valid(region) then error('region_list_incomplete') end
                regions[#regions + 1] = {key = region:name(), query = region}
            end

            for _, item in ipairs(regions) do
                local owner = item.query:owning_faction()
                if not valid(owner) or owner:name() ~= config.faction then
                    error('region_owner_changed:' .. tostring(item.key))
                end
                local modify_region = env.cm:modify_model():get_modify_region(item.query)
                modify_region:settlement_gifted_as_if_by_payload(env.cm:modify_faction(recipient_key))
                local after = env.cm:query_model():world():region_manager():region_by_key(item.key)
                if not valid(after) or after:owning_faction():name() ~= recipient_key then
                    error('region_transfer_not_confirmed:' .. tostring(item.key))
                end
            end

            local after_host = living_faction(config.faction)
            if not after_host then error('host_eliminated_during_transfer') end
            if after_host:region_list():num_items() ~= 0 then error('host_still_has_regions') end
            if after_host:military_force_list():num_items() < 1 then error('host_force_lost_during_transfer') end
            return #regions
        end)
        if not ok then return false, tostring(result) end
        return true, 'regions_transferred:' .. tostring(result)
    end

    return A
end
