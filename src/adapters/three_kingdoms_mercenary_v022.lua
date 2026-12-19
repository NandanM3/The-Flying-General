-- V0.2.2 mercenary/patronage adapter using statically observed 190E diplomacy APIs.
-- It does not invent UI/DB records or claim recruitment/replenishment benefits.
return function(env)
    local A = {}

    local function valid(value)
        if value == nil then return false end
        local ok, is_null = pcall(function() return value:is_null_interface() end)
        return ok and not is_null
    end

    function A.enable_native_contract_diplomacy(config)
        local ok, err = pcall(function()
            local components = config.mvp.mercenary.treaty_components
            env.cm:modify_model():enable_diplomacy(
                'faction:' .. config.faction, 'all', components, 'hidden')
            env.cm:modify_model():enable_diplomacy(
                'all', 'faction:' .. config.faction, components, 'hidden')
        end)
        if not ok then return false, tostring(err) end
        return true, 'native_contract_components_enabled'
    end

    function A.query_employer(config, employer)
        local ok, result = pcall(function()
            local faction = env.cm:query_faction(employer)
            if not valid(faction) or faction:is_dead() then return {alive=false} end
            return {
                alive = true,
                human = faction:is_human() and true or false,
                at_war = env.diplomacy_manager:is_at_war_with(config.faction, employer) and true or false,
                military_access = env.diplomacy_manager:has_specified_diplomatic_deal(
                    config.faction, employer, 'treaty_components_military_access') and true or false,
            }
        end)
        if not ok then return {error=tostring(result)} end
        return result
    end

    function A.apply_military_access(config, employer)
        local ok, err = pcall(function()
            if env.diplomacy_manager:is_at_war_with(config.faction, employer) then
                error('employer_at_war')
            end
            if env.diplomacy_manager:has_specified_diplomatic_deal(
                config.faction, employer, 'treaty_components_military_access') then
                return
            end
            local applied = env.diplomacy_manager:apply_automatic_deal_between_factions(
                config.faction, employer, 'data_defined_situation_military_access', true)
            if applied ~= true then error('military_access_deal_not_applied') end
        end)
        if not ok then return false, tostring(err) end
        return true, 'military_access_granted_or_existing'
    end

    function A.pay_contract(config, amount, id)
        if type(amount) ~= 'number' or amount < 0 or type(id) ~= 'string' or id == '' then
            return false, 'invalid_payment'
        end
        local f = env.cm:query_faction(config.faction)
        if not valid(f) then return false, 'host_missing' end
        local ok, err = pcall(function()
            env.cm:modify_faction(config.faction):increase_treasury(amount)
        end)
        if not ok then return false, tostring(err) end
        env.cm:set_saved_value('paid_' .. id, 'paid', config.mvp.mercenary.state_group)
        return true, 'paid:' .. tostring(amount)
    end

    function A.terminate_contract(config, employer)
        local ok, result = pcall(function()
            return env.diplomacy_manager:apply_automatic_deal_between_factions(
                config.faction, employer, 'data_defined_situation_peace', true)
        end)
        if not ok then return false, tostring(result) end
        return result == true, 'termination_processed'
    end

    return A
end
