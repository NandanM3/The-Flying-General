-- Pure patron-territory eligibility rules. No diplomacy or region API calls.
local M = {}

local function valid_key(value)
    return type(value) == 'string' and value ~= ''
end

function M.evaluate(spec, snapshot)
    local result = {eligible = false, regions = {}, blockers = {}}
    local function block(reason)
        result.blockers[#result.blockers + 1] = reason
    end
    if type(spec) ~= 'table' or not valid_key(spec.patron) then
        block('patron_key_missing')
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    if type(snapshot.patron_alive) ~= 'boolean' then
        block('patron_liveness_unknown')
    elseif not snapshot.patron_alive then
        block('patron_dead')
    end
    if type(snapshot.at_war) ~= 'boolean' then
        block('diplomacy_unknown')
    elseif snapshot.at_war then
        block('at_war_with_patron')
    end
    if type(snapshot.region_owners) ~= 'table' then
        block('region_ownership_unknown')
        return result
    end
    if type(spec) ~= 'table' or type(spec.region_keys) ~= 'table' then
        block('eligible_regions_missing')
        return result
    end
    if #result.blockers > 0 then return result end

    local seen = {}
    for _, key in ipairs(spec.region_keys) do
        if not valid_key(key) then
            block('region_key_invalid')
        elseif seen[key] then
            block('region_key_duplicate:' .. key)
        else
            seen[key] = true
            local owner = snapshot.region_owners[key]
            if owner == spec.patron then result.regions[#result.regions + 1] = key end
        end
    end
    if #result.blockers == 0 and #result.regions > 0 then
        result.eligible = true
        result.reason = 'patron_owns_configured_region'
    elseif #result.blockers == 0 then
        result.reason = 'no_configured_patron_region_owned'
    end
    return result
end

return M
