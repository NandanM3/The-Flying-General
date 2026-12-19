-- Engine boundary for the layered V0.1 add-on. Every call below appears in
-- base scripts or installed 190 Expanded scripts (see references/VERIFIED_API.md).
-- No UI, custom assets, IO or global state is touched here.
return function(env)
    local A = {}

    local function valid(object)
        if object == nil then return false end
        local ok, is_null = pcall(function() return object:is_null_interface() end)
        return ok and not is_null
    end

    local function describe_faction(key, bundle)
        local faction = env.cm:query_faction(key)
        if not valid(faction) then return {exists = false} end
        local leader = faction:faction_leader()
        local leader_template = nil
        if valid(leader) then
            local ok_lt, value = pcall(function() return leader:generation_template_key() end)
            if ok_lt and type(value) == 'string' then leader_template = value end
        end
        local force_commander_template = nil
        if valid(leader) then
            local ok_fc, has_force = pcall(function() return leader:has_military_force() end)
            if ok_fc and has_force == true then force_commander_template = leader_template end
        end
        local treasury = nil
        local ok_t, value = pcall(function() return faction:treasury() end)
        if ok_t and type(value) == 'number' then treasury = value end
        return {
            faction = key,
            exists = true,
            dead = faction:is_dead() and true or false,
            is_human = faction:is_human() and true or false,
            regions = faction:region_list():num_items(),
            forces = faction:military_force_list():num_items(),
            leader = valid(leader) and leader:cqi() or nil,
            leader_template = leader_template,
            force_commander_template = force_commander_template,
            treasury = treasury,
            regionless_bundle = (bundle ~= nil and bundle ~= '')
                and faction:has_effect_bundle(bundle) and true or false,
        }
    end

    local function vassal_master(key)
        local master = env.diplomacy_manager:get_vassal_master(key)
        if master == nil or not valid(master) then return nil end
        local name = master:name()
        if type(name) ~= 'string' or name == '' then return nil end
        return name
    end

    function A.session(config)
        local model = env.cm:query_model()
        return {
            campaign = model:campaign_name(),
            turn = env.cm:turn_number(),
            multiplayer = env.cm:is_multiplayer() and true or false,
            local_faction = env.cm:get_local_faction(true),
        }
    end

    -- Read-only world snapshot. All queries run inside pcall; a failure returns
    -- snapshot.error and callers must not mutate.
    function A.snapshot(config)
        local result = {characters = {}}
        local ok, err = pcall(function()
            local model = env.cm:query_model()
            local survival = config.mvp and config.mvp.survival
            local bundle = survival and survival.regionless_bundle or nil
            result.target = describe_faction(config.faction, bundle)
            result.enemy = describe_faction(config.enemy, nil)
            result.diplomacy = {
                vassal_master = vassal_master(config.faction),
                at_war = env.diplomacy_manager:is_at_war_with(config.faction, config.enemy) and true or false,
            }
            local host_transition = config.mvp and config.mvp.host_transition
            if host_transition and host_transition.recipient then
                result.recipient = describe_faction(host_transition.recipient, nil)
                local ok_r, at_war = pcall(function()
                    return env.diplomacy_manager:is_at_war_with(
                        config.faction, host_transition.recipient)
                end)
                result.recipient.at_war = ok_r and at_war == true or false
            end
            local wanted = {}
            for _, spec in ipairs(config.mvp.characters) do
                wanted[spec.template] = true
                result.characters[spec.template] = {living = {}}
            end
            local factions = model:world():faction_list()
            local seen = {}
            for i = 0, factions:num_items() - 1 do
                local faction = factions:item_at(i)
                if valid(faction) then
                    local characters = faction:character_list()
                    for j = 0, characters:num_items() - 1 do
                        local character = characters:item_at(j)
                        if valid(character) and not character:is_dead() then
                            local template = character:generation_template_key()
                            if wanted[template] then
                                local cqi = character:cqi()
                                local owner = character:faction():name()
                                if owner ~= faction:name() then
                                    error('character_ownership_mismatch:' .. tostring(cqi))
                                end
                                local previous = seen[cqi]
                                if previous and (previous.faction ~= owner
                                    or previous.template ~= template) then
                                    error('character_identity_conflict:' .. tostring(cqi))
                                end
                                if not seen[cqi] then
                                    seen[cqi] = {faction = owner, template = template}
                                    local force_cqi = nil
                                    local ok_f, force = pcall(function()
                                        return character:military_force()
                                    end)
                                    if ok_f and valid(force) then
                                        local ok_c, cqi = pcall(function()
                                            return force:command_queue_index()
                                        end)
                                        if ok_c and type(cqi) == 'number' then force_cqi = cqi end
                                    end
                                    if force_cqi == nil then
                                        local ok_e, embedded = pcall(function()
                                            return character:is_embedded_in_military_force()
                                        end)
                                        if ok_e and embedded == true then force_cqi = 'embedded' end
                                    end
                                    local entry = result.characters[template]
                                    entry.living[#entry.living + 1] = {
                                        cqi = cqi,
                                        faction = owner,
                                        force = force_cqi,
                                        is_leader = character:is_faction_leader() and true or false,
                                    }
                                end
                            end
                        end
                    end
                end
            end
            for template, entry in pairs(result.characters) do
                local query = model:character_for_template(template)
                if valid(query) then
                    entry.template_exists = true
                    entry.template_dead = query:is_dead() and true or false
                    entry.template_cqi = query:cqi()
                else
                    entry.template_exists = false
                    entry.template_dead = false
                end
            end
        end)
        if not ok then result.error = tostring(err) end
        return result
    end

    function A.diplomacy(config)
        local ok, result = pcall(function()
            local enemy = describe_faction(config.enemy)
            return {
                enemy = enemy,
                vassal_master = vassal_master(config.faction),
                at_war = env.diplomacy_manager:is_at_war_with(config.faction, config.enemy) and true or false,
            }
        end)
        if not ok then return {error = tostring(result)} end
        return result
    end

    -- Confirmed call shape in 190E horde_mechanic.lua and ironic_bq_mute.lua:
    -- (key, group) for exists/get and (key, value, group) for set.
    function A.load_state(config)
        local key = config.mvp.state.key
        local group = config.mvp.state.group
        local ok, result = pcall(function()
            if not env.cm:saved_value_exists(key, group) then return {exists = false} end
            local value = env.cm:get_saved_value(key, group)
            if type(value) ~= 'string' then return {exists = true, invalid = type(value)} end
            return {exists = true, raw = value}
        end)
        if not ok then return {error = tostring(result)} end
        return result
    end

    function A.save_state(config, raw)
        env.cm:set_saved_value(config.mvp.state.key, raw, config.mvp.state.group)
        return true
    end

    function A.move_character(config, template)
        local ok, err = pcall(function()
            local query = env.cm:query_model():character_for_template(template)
            if not valid(query) then error('character_missing') end
            local modify = env.cm:modify_character(query)
            if not valid(modify) then error('modify_character_missing') end
            modify:set_is_deployable(true)
            modify:move_to_faction_and_make_recruited(config.faction)
        end)
        if not ok then return false, tostring(err) end
        return true, 'moved'
    end

    function A.create_character(config, spec)
        local ok, err = pcall(function()
            local faction = env.cm:modify_faction(config.faction)
            if not valid(faction) then error('modify_faction_missing') end
            faction:create_character_from_template('general', spec.subtype, spec.template, true)
        end)
        if not ok then return false, tostring(err) end
        return true, 'created'
    end

    function A.apply_effect_bundle(config, spec)
        local ok, err = pcall(function()
            local faction = env.cm:modify_faction(config.faction)
            if not valid(faction) then error('modify_faction_missing') end
            faction:apply_effect_bundle(spec.bundle, spec.duration or -1)
        end)
        if not ok then return false, tostring(err) end
        return true, 'applied'
    end

    function A.break_vassalage(config, spec)
        local ok, result = pcall(function()
            return env.diplomacy_manager:apply_automatic_deal_between_factions(
                spec.primary, spec.target, spec.deal, true)
        end)
        if not ok then return false, tostring(result) end
        if result ~= true then return false, 'deal_not_applied' end
        return true, 'deal_applied'
    end

    function A.declare_war(config, spec)
        local ok, result = pcall(function()
            return env.diplomacy_manager:force_declare_war(spec.primary, spec.target, true)
        end)
        if not ok then return false, tostring(result) end
        if result ~= true then return false, 'war_deal_not_applied' end
        return true, 'war_declared'
    end

    function A.callback(fn, delay)
        env.cm:callback(fn, delay or 0)
    end

    return A
end
