-- Pure recruitment eligibility/planning. A game adapter must implement supported access.
local M = {}

local function valid_number(value)
    return type(value) == 'number' and value >= 0
end

function M.plan(spec, eligibility, request, context)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    if type(spec) ~= 'table' or type(spec.roster) ~= 'table' then
        result.blockers[#result.blockers + 1] = 'recruitment_roster_missing'
    end
    if type(eligibility) ~= 'table' or type(eligibility.eligible) ~= 'boolean' then
        result.blockers[#result.blockers + 1] = 'territory_eligibility_invalid'
    elseif not eligibility.eligible then
        result.blockers[#result.blockers + 1] = 'territory_not_eligible'
    end
    if type(request) ~= 'table' or type(request.unit) ~= 'string' or request.unit == '' then
        result.blockers[#result.blockers + 1] = 'unit_request_invalid'
    end
    if type(context) ~= 'table' or not valid_number(context.treasury) then
        result.blockers[#result.blockers + 1] = 'treasury_invalid'
    end
    if #result.blockers > 0 then return result end

    local entry
    for _, candidate in ipairs(spec.roster) do
        if type(candidate) == 'table' and candidate.key == request.unit then
            entry = candidate
            break
        end
    end
    if not entry then
        result.blockers[#result.blockers + 1] = 'unit_not_in_configured_roster'
        return result
    end
    if type(entry.cost) ~= 'number' or entry.cost < 0 then
        result.blockers[#result.blockers + 1] = 'configured_unit_cost_invalid'
        return result
    end
    if context.treasury < entry.cost then
        result.blockers[#result.blockers + 1] = 'unit_unaffordable'
        return result
    end
    if entry.requires_capability and (type(context.capabilities) ~= 'table'
        or context.capabilities[entry.requires_capability] ~= true) then
        result.blockers[#result.blockers + 1] = 'recruitment_capability_unavailable:' .. entry.requires_capability
        return result
    end
    result.ready = true
    result.action = 'recruit'
    result.unit = entry.key
    result.intents[1] = {kind = 'recruit_unit', unit = entry.key, cost = entry.cost}
    return result
end

return M
