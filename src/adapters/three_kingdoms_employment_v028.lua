-- V0.2.8 engine boundary for employment, economy, events and Diaochan.
-- Ordering and state live in bootstrap_v028_turns.lua; rules in
-- systems/employment.lua and systems/story_beats.lua.
--
-- Evidence levels (references/VERIFIED_API.md):
--   runtime: query_faction treasury(); diplomacy_manager:is_at_war_with;
--     MODIFY_FACTION increase_treasury (V0.2.7 funds 3000 -> 8000, user report);
--     modify_character move_to_faction_and_make_recruited / set_is_deployable.
--   static: modify_faction apply_effect_bundle / remove_effect_bundle and
--     query_faction has_effect_bundle (190E regionless.lua);
--     create_character_from_template('general', subtype, template, bool) (MTU, 190E).
--   public 3K reference only (looked up before use; missing => reported, no call):
--     MODIFY_FACTION trigger_dilemma(keys_csv, fire_immediately) -> bool,
--     trigger_incident(keys_csv, fire_immediately) -> bool;
--     QUERY_FACTION projected_net_income(), losing_money(), character_posts();
--     QUERY_MILITARY_FORCE upkeep(); QUERY_CHARACTER is_deployed(), character_post();
--     QUERY_MODEL event_generator_interface():dilemma_choice_made(faction, key) -> string.
return function(env)
    local A = {}

    local function valid(value)
        if value == nil then return false end
        local ok, result = pcall(function() return value:is_null_interface() end)
        return ok and not result
    end

    local function method(object, name)
        if object == nil then return nil end
        local ok, fn = pcall(function() return object[name] end)
        if ok and type(fn) == 'function' then return fn end
        return nil
    end

    -- Optional read through a looked-up method: value, or 'unavailable' / 'err'.
    local function optional(object, name, ...)
        local fn = method(object, name)
        if fn == nil then return 'unavailable' end
        local args, count = {...}, select('#', ...)
        local ok, value = pcall(function() return fn(object, unpack(args, 1, count)) end)
        if not ok then return 'err' end
        return value
    end

    local function count_of(list)
        if list == nil then return nil end
        local ok, n = pcall(function() return list:num_items() end)
        if ok and type(n) == 'number' then return n end
        return nil
    end

    local function host_query(config)
        local ok, faction = pcall(function() return env.cm:query_faction(config.faction) end)
        if ok and valid(faction) and not faction:is_dead() then return faction end
        return nil
    end

    function A.capabilities(config)
        local parts = {}
        local ok_f, modify = pcall(function() return env.cm:modify_faction(config.faction) end)
        local host = host_query(config)
        local function kind(object, name) return type(object ~= nil and method(object, name) or nil) end
        parts[#parts + 1] = 'modify_faction.trigger_dilemma=' .. (ok_f and kind(modify, 'trigger_dilemma') or 'err')
        parts[#parts + 1] = 'modify_faction.trigger_incident=' .. (ok_f and kind(modify, 'trigger_incident') or 'err')
        parts[#parts + 1] = 'modify_faction.increase_treasury=' .. (ok_f and kind(modify, 'increase_treasury') or 'err')
        parts[#parts + 1] = 'modify_faction.apply_effect_bundle=' .. (ok_f and kind(modify, 'apply_effect_bundle') or 'err')
        parts[#parts + 1] = 'modify_faction.create_character_from_template='
            .. (ok_f and kind(modify, 'create_character_from_template') or 'err')
        parts[#parts + 1] = 'faction.projected_net_income=' .. kind(host, 'projected_net_income')
        parts[#parts + 1] = 'faction.has_effect_bundle=' .. kind(host, 'has_effect_bundle')
        local ok_m, model = pcall(function() return env.cm:query_model() end)
        parts[#parts + 1] = 'model.event_generator_interface=' .. (ok_m and kind(model, 'event_generator_interface') or 'err')
        return table.concat(parts, ' ')
    end

    -- facts[key] = {valid, alive, human, at_war, error}
    function A.employer_facts(config, employers)
        local facts = {}
        for _, spec in ipairs(employers) do
            local key = spec.key
            local ok, fact = pcall(function()
                local faction = env.cm:query_faction(key)
                if not valid(faction) then return {valid = false} end
                local alive = not faction:is_dead()
                local at_war = env.diplomacy_manager:is_at_war_with(config.faction, key)
                return {valid = true, alive = alive, human = faction:is_human() and true or false,
                        at_war = at_war == true}
            end)
            facts[key] = ok and fact or {error = tostring(fact)}
        end
        return facts
    end

    function A.treasury(config)
        local host = host_query(config)
        if not host then return nil end
        local ok, value = pcall(function() return host:treasury() end)
        if ok and type(value) == 'number' then return value end
        return nil
    end

    -- Pay the host; returns ok, detail with before/after treasury readback.
    function A.pay(config, amount)
        if type(amount) ~= 'number' or amount <= 0 or amount ~= math.floor(amount) then
            return false, 'invalid_amount'
        end
        local before = A.treasury(config)
        local ok, err = pcall(function()
            local modify = env.cm:modify_faction(config.faction)
            if not valid(modify) then error('modify_faction_missing', 0) end
            local fn = method(modify, 'increase_treasury')
            if fn == nil then error('method_missing:modify_faction.increase_treasury', 0) end
            fn(modify, amount)
        end)
        local after = A.treasury(config)
        local values = 'before=' .. tostring(before) .. ';after=' .. tostring(after)
        if not ok then return false, tostring(err) .. ';' .. values end
        if type(before) == 'number' and type(after) == 'number' and after - before ~= amount then
            return true, 'paid_unconfirmed_delta:' .. values
        end
        return true, 'paid:' .. values
    end

    local function trigger(config, name, key)
        local ok, result = pcall(function()
            local modify = env.cm:modify_faction(config.faction)
            if not valid(modify) then error('modify_faction_missing', 0) end
            local fn = method(modify, name)
            if fn == nil then error('method_missing:modify_faction.' .. name, 0) end
            return fn(modify, key, true)
        end)
        if not ok then return false, tostring(result) end
        if result ~= true then return false, 'not_launched:' .. tostring(result) end
        return true, 'launched'
    end

    function A.trigger_dilemma(config, key) return trigger(config, 'trigger_dilemma', key) end
    function A.trigger_incident(config, key) return trigger(config, 'trigger_incident', key) end

    -- Read-only cross-check of a dilemma answer; 'unavailable' when not exposed.
    function A.choice_crosscheck(config, faction, key)
        local ok, value = pcall(function()
            local model = env.cm:query_model()
            local generator = optional(model, 'event_generator_interface')
            if generator == 'unavailable' or generator == 'err' or generator == nil then return generator or 'nil' end
            return optional(generator, 'dilemma_choice_made', faction, key)
        end)
        if not ok then return 'err' end
        return value
    end

    -- Keep exactly one of our status bundles on the host. Removes only our own keys.
    function A.sync_status(config, desired, own_keys)
        local changes = {}
        local ok, err = pcall(function()
            local host = host_query(config)
            if not host then error('host_missing', 0) end
            if method(host, 'has_effect_bundle') == nil then error('method_missing:faction.has_effect_bundle', 0) end
            local modify = env.cm:modify_faction(config.faction)
            if not valid(modify) then error('modify_faction_missing', 0) end
            for _, key in ipairs(own_keys) do
                if key ~= desired and host:has_effect_bundle(key) then
                    modify:remove_effect_bundle(key)
                    changes[#changes + 1] = '-' .. key
                end
            end
            if desired and not host:has_effect_bundle(desired) then
                modify:apply_effect_bundle(desired, -1)
                changes[#changes + 1] = '+' .. desired
            end
        end)
        if not ok then return false, tostring(err) end
        return true, #changes > 0 and table.concat(changes, ',') or 'unchanged'
    end

    -- Read-only economy facts. Unknown parts are reported, never guessed.
    function A.economy(config)
        local e = {}
        local host = host_query(config)
        if not host then return {error = 'host_missing'} end
        e.treasury = optional(host, 'treasury')
        e.projected_net_income = optional(host, 'projected_net_income')
        e.losing_money = optional(host, 'losing_money')
        e.regions = count_of(optional(host, 'region_list'))
        local forces = optional(host, 'military_force_list')
        e.forces = count_of(forces)
        local upkeep, upkeep_state = 0, 'ok'
        for i = 0, (e.forces or 0) - 1 do
            local ok_f, force = pcall(function() return forces:item_at(i) end)
            if ok_f and valid(force) then
                local value = optional(force, 'upkeep')
                if type(value) == 'number' then upkeep = upkeep + value
                else upkeep_state = tostring(value) end
            end
        end
        e.force_upkeep = upkeep_state == 'ok' and upkeep or upkeep_state
        local characters = optional(host, 'character_list')
        e.characters = count_of(characters)
        local deployed, undeployed = 0, 0
        for i = 0, (e.characters or 0) - 1 do
            local ok_c, character = pcall(function() return characters:item_at(i) end)
            if ok_c and valid(character) and not character:is_dead() then
                local has_force = optional(character, 'has_military_force') == true
                local embedded = optional(character, 'is_embedded_in_military_force') == true
                local is_deployed = optional(character, 'is_deployed') == true
                if has_force or embedded or is_deployed then deployed = deployed + 1 else undeployed = undeployed + 1 end
            end
        end
        e.deployed, e.undeployed = deployed, undeployed
        return e
    end

    -- One line per host character for the court inventory (read-only).
    function A.court_lines(config, protected, max_lines)
        local lines = {}
        local host = host_query(config)
        if not host then return {'error=host_missing'} end
        local characters = optional(host, 'character_list')
        local n = count_of(characters) or 0
        for i = 0, n - 1 do
            if #lines >= max_lines then
                lines[#lines + 1] = 'truncated total=' .. tostring(n)
                break
            end
            local ok_c, character = pcall(function() return characters:item_at(i) end)
            if ok_c and valid(character) and not character:is_dead() then
                local template = optional(character, 'generation_template_key')
                local force_cqi = 'nil'
                local force = optional(character, 'military_force')
                if force ~= 'unavailable' and force ~= 'err' and valid(force) then
                    force_cqi = tostring(optional(force, 'command_queue_index'))
                end
                local post = optional(character, 'character_post')
                local post_text = 'nil'
                if post == 'unavailable' or post == 'err' then post_text = post
                elseif valid(post) then post_text = 'yes' end
                lines[#lines + 1] = 'cqi=' .. tostring(optional(character, 'cqi'))
                    .. ' template=' .. tostring(template)
                    .. ' leader=' .. tostring(optional(character, 'is_faction_leader'))
                    .. ' force=' .. force_cqi
                    .. ' embedded=' .. tostring(optional(character, 'is_embedded_in_military_force'))
                    .. ' deployed=' .. tostring(optional(character, 'is_deployed'))
                    .. ' post=' .. post_text
                    .. ' protected=' .. tostring(protected[template] == true)
            end
        end
        return lines
    end

    return A
end
