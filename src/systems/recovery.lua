-- Pure replenishment/supplies benefit reconciliation. Effects are configured and owned.
-- This module emits intents only; it does not guess engine or effect-bundle APIs.
local M = {}

local function valid_key(value)
    return type(value) == 'string' and value ~= ''
end

function M.plan(spec, eligibility, current)
    local result = {ready = false, action = 'block', blockers = {}, apply = {}, remove = {}}
    if type(spec) ~= 'table' or type(spec.benefits) ~= 'table' then
        result.blockers[#result.blockers + 1] = 'recovery_benefits_missing'
    end
    if type(eligibility) ~= 'table' or type(eligibility.eligible) ~= 'boolean' then
        result.blockers[#result.blockers + 1] = 'territory_eligibility_invalid'
    end
    if type(current) ~= 'table' or type(current.owned_effects) ~= 'table' then
        result.blockers[#result.blockers + 1] = 'owned_effect_state_unknown'
    end
    if #result.blockers > 0 then return result end

    local desired = {}
    for _, benefit in ipairs(spec.benefits) do
        if type(benefit) ~= 'table' or not valid_key(benefit.key) then
            result.blockers[#result.blockers + 1] = 'benefit_key_invalid'
        elseif desired[benefit.key] then
            result.blockers[#result.blockers + 1] = 'benefit_key_duplicate:' .. benefit.key
        else
            desired[benefit.key] = true
        end
    end
    if #result.blockers > 0 then return result end

    if eligibility.eligible then
        for key in pairs(desired) do
            if current.owned_effects[key] ~= true then result.apply[#result.apply + 1] = key end
        end
    else
        for key in pairs(desired) do
            if current.owned_effects[key] == true then result.remove[#result.remove + 1] = key end
        end
    end
    table.sort(result.apply)
    table.sort(result.remove)
    result.ready = true
    if #result.apply > 0 or #result.remove > 0 then result.action = 'reconcile' else result.action = 'none' end
    result.intents = {}
    for _, key in ipairs(result.apply) do result.intents[#result.intents + 1] = {kind = 'apply_owned_effect', key = key} end
    for _, key in ipairs(result.remove) do result.intents[#result.intents + 1] = {kind = 'remove_owned_effect', key = key} end
    return result
end

return M
