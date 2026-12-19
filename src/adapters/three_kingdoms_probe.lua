-- Query-only adapter. APIs referenced in the installed mod; runtime still unverified.
return function(env)
    local A = {}
    local function valid(object)
        return object and not object:is_null_interface()
    end
    local function describe_faction(key, bundle)
        local faction = env.cm:query_faction(key)
        if not valid(faction) then return {exists = false} end
        local leader = faction:faction_leader()
        return {
            exists = true, dead = faction:is_dead(),
            regions = faction:region_list():num_items(),
            forces = faction:military_force_list():num_items(),
            leader = valid(leader) and leader:cqi() or nil,
            regionless_bundle = bundle and faction:has_effect_bundle(bundle) or false,
        }
    end
    function A.capture(config)
        local result = {characters = {}}
        local ok, err = pcall(function()
            result.campaign = env.cm:query_model():campaign_name()
            result.turn = env.cm:turn_number()
            result.multiplayer = env.cm:is_multiplayer()
            result.local_faction = env.cm:get_local_faction(true)
            result.target = describe_faction(config.faction, config.observed_regionless_bundle)
            result.enemy = describe_faction(config.enemy)
            local wanted = {}
            for _, spec in ipairs(config.characters) do
                wanted[spec.template] = true
                result.characters[spec.template] = {}
            end
            -- Scan all courts rather than accepting the first template lookup:
            -- duplicate characters are a critical compatibility failure.
            local factions = env.cm:query_model():world():faction_list()
            local seen = {}
            for i = 0, factions:num_items() - 1 do
                local faction = factions:item_at(i)
                if valid(faction) then
                    local characters = faction:character_list()
                    for j = 0, characters:num_items() - 1 do
                        local ch = characters:item_at(j)
                        if valid(ch) and not ch:is_dead() then
                            local template = ch:generation_template_key()
                            if wanted[template] and not seen[ch:cqi()] then
                                seen[ch:cqi()] = true
                                local force = ch:has_military_force() and ch:military_force() or nil
                                local matches = result.characters[template]
                                matches[#matches + 1] = {
                                    cqi = ch:cqi(), faction = ch:faction():name(),
                                    force = valid(force) and force:command_queue_index() or nil,
                                }
                            end
                        end
                    end
                end
            end
            if env.diplomacy_manager and result.target.exists and result.enemy.exists then
                result.at_war = env.diplomacy_manager:is_at_war_with(config.faction, config.enemy)
            end
        end)
        if not ok then result.error = tostring(err) end
        return result
    end
    return A
end
