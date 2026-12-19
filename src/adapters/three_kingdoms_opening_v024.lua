-- V0.2.4 host-only opening adapter. Call shapes are statically sourced from
-- base/190E scripts. It never follows the commanded-retinue accessor chain;
-- retinue attachment is verified by force cqi, a guarded retinue scan, or
-- guarded embedded state.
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

    local function query_character(template)
        local ok, result = pcall(function()
            return env.cm:query_model():character_for_template(template)
        end)
        if not ok or not valid(result) or result:is_dead() then return nil end
        return result
    end

    local function force_cqi(character)
        if not valid(character) then return nil, nil end
        local ok, force = pcall(function() return character:military_force() end)
        if not ok or not valid(force) then return nil, nil end
        local ok_cqi, cqi = pcall(function() return force:command_queue_index() end)
        if not ok_cqi or type(cqi) ~= 'number' then return nil, nil end
        return cqi, force
    end

    local function is_embedded(character)
        if not valid(character) then return false end
        local ok, result = pcall(function()
            return character:is_embedded_in_military_force()
        end)
        return ok and result == true
    end

    local function retinue_scan_contains(force, character_cqi)
        if not valid(force) or type(character_cqi) ~= 'number' then return nil end
        local ok_list, retinues = pcall(function()
            return force:military_force_retinues()
        end)
        if not ok_list or retinues == nil then return nil end
        local ok_count, count = pcall(function() return retinues:num_items() end)
        if not ok_count or type(count) ~= 'number' then return nil end
        for i = 0, count - 1 do
            local ok_item, retinue = pcall(function() return retinues:item_at(i) end)
            if ok_item and valid(retinue) then
                local ok_cmd, commander = pcall(function()
                    return retinue:retinue_commander()
                end)
                if ok_cmd and valid(commander) then
                    local ok_cqi, cqi = pcall(function() return commander:cqi() end)
                    if ok_cqi and cqi == character_cqi then return true end
                end
            end
        end
        return false
    end

    local function attached_to_force(character, target_force_cqi, target_force)
        if not valid(character) or type(target_force_cqi) ~= 'number' then return false end
        local cqi = force_cqi(character)
        if cqi == target_force_cqi then return true end
        local ok_cqi, character_cqi = pcall(function() return character:cqi() end)
        if ok_cqi and type(character_cqi) == 'number' then
            local scan = retinue_scan_contains(target_force, character_cqi)
            if scan == true then return true end
            if scan == false then return false end
        end
        return is_embedded(character)
    end

    local function unit_count(force)
        local ok, units = pcall(function() return force:unit_list() end)
        if not ok or units == nil then return nil end
        local ok_count, count = pcall(function() return units:num_items() end)
        if not ok_count or type(count) ~= 'number' then return nil end
        return count
    end

    local function verify_active_force(config, required_templates)
        local ok, detail = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead') end
            local leader = host:faction_leader()
            if not valid(leader) or leader:is_dead() then error('host_leader_missing') end
            local leader_template = nil
            for _, spec in ipairs(config.mvp.characters) do
                if spec.role == 'leader' then leader_template = spec.template end
            end
            if leader_template == nil then error('leader_template_missing') end
            if leader:generation_template_key() ~= leader_template then
                error('lu_bu_not_leader')
            end
            local lu_bu = query_character(leader_template)
            if not lu_bu or not lu_bu:has_military_force() then error('lu_bu_no_force') end
            local target_cqi, target_force = force_cqi(lu_bu)
            if target_cqi == nil then error('lu_bu_force_unqueryable') end
            local count = unit_count(target_force)
            if count == nil then error('force_units_unavailable') end
            if count < 1 then error('force_has_no_units') end
            for _, template in ipairs(required_templates or {}) do
                local character = query_character(template)
                if not character then error('required_character_missing:' .. template) end
                if character:faction():name() ~= config.faction then
                    error('required_character_wrong_faction:' .. template)
                end
                if template == leader_template then
                    if not character:has_military_force() then error('leader_has_no_force') end
                elseif not attached_to_force(character, target_cqi, target_force) then
                    error('required_character_not_attached:' .. template)
                end
            end
            return {
                force_cqi = target_cqi, units = count,
                required = #(required_templates or {}),
            }
        end)
        if not ok then return false, tostring(detail) end
        return true, 'active_force_ready:force_cqi=' .. tostring(detail.force_cqi)
            .. ';units=' .. tostring(detail.units)
            .. ';required=' .. tostring(detail.required)
    end

    function A.ensure_character_in_host(config, spec)
        local action = 'already_in_host'
        local ok, err = pcall(function()
            local character = query_character(spec.template)
            if not character then
                if spec.allow_create ~= true then
                    error('character_missing:' .. tostring(spec.template))
                end
                local faction = env.cm:modify_faction(config.faction)
                if not valid(faction) then error('modify_faction_missing') end
                faction:create_character_from_template(
                    'general', spec.subtype, spec.template, true)
                action = 'created'
                character = query_character(spec.template)
                if not character then error('character_create_not_confirmed') end
            end
            if character:faction():name() ~= config.faction then
                local modify = env.cm:modify_character(character:cqi())
                if not valid(modify) then error('modify_character_missing') end
                modify:move_to_faction_and_make_recruited(config.faction)
                action = 'moved'
                character = query_character(spec.template)
                if not character then error('character_move_not_confirmed') end
            end
            if character:faction():name() ~= config.faction then
                error('character_not_in_host:' .. tostring(spec.template))
            end
            local modify = env.cm:modify_character(character:cqi())
            if not valid(modify) then error('modify_character_missing') end
            modify:set_is_deployable(true)
            modify:replenish_action_points()
        end)
        if not ok then return false, tostring(err) end
        return true, action
    end

    function A.ensure_leader(config, spec)
        local placed, place_detail = A.ensure_character_in_host(config, spec)
        if not placed then return false, place_detail end
        local ok, err = pcall(function()
            local character = query_character(spec.template)
            if not character then error('leader_missing_after_place') end
            local modify = env.cm:modify_character(character:cqi())
            if not valid(modify) then error('modify_character_missing') end
            modify:set_is_deployable(true)
            modify:replenish_action_points()
            modify:assign_faction_leader()
        end)
        if not ok then return false, tostring(err) end
        local host = living(config.faction)
        if not host then return false, 'host_missing_after_leader_assignment' end
        local leader = host:faction_leader()
        if not valid(leader) or leader:generation_template_key() ~= spec.template then
            return false, 'leader_assignment_not_confirmed'
        end
        return true, tostring(place_detail) .. ':leader_ready'
    end

    function A.ensure_lu_bu_force(config, leader_spec)
        local ok, detail = pcall(function()
            local lu_bu = query_character(leader_spec.template)
            if not lu_bu then error('lu_bu_missing') end
            if lu_bu:has_military_force() then
                local cqi, force = force_cqi(lu_bu)
                if cqi == nil then error('existing_force_unqueryable') end
                local count = unit_count(force)
                if count == nil or count < 1 then error('existing_force_has_no_units') end
                return {action='existing_force', units=count}
            end
            local host = living(config.faction)
            if not host then error('host_missing') end
            local regions = host:region_list()
            if regions:num_items() > 0 then
                local region = regions:item_at(0)
                if not valid(region) then error('region_query_missing') end
                local region_key = region:name()
                local found, x, y = host:get_valid_spawn_location_in_region(region_key, false)
                if not found or type(x) ~= 'number' or type(y) ~= 'number' then
                    error('no_valid_spawn_location')
                end
                env.cm:create_force_with_existing_general(
                    lu_bu:cqi(), config.faction, config.mvp.opening.unit_list,
                    region_key, x, y, 'new_general', nil, 100)
                lu_bu = query_character(leader_spec.template)
                if not lu_bu or not lu_bu:has_military_force() then
                    error('lu_bu_force_not_created')
                end
                local cqi, force = force_cqi(lu_bu)
                if cqi == nil then error('created_force_unqueryable') end
                local count = unit_count(force)
                if count == nil or count < 1 then error('created_force_has_no_units') end
                return {action='created_force', units=count}
            end
            local forces = host:military_force_list()
            if forces:num_items() < 1 then error('host_has_no_force_and_no_region') end
            local force = forces:item_at(0)
            local ok_q, cqi = pcall(function() return force:command_queue_index() end)
            if not ok_q or type(cqi) ~= 'number' then error('host_force_unqueryable') end
            local modify_model = env.cm:modify_model()
            if not valid(modify_model) then error('modify_model_missing') end
            local modify_force = modify_model:get_modify_military_force(force)
            if not valid(modify_force) then error('modify_force_missing') end
            modify_force:add_existing_character_as_retinue(
                modify_model:get_modify_character(lu_bu), true)
            lu_bu = query_character(leader_spec.template)
            if not attached_to_force(lu_bu, cqi, force) then
                error('lu_bu_not_attached_to_existing_force')
            end
            local count = unit_count(force)
            if count == nil or count < 1 then error('existing_force_has_no_units') end
            return {action='reused_host_force', units=count}
        end)
        if not ok then return false, tostring(detail) end
        return true, detail.action .. ':' .. tostring(detail.units)
    end

    function A.attach_character(config, leader_spec, spec)
        local ok, detail = pcall(function()
            local lu_bu = query_character(leader_spec.template)
            if not lu_bu or not lu_bu:has_military_force() then
                error('lu_bu_force_missing')
            end
            local target_cqi, target_force = force_cqi(lu_bu)
            if target_cqi == nil then error('lu_bu_force_unqueryable') end
            local character = query_character(spec.template)
            if not character then error('character_missing:' .. tostring(spec.template)) end
            if character:faction():name() ~= config.faction then
                error('character_not_in_host:' .. tostring(spec.template))
            end
            if attached_to_force(character, target_cqi, target_force) then
                return {action='already_in_force'}
            end
            if character:has_military_force() then
                error('character_commands_own_force:' .. tostring(spec.template))
            end
            local modify_model = env.cm:modify_model()
            if not valid(modify_model) then error('modify_model_missing') end
            local modify_force = modify_model:get_modify_military_force(target_force)
            if not valid(modify_force) then error('modify_force_missing') end
            local modify_char = modify_model:get_modify_character(character)
            if not valid(modify_char) then error('modify_character_missing') end
            modify_force:add_existing_character_as_retinue(modify_char, true)
            local after = query_character(spec.template)
            if not attached_to_force(after, target_cqi, target_force) then
                error('retinue_attachment_not_confirmed:' .. tostring(spec.template))
            end
            return {action='attached'}
        end)
        if not ok then return false, tostring(detail) end
        return true, detail.action
    end

    function A.ensure_regionless(config)
        local bundle = config.mvp.survival.regionless_bundle
            or config.observed_regionless_bundle
        local faction = living(config.faction)
        if not faction then return false, 'host_missing' end
        if faction:has_effect_bundle(bundle) then return true, 'already_present' end
        local ok, err = pcall(function()
            env.cm:modify_faction(config.faction):apply_effect_bundle(bundle, -1)
        end)
        if not ok then return false, tostring(err) end
        local after = living(config.faction)
        if not after or not after:has_effect_bundle(bundle) then
            return false, 'bundle_not_confirmed'
        end
        return true, 'applied'
    end

    function A.ensure_treasury(config)
        local spec = config.mvp.opening
        local state_group, state_key = spec.state_group, spec.state_key
        local marker = state_key .. '_funds'
        if env.cm:saved_value_exists(marker, state_group) then
            return true, 'funds_once_marker_present'
        end
        local faction = living(config.faction)
        if not faction then return false, 'host_missing' end
        local ok, err = pcall(function()
            local modify = env.cm:modify_faction(config.faction)
            if faction:treasury() < spec.treasury_target then
                modify:increase_treasury(spec.treasury_grant_once)
            end
        end)
        if not ok then return false, tostring(err) end
        env.cm:set_saved_value(marker, 'complete', state_group)
        local after = living(config.faction)
        if not after or after:treasury() < spec.treasury_target then
            return false, 'treasury_target_not_confirmed'
        end
        return true, 'treasury_ready'
    end

    function A.verify_active_force(config, required_templates)
        return verify_active_force(config, required_templates)
    end

    function A.transfer_regions_to_recipient(config, recipient_key, required_templates)
        local ok, detail = pcall(function()
            local host = living(config.faction)
            local recipient = living(recipient_key)
            if not host then error('host_missing_or_dead') end
            if not recipient then error('recipient_missing_or_dead') end
            if recipient_key == config.faction or recipient_key == config.enemy then
                error('unsafe_region_recipient')
            end
            local ready, why = verify_active_force(config, required_templates)
            if not ready then error('active_force_gate:' .. tostring(why)) end
            local region_list = host:region_list()
            local regions = {}
            for i = 0, region_list:num_items() - 1 do
                local region = region_list:item_at(i)
                if not valid(region) then error('region_list_incomplete') end
                regions[#regions + 1] = {key = region:name(), query = region}
            end
            local transferred = 0
            for _, item in ipairs(regions) do
                local still_ready, still_why = verify_active_force(config, required_templates)
                if not still_ready then
                    error('active_force_lost_before_transfer:' .. tostring(still_why))
                end
                local owner = item.query:owning_faction()
                if not valid(owner) or owner:name() ~= config.faction then
                    error('region_owner_changed:' .. tostring(item.key))
                end
                local modify_region = env.cm:modify_model():get_modify_region(item.query)
                if not valid(modify_region) then error('modify_region_missing') end
                modify_region:settlement_gifted_as_if_by_payload(
                    env.cm:modify_faction(recipient_key))
                local after = env.cm:query_model():world():region_manager():region_by_key(item.key)
                if not valid(after) or after:owning_faction():name() ~= recipient_key then
                    error('region_transfer_not_confirmed:' .. tostring(item.key))
                end
                transferred = transferred + 1
            end
            local after_host = living(config.faction)
            if not after_host then error('host_eliminated_during_transfer') end
            if after_host:region_list():num_items() ~= 0 then error('host_still_has_regions') end
            local ready_after, why_after = verify_active_force(config, required_templates)
            if not ready_after then
                error('active_force_lost_after_transfer:' .. tostring(why_after))
            end
            return {transferred = transferred}
        end)
        if not ok then return false, tostring(detail) end
        return true, 'regions_transferred:' .. tostring(detail.transferred)
    end

    return A
end
