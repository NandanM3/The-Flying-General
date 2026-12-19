-- Pure single-patron lifecycle. Contract objectives/payments belong to mercenary_contracts.
local M = {}

local function valid_turn(value)
    return type(value) == 'number' and value >= 0 and value == math.floor(value)
end

function M.plan_accept(spec, state, snapshot, turn)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    if type(spec) ~= 'table' or type(spec.patron) ~= 'string' or spec.patron == '' then
        result.blockers[#result.blockers + 1] = 'patron_key_missing'
    end
    if type(state) ~= 'table' then result.blockers[#result.blockers + 1] = 'patronage_state_invalid' end
    if type(snapshot) ~= 'table' or snapshot.error then
        result.blockers[#result.blockers + 1] = 'snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil')
    end
    if not valid_turn(turn) then result.blockers[#result.blockers + 1] = 'current_turn_invalid' end
    if #result.blockers > 0 then return result end
    if state.active ~= nil then
        result.blockers[#result.blockers + 1] = 'patronage_already_active'
        return result
    end
    if snapshot.patron_alive ~= true then
        result.blockers[#result.blockers + 1] = 'patron_not_living'
    end
    if snapshot.at_war ~= false then
        result.blockers[#result.blockers + 1] = 'patron_relationship_not_peaceful'
    end
    if #result.blockers > 0 then return result end
    local duration = spec.duration
    if duration ~= nil and (not valid_turn(duration) or duration < 1) then
        result.blockers[#result.blockers + 1] = 'duration_invalid'
        return result
    end
    local active = {patron = spec.patron, accepted_turn = turn, status = 'active'}
    if duration then active.expires_turn = turn + duration end
    result.ready = true
    result.action = 'accept'
    result.state = {active = active}
    result.intents[1] = {kind = 'patronage_started', patron = spec.patron}
    return result
end

-- End a patron relationship on death, war, or expiry. Region eligibility is
-- evaluated separately so losing one eligible region only removes benefits.
function M.plan_reconcile(state, snapshot, turn)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    if type(state) ~= 'table' then result.blockers[#result.blockers + 1] = 'patronage_state_invalid' end
    if type(snapshot) ~= 'table' or snapshot.error then
        result.blockers[#result.blockers + 1] = 'snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil')
    end
    if not valid_turn(turn) then result.blockers[#result.blockers + 1] = 'current_turn_invalid' end
    if #result.blockers > 0 then return result end
    if state.active == nil then
        result.ready = true
        result.action = 'none'
        result.state = state
        return result
    end
    local active = state.active
    if type(active) ~= 'table' or type(active.patron) ~= 'string' or active.patron == '' then
        result.blockers[#result.blockers + 1] = 'active_patron_state_corrupt'
        return result
    end
    if type(snapshot.patron_alive) ~= 'boolean' or type(snapshot.at_war) ~= 'boolean' then
        result.blockers[#result.blockers + 1] = 'patron_relationship_unknown'
        return result
    end
    local reason
    if snapshot.patron_alive ~= true then
        reason = 'patron_dead'
    elseif snapshot.at_war == true then
        reason = 'war_with_patron'
    elseif active.expires_turn ~= nil and turn > active.expires_turn then
        reason = 'patronage_expired'
    end
    result.ready = true
    if reason then
        result.action = 'end'
        result.state = {active = nil, last_ended = {patron = active.patron, turn = turn, reason = reason}}
        result.intents[1] = {kind = 'patronage_ended', patron = active.patron, reason = reason}
    else
        result.action = 'retain'
        result.state = state
    end
    return result
end

return M
