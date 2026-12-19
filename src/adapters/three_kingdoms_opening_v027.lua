-- V0.2.7 staged-opening adapter. Engine calls only; ordering and gating live
-- in bootstrap_v027_opening.lua.
--
-- Evidence levels (see references/VERIFIED_API.md):
--   runtime-verified (V0.2.5/V0.2.6 logs): cm:modify_character(cqi) with
--     move_to_faction_and_make_recruited / set_is_deployable /
--     replenish_action_points / assign_faction_leader; diplomacy_manager
--     get_vassal_master / is_at_war_with; query_faction:treasury().
--   static source evidence, never reached at runtime:
--     diplomacy_manager:apply_automatic_deal_between_factions (base manager;
--     DLC05 uses the independence deal), diplomacy_manager:force_declare_war.
--   public 3K reference only: QUERY_FACTION can_apply_automatic_diplomatic_deal
--     / is_vassal; MODIFY_MODEL get_modify_military_force;
--     MODIFY_MILITARY_FORCE add_existing_character_as_retinue; QUERY_MILITARY_FORCE
--     has_general / character_list / military_force_retinues / is_armed_citizenry.
-- V0.2.6 showed a documented method can be nil at runtime, so every method in
-- the last group is looked up first; a missing one is reported as
-- method_missing:<name> and the stage fails without calling anything else.
return function(env)
    local A = {}

    -- Run one engine call; re-raise any error prefixed with a stable label.
    local function call(label, fn)
        local ok, result = pcall(fn)
        if not ok then error(label .. ':' .. tostring(result), 0) end
        return result
    end

    local function valid(value)
        if value == nil then return false end
        local ok, result = pcall(function() return value:is_null_interface() end)
        return ok and not result
    end

    -- Look up a method without calling it. Returns the function or nil.
    local function method(object, name)
        if object == nil then return nil end
        local ok, fn = pcall(function() return object[name] end)
        if ok and type(fn) == 'function' then return fn end
        return nil
    end

    -- Call a method that must exist; a missing one raises method_missing:<label>.
    local function invoke(object, name, label, ...)
        local fn = method(object, name)
        if fn == nil then error('method_missing:' .. label, 0) end
        local args = {...}
        local count = select('#', ...)
        return call(label, function() return fn(object, unpack(args, 1, count)) end)
    end

    local function probe_value(fn)
        local ok, value = pcall(fn)
        if not ok then return 'err' end
        if value == nil then return 'nil' end
        return tostring(value)
    end

    -- Optional boolean read through a looked-up method: true/false, or the
    -- string 'unavailable' (method missing) / 'err' (call raised).
    local function optional_bool(object, name)
        local fn = method(object, name)
        if fn == nil then return 'unavailable' end
        local ok, value = pcall(fn, object)
        if not ok then return 'err' end
        if type(value) ~= 'boolean' then return 'err' end
        return value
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

    local function vassal_master(key)
        local master = env.diplomacy_manager:get_vassal_master(key)
        if master == nil or not valid(master) then return nil end
        local name = master:name()
        if type(name) ~= 'string' or name == '' then return nil end
        return name
    end

    local function at_war(a, b)
        local ok, value = pcall(function()
            return env.diplomacy_manager:is_at_war_with(a, b)
        end)
        if not ok then return 'err' end
        return value == true
    end

    local function force_cqi_of(character)
        if not valid(character) then return nil end
        local ok, force = pcall(function() return character:military_force() end)
        if not ok or not valid(force) then return nil end
        local ok_cqi, cqi = pcall(function() return force:command_queue_index() end)
        if not ok_cqi or type(cqi) ~= 'number' then return nil end
        return cqi
    end

    local function count_of(list_fn)
        local ok, list = pcall(list_fn)
        if not ok or list == nil then return nil end
        local ok_n, n = pcall(function() return list:num_items() end)
        if not ok_n or type(n) ~= 'number' then return nil end
        return n
    end

    local function unit_count(force)
        return count_of(function() return force:unit_list() end)
    end

    -- Number of retinues in a force, or nil when it cannot be read.
    local function retinue_count(force)
        local fn = method(force, 'military_force_retinues')
        if fn == nil then return nil end
        return count_of(function() return fn(force) end)
    end

    -- true/false when the force's character_list can be read, nil otherwise.
    local function character_list_contains(force, cqi)
        local fn = method(force, 'character_list')
        if fn == nil then return nil end
        local ok, list = pcall(fn, force)
        if not ok or list == nil then return nil end
        local n = count_of(function() return list end)
        if n == nil then return nil end
        for i = 0, n - 1 do
            local ok_item, item = pcall(function() return list:item_at(i) end)
            if ok_item and valid(item) then
                local ok_cqi, value = pcall(function() return item:cqi() end)
                if ok_cqi and value == cqi then return true end
            end
        end
        return false
    end

    -- true/false when the retinue commanders can be read, nil otherwise.
    local function retinue_contains(force, cqi)
        local fn = method(force, 'military_force_retinues')
        if fn == nil then return nil end
        local ok, list = pcall(fn, force)
        if not ok or list == nil then return nil end
        local n = count_of(function() return list end)
        if n == nil then return nil end
        local readable = false
        for i = 0, n - 1 do
            local ok_item, retinue = pcall(function() return list:item_at(i) end)
            if ok_item and valid(retinue) then
                local ok_cmd, commander = pcall(function() return retinue:retinue_commander() end)
                if ok_cmd and valid(commander) then
                    readable = true
                    local ok_cqi, value = pcall(function() return commander:cqi() end)
                    if ok_cqi and value == cqi then return true end
                end
            end
        end
        if not readable and n > 0 then return nil end
        return false
    end

    local function general_template(force)
        local ok, general = pcall(function() return force:general_character() end)
        if not ok or not valid(general) then return nil end
        local ok_t, template = pcall(function() return general:generation_template_key() end)
        if ok_t and type(template) == 'string' then return template end
        return nil
    end

    local function has_general(force)
        local value = optional_bool(force, 'has_general')
        if value == true or value == false then return value end
        return general_template(force) ~= nil
    end

    local function force_by_cqi(host, cqi)
        if not host or type(cqi) ~= 'number' then return nil end
        local forces = host:military_force_list()
        for i = 0, forces:num_items() - 1 do
            local force = forces:item_at(i)
            if valid(force) then
                local ok, value = pcall(function() return force:command_queue_index() end)
                if ok and value == cqi then return force end
            end
        end
        return nil
    end

    local function leader_template_of(config)
        for _, spec in ipairs(config.mvp.characters) do
            if spec.role == 'leader' then return spec.template end
        end
    end

    -- Stage 1: independence from the configured master. Needs no character
    -- or army. Returns a result table; never raises.
    function A.independence(config)
        local spec = config.mvp.diplomacy
        local r = {ok = false, confirmed = false, precheck = 'not_run', returned = 'not_called'}
        local ok, err = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead', 0) end
            r.master_before = vassal_master(config.faction)
            if r.master_before == nil then
                r.detail = 'already_independent'
                return
            end
            if r.master_before ~= spec.independence_target then
                error('unexpected_master:' .. tostring(r.master_before), 0)
            end
            local master = living(r.master_before)
            if not master then error('master_missing_or_dead', 0) end
            -- Read-only validity check documented on QUERY_FACTION. The
            -- parameters mirror what the base diplomacy manager passes.
            local can_apply = method(host, 'can_apply_automatic_diplomatic_deal')
            if can_apply == nil then
                r.precheck = 'unavailable'
            else
                local ok_c, value = pcall(can_apply, host, spec.independence_deal, master,
                    'faction_key:' .. r.master_before)
                if not ok_c then
                    r.precheck = 'err'
                    r.precheck_error = tostring(value)
                elseif type(value) == 'boolean' then
                    r.precheck = value
                else
                    r.precheck = 'err'
                end
            end
            if r.precheck == false then
                -- Never force a deal the engine itself says is invalid now.
                error('precheck_rejected', 0)
            end
            local returned = invoke(env.diplomacy_manager, 'apply_automatic_deal_between_factions',
                'diplomacy_manager.apply_automatic_deal_between_factions',
                config.faction, r.master_before, spec.independence_deal, true)
            r.returned = tostring(returned)
            r.detail = returned == true and 'deal_applied' or 'deal_not_applied'
        end)
        if not ok then r.detail = tostring(err) end
        -- Postcondition, always read back from the engine.
        local ok_after, master_after = pcall(vassal_master, config.faction)
        if ok_after then r.master_after = master_after else r.master_after = 'err' end
        local host_after = living(config.faction)
        if host_after then
            r.is_vassal_after = optional_bool(host_after, 'is_vassal')
        else
            r.is_vassal_after = 'err'
        end
        if r.master_before ~= nil and r.master_before ~= 'err' then
            r.war_with_master_after = at_war(config.faction, r.master_before)
        end
        r.war_with_enemy_after = at_war(config.faction, config.enemy)
        r.confirmed = ok_after and master_after == nil and r.is_vassal_after ~= true
            and r.is_vassal_after ~= 'err'
        if r.confirmed and r.detail ~= 'already_independent' and r.returned ~= 'true' then
            r.detail = tostring(r.detail) .. ';confirmed_by_readback'
        end
        if not r.confirmed and ok and r.detail ~= nil then
            r.detail = tostring(r.detail) .. ';not_confirmed'
        end
        r.ok = r.confirmed
        return r
    end

    -- Stage 2: war with the configured enemy. Returns ok, detail.
    function A.ensure_war(config)
        local ok, detail = pcall(function()
            local now = at_war(config.faction, config.enemy)
            if now == true then return 'already_at_war' end
            if now == 'err' then error('war_query_failed', 0) end
            local returned = invoke(env.diplomacy_manager, 'force_declare_war',
                'diplomacy_manager.force_declare_war', config.faction, config.enemy, true)
            if at_war(config.faction, config.enemy) ~= true then
                error('war_not_confirmed:returned=' .. tostring(returned), 0)
            end
            return 'war_declared'
        end)
        if not ok then return false, tostring(detail) end
        return true, detail
    end

    -- Stage 3: read-only choice of an existing host army. Returns a table:
    -- {ok, cqi, units, retinues, general, free_slots, lines={...}, detail}.
    function A.select_anchor(config)
        local opening = config.mvp.opening
        local max_retinues = opening.max_retinues_per_force or 3
        local r = {ok = false, lines = {}}
        local ok, err = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead', 0) end
            local forces = host:military_force_list()
            local best = nil
            for i = 0, forces:num_items() - 1 do
                local force = forces:item_at(i)
                if valid(force) then
                    local ok_cqi, cqi = pcall(function() return force:command_queue_index() end)
                    local units = unit_count(force)
                    local retinues = retinue_count(force)
                    local general = general_template(force)
                    local armed = optional_bool(force, 'is_armed_citizenry')
                    local eligible = ok_cqi and type(cqi) == 'number'
                        and has_general(force)
                        and type(units) == 'number' and units >= (opening.guard_min_units or 1)
                        and armed ~= true
                        and (retinues == nil or retinues < max_retinues)
                    r.lines[#r.lines + 1] = 'force_cqi=' .. probe_value(function() return cqi end)
                        .. ' general=' .. tostring(general)
                        .. ' units=' .. tostring(units)
                        .. ' retinues=' .. tostring(retinues)
                        .. ' armed_citizenry=' .. tostring(armed)
                        .. ' eligible=' .. tostring(eligible and true or false)
                    if eligible then
                        local free = retinues and (max_retinues - retinues) or 0
                        local candidate = {cqi = cqi, units = units, retinues = retinues,
                                           general = general, free_slots = free}
                        if best == nil or free > best.free_slots
                            or (free == best.free_slots and units > best.units) then
                            best = candidate
                        end
                    end
                end
            end
            if best == nil then error('no_eligible_army', 0) end
            for key, value in pairs(best) do r[key] = value end
            r.ok = true
            r.detail = 'force_cqi=' .. tostring(best.cqi) .. ';general=' .. tostring(best.general)
                .. ';units=' .. tostring(best.units) .. ';retinues=' .. tostring(best.retinues)
        end)
        if not ok then r.detail = tostring(err) end
        return r
    end

    -- Read-only: is the anchor army still a living host army with a general?
    function A.anchor_status(config, anchor_cqi)
        local ok, detail = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead', 0) end
            local force = force_by_cqi(host, anchor_cqi)
            if not force then error('anchor_missing:' .. tostring(anchor_cqi), 0) end
            if not has_general(force) then error('anchor_has_no_general', 0) end
            local units = unit_count(force)
            if type(units) ~= 'number' then error('anchor_units_unavailable', 0) end
            if units < (config.mvp.opening.guard_min_units or 1) then
                error('anchor_units_below_minimum:' .. tostring(units), 0)
            end
            return 'force_cqi=' .. tostring(anchor_cqi) .. ';units=' .. tostring(units)
                .. ';retinues=' .. tostring(retinue_count(force))
        end)
        if not ok then return false, tostring(detail) end
        return true, detail
    end

    -- Move a character into the host when needed (runtime-verified call).
    -- Never creates characters in V0.2.7.
    function A.ensure_character_in_host(config, spec)
        local action = 'already_in_host'
        local ok, err = pcall(function()
            local character = query_character(spec.template)
            if not character then error('character_missing:' .. tostring(spec.template), 0) end
            if character:faction():name() ~= config.faction then
                local modify = env.cm:modify_character(character:cqi())
                if not valid(modify) then error('modify_character_missing', 0) end
                call('move_to_faction_and_make_recruited', function()
                    modify:move_to_faction_and_make_recruited(config.faction)
                end)
                action = 'moved'
                character = query_character(spec.template)
                if not character then error('character_move_not_confirmed', 0) end
            end
            if character:faction():name() ~= config.faction then
                error('character_not_in_host:' .. tostring(spec.template), 0)
            end
            local modify = env.cm:modify_character(character:cqi())
            if not valid(modify) then error('modify_character_missing', 0) end
            call('set_is_deployable', function() modify:set_is_deployable(true) end)
            call('replenish_action_points', function() modify:replenish_action_points() end)
        end)
        if not ok then return false, tostring(err) end
        return true, action
    end

    function A.ensure_leader(config, spec)
        local placed, place_detail = A.ensure_character_in_host(config, spec)
        if not placed then return false, place_detail end
        local ok, err = pcall(function()
            local character = query_character(spec.template)
            if not character then error('leader_missing_after_place', 0) end
            local modify = env.cm:modify_character(character:cqi())
            if not valid(modify) then error('modify_character_missing', 0) end
            call('assign_faction_leader', function() modify:assign_faction_leader() end)
        end)
        if not ok then return false, tostring(err) end
        if not A.is_leader(config, spec.template) then
            return false, 'leader_assignment_not_confirmed'
        end
        return true, tostring(place_detail) .. ':leader_ready'
    end

    function A.is_leader(config, template)
        local host = living(config.faction)
        if not host then return false end
        local ok, leader = pcall(function() return host:faction_leader() end)
        if not ok or not valid(leader) then return false end
        local ok_t, value = pcall(function() return leader:generation_template_key() end)
        return ok_t and value == template
    end

    -- Stage 5 request: join a host character to the anchor army as a retinue
    -- general. Makes at most one engine mutation. Returns ok, detail; ok means
    -- the request was made (or was unnecessary), not that it took effect.
    function A.request_retinue(config, spec, anchor_cqi)
        local opening = config.mvp.opening
        local ok, detail = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead', 0) end
            local character = query_character(spec.template)
            if not character then error('character_missing', 0) end
            if character:faction():name() ~= config.faction then
                error('character_not_in_host', 0)
            end
            local force = force_by_cqi(host, anchor_cqi)
            if not force then error('anchor_missing:' .. tostring(anchor_cqi), 0) end
            local cqi = character:cqi()
            local current = force_cqi_of(character)
            if current == anchor_cqi or character_list_contains(force, cqi) == true
                or retinue_contains(force, cqi) == true then
                return 'already_in_anchor'
            end
            if current ~= nil then error('character_in_other_force:' .. tostring(current), 0) end
            local retinues = retinue_count(force)
            if retinues ~= nil and retinues >= (opening.max_retinues_per_force or 3) then
                error('anchor_retinues_full:' .. tostring(retinues), 0)
            end
            local modify_model = invoke(env.cm, 'modify_model', 'cm.modify_model')
            if not valid(modify_model) then error('modify_model_missing', 0) end
            local modify_force = invoke(modify_model, 'get_modify_military_force',
                'modify_model.get_modify_military_force', force)
            if not valid(modify_force) then error('modify_military_force_missing', 0) end
            -- Look the method up before touching the character, so a missing
            -- method changes nothing.
            if method(modify_force, 'add_existing_character_as_retinue') == nil then
                error('method_missing:modify_military_force.add_existing_character_as_retinue', 0)
            end
            local modify_character = env.cm:modify_character(cqi)
            if not valid(modify_character) then error('modify_character_missing', 0) end
            invoke(modify_force, 'add_existing_character_as_retinue',
                'modify_military_force.add_existing_character_as_retinue',
                modify_character, opening.retinue_units_at_max_health ~= false)
            return 'requested:force_cqi=' .. tostring(anchor_cqi)
                .. ';retinues_before=' .. tostring(retinues)
        end)
        if not ok then return false, tostring(detail) end
        return true, detail
    end

    -- Read-only: is the character now part of the anchor army? Every
    -- observation is reported because how the engine exposes a retinue
    -- general (has_military_force true or false) is itself unknown.
    function A.deploy_status(config, template, anchor_cqi)
        local character = query_character(template)
        if not character then return false, 'character_missing' end
        local ok, detail = pcall(function()
            local owner = character:faction():name()
            if owner ~= config.faction then return {attached = false, text = 'wrong_faction:' .. owner} end
            local cqi = character:cqi()
            local host = living(config.faction)
            local force = host and force_by_cqi(host, anchor_cqi) or nil
            if not force then return {attached = false, text = 'anchor_missing'} end
            local current = force_cqi_of(character)
            local in_list = character_list_contains(force, cqi)
            local in_retinues = retinue_contains(force, cqi)
            local attached = current == anchor_cqi or in_list == true or in_retinues == true
            if current ~= nil and current ~= anchor_cqi then attached = false end
            local text = 'has_force=' .. probe_value(function() return character:has_military_force() end)
                .. ';force_cqi=' .. tostring(current)
                .. ';in_character_list=' .. tostring(in_list)
                .. ';in_retinues=' .. tostring(in_retinues)
                .. ';is_deployed=' .. tostring(optional_bool(character, 'is_deployed'))
                .. ';embedded=' .. tostring(optional_bool(character, 'is_embedded_in_military_force'))
                .. ';anchor_retinues=' .. tostring(retinue_count(force))
                .. ';anchor_units=' .. tostring(unit_count(force))
            return {attached = attached, text = text}
        end)
        if not ok then return false, 'status_error:' .. tostring(detail) end
        return detail.attached, detail.text
    end

    function A.ensure_treasury(config)
        local spec = config.mvp.opening
        local marker = spec.state_key .. '_funds'
        if env.cm:saved_value_exists(marker, spec.state_group) then
            return true, 'funds_once_marker_present'
        end
        local faction = living(config.faction)
        if not faction then return false, 'host_missing' end
        local before = nil
        local ok, err = pcall(function()
            before = call('treasury', function() return faction:treasury() end)
            if type(before) ~= 'number' then error('treasury_not_number', 0) end
            if before < spec.treasury_target then
                local modify = env.cm:modify_faction(config.faction)
                if not valid(modify) then error('modify_faction_missing', 0) end
                invoke(modify, 'increase_treasury', 'modify_faction.increase_treasury',
                    spec.treasury_grant_once)
            end
        end)
        if not ok then return false, tostring(err) .. ';before=' .. tostring(before) end
        env.cm:set_saved_value(marker, 'complete', spec.state_group)
        local after = living(config.faction)
        local after_value = after and probe_value(function() return after:treasury() end) or 'nil'
        local values = 'before=' .. tostring(before) .. ';after=' .. tostring(after_value)
        if tonumber(after_value) == nil or tonumber(after_value) < spec.treasury_target then
            return false, 'treasury_target_not_confirmed:' .. values
        end
        return true, 'treasury_ready:' .. values
    end

    function A.ensure_regionless(config)
        local bundle = config.mvp.survival.regionless_bundle
        local faction = living(config.faction)
        if not faction then return false, 'host_missing' end
        if faction:has_effect_bundle(bundle) then return true, 'already_present' end
        local ok, err = pcall(function()
            env.cm:modify_faction(config.faction):apply_effect_bundle(
                bundle, config.mvp.survival.duration or -1)
        end)
        if not ok then return false, tostring(err) end
        local after = living(config.faction)
        if not after or not after:has_effect_bundle(bundle) then
            return false, 'bundle_not_confirmed'
        end
        return true, 'applied'
    end

    -- Read-only recipient facts for the landless gate.
    function A.recipient_status(config, recipient_key)
        local recipient = living(recipient_key)
        if not recipient then return {alive = false} end
        return {alive = true, at_war = at_war(config.faction, recipient_key)}
    end

    function A.region_count(config)
        local host = living(config.faction)
        if not host then return nil end
        return count_of(function() return host:region_list() end)
    end

    -- Gift every host settlement to recipient_key. still_ready() is called
    -- before each gift and after the last; any false stops the transfer.
    function A.transfer_regions_to_recipient(config, recipient_key, still_ready)
        local ok, detail = pcall(function()
            local host = living(config.faction)
            if not host then error('host_missing_or_dead', 0) end
            if not living(recipient_key) then error('recipient_missing_or_dead', 0) end
            if recipient_key == config.faction or recipient_key == config.enemy then
                error('unsafe_region_recipient', 0)
            end
            local region_list = host:region_list()
            local regions = {}
            for i = 0, region_list:num_items() - 1 do
                local region = region_list:item_at(i)
                if not valid(region) then error('region_list_incomplete', 0) end
                regions[#regions + 1] = {key = region:name(), query = region}
            end
            local transferred = 0
            for _, item in ipairs(regions) do
                local ready, why = still_ready()
                if not ready then error('guard_lost_before_transfer:' .. tostring(why), 0) end
                local owner = item.query:owning_faction()
                if not valid(owner) or owner:name() ~= config.faction then
                    error('region_owner_changed:' .. tostring(item.key), 0)
                end
                local modify_region = env.cm:modify_model():get_modify_region(item.query)
                if not valid(modify_region) then error('modify_region_missing', 0) end
                invoke(modify_region, 'settlement_gifted_as_if_by_payload',
                    'settlement_gifted_as_if_by_payload:' .. tostring(item.key),
                    env.cm:modify_faction(recipient_key))
                local after = env.cm:query_model():world():region_manager():region_by_key(item.key)
                if not valid(after) or after:owning_faction():name() ~= recipient_key then
                    error('region_transfer_not_confirmed:' .. tostring(item.key), 0)
                end
                transferred = transferred + 1
            end
            local after_host = living(config.faction)
            if not after_host then error('host_eliminated_during_transfer', 0) end
            if after_host:region_list():num_items() ~= 0 then error('host_still_has_regions', 0) end
            local ready_after, why_after = still_ready()
            if not ready_after then error('guard_lost_after_transfer:' .. tostring(why_after), 0) end
            return transferred
        end)
        if not ok then return false, tostring(detail) end
        return true, 'regions_transferred:' .. tostring(detail)
    end

    -- Read-only patron evidence for the deferred mercenary stage: is the
    -- candidate alive and at peace, and would the engine accept a military
    -- access deal now? Nothing is offered or applied.
    function A.patron_probe(config, key)
        local candidate = living(key)
        if not candidate then return 'faction=' .. tostring(key) .. ' alive=false' end
        local host = living(config.faction)
        local access_deal = config.mvp.patron_probe.access_deal
        local precheck = 'unavailable'
        local can_apply = host and method(host, 'can_apply_automatic_diplomatic_deal') or nil
        if can_apply then
            local ok, value = pcall(can_apply, host, access_deal, candidate, 'faction_key:' .. key)
            precheck = ok and type(value) == 'boolean' and tostring(value) or 'err'
        end
        return 'faction=' .. tostring(key) .. ' alive=true'
            .. ' human=' .. probe_value(function() return candidate:is_human() end)
            .. ' at_war=' .. tostring(at_war(config.faction, key))
            .. ' vassal_master=' .. probe_value(function() return vassal_master(key) end)
            .. ' has_access=' .. probe_value(function()
                return host:has_specified_diplomatic_deal_with(
                    config.mvp.patron_probe.access_component, candidate) end)
            .. ' access_precheck=' .. precheck
    end

    -- Read-only state line; values are game identifiers and numbers only.
    function A.probe(config)
        local parts = {}
        local host = living(config.faction)
        if not host then return 'host=missing' end
        parts[#parts + 1] = 'treasury=' .. probe_value(function() return host:treasury() end)
        parts[#parts + 1] = 'regions=' .. probe_value(function() return host:region_list():num_items() end)
        parts[#parts + 1] = 'forces=' .. probe_value(function()
            return host:military_force_list():num_items() end)
        parts[#parts + 1] = 'vassal_master=' .. probe_value(function()
            return vassal_master(config.faction) end)
        parts[#parts + 1] = 'leader=' .. probe_value(function()
            local leader = host:faction_leader()
            if not valid(leader) then return 'none' end
            return leader:generation_template_key()
        end)
        for _, spec in ipairs(config.mvp.characters) do
            local character = query_character(spec.template)
            local prefix = tostring(spec.probe or spec.role)
            if not character then
                parts[#parts + 1] = prefix .. '=missing'
            else
                parts[#parts + 1] = prefix .. '_faction=' .. probe_value(function()
                    return character:faction():name() end)
                parts[#parts + 1] = prefix .. '_has_force=' .. probe_value(function()
                    return character:has_military_force() end)
                parts[#parts + 1] = prefix .. '_force_cqi=' .. probe_value(function()
                    return force_cqi_of(character) end)
                parts[#parts + 1] = prefix .. '_is_deployed='
                    .. tostring(optional_bool(character, 'is_deployed'))
            end
        end
        return table.concat(parts, ' ')
    end

    -- Read-only: which entry points exist? 'function' means callable; 'nil'
    -- explains an 'attempt to call' failure before it can happen.
    function A.capabilities(config)
        local host = living(config.faction)
        local function kind(fn)
            local ok, value = pcall(fn)
            if not ok then return 'err' end
            return type(value)
        end
        local function first_force()
            local forces = host:military_force_list()
            for i = 0, forces:num_items() - 1 do
                local force = forces:item_at(i)
                if valid(force) then return force end
            end
        end
        local function modify_force()
            return env.cm:modify_model():get_modify_military_force(first_force())
        end
        local function lu_bu_modify()
            return env.cm:modify_character(query_character(leader_template_of(config)):cqi())
        end
        return table.concat({
            'diplomacy_manager.apply_automatic_deal_between_factions=' .. kind(function()
                return env.diplomacy_manager.apply_automatic_deal_between_factions end),
            'diplomacy_manager.force_declare_war=' .. kind(function()
                return env.diplomacy_manager.force_declare_war end),
            'faction.can_apply_automatic_diplomatic_deal=' .. kind(function()
                return host.can_apply_automatic_diplomatic_deal end),
            'faction.is_vassal=' .. kind(function() return host.is_vassal end),
            'modify_model.get_modify_military_force=' .. kind(function()
                return env.cm:modify_model().get_modify_military_force end),
            'modify_military_force.add_existing_character_as_retinue=' .. kind(function()
                return modify_force().add_existing_character_as_retinue end),
            'force.military_force_retinues=' .. kind(function()
                return first_force().military_force_retinues end),
            'force.character_list=' .. kind(function() return first_force().character_list end),
            'force.has_general=' .. kind(function() return first_force().has_general end),
            'force.is_armed_citizenry=' .. kind(function()
                return first_force().is_armed_citizenry end),
            'modify_faction.increase_treasury=' .. kind(function()
                return env.cm:modify_faction(config.faction).increase_treasury end),
            -- Recorded for the deferred army-creation question only; never called.
            'modify_character.default_force_orientation_angle=' .. kind(function()
                return lu_bu_modify().default_force_orientation_angle end),
            'modify_faction.default_force_orientation_angle=' .. kind(function()
                return env.cm:modify_faction(config.faction).default_force_orientation_angle end),
            'global.spawn_character_create_army=' .. kind(function()
                return env.spawn_character_create_army end),
        }, ' ')
    end

    return A
end
