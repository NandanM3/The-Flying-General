-- Pure settlement-free survival plan. Reuses the regionless/free-force effect
-- owned by 190 Expanded's regionless.lua; never replaces its global listener.
-- All bundle keys arrive through spec so the rule stays reusable.
local M = {}

function M.plan(spec, snapshot)
    local result = {ready = false, action = 'block', blockers = {}}
    local function block(reason)
        result.blockers[#result.blockers + 1] = reason
    end
    if type(spec) ~= 'table' or type(spec.bundle) ~= 'string' or spec.bundle == '' then
        block('survival_bundle_missing')
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target = snapshot.target or {}
    if not target.exists then block('target_missing'); return result end
    if target.dead then block('target_dead'); return result end
    if type(target.regions) ~= 'number' then block('regions_unknown'); return result end
    if target.regions ~= 0 then block('target_has_settlements'); return result end
    if type(target.regionless_bundle) ~= 'boolean' then
        block('regionless_bundle_state_unknown')
        return result
    end
    if #result.blockers > 0 then return result end

    if target.regionless_bundle == true then
        result.ready = true
        result.action = 'none'
        result.reason = 'bundle_present'
        return result
    end
    if spec.apply_if_missing == true then
        result.ready = true
        result.action = 'apply'
        result.reason = 'bundle_missing'
        result.bundle = spec.bundle
        result.duration = spec.duration or -1
        return result
    end
    block('regionless_bundle_missing')
    return result
end

-- Read-only check used for opening evaluation and diagnostics.
function M.evaluate(spec, snapshot)
    local result = {ready = true, blockers = {}}
    local function block(reason)
        result.ready = false
        result.blockers[#result.blockers + 1] = reason
    end
    if type(spec) ~= 'table' or type(spec.bundle) ~= 'string' or spec.bundle == '' then
        block('survival_bundle_missing')
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target = snapshot.target or {}
    if not target.exists then block('target_missing'); return result end
    if target.dead then block('target_dead'); return result end
    if target.regions ~= 0 then block('target_has_settlements') end
    if target.regionless_bundle ~= true then block('regionless_bundle_missing') end
    return result
end

return M
