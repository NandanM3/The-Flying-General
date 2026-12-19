-- Pure bounded Momentum resource with event deduplication and one active band.
local M = {}

local function valid_integer(value, minimum)
    return type(value) == 'number' and value >= minimum and value == math.floor(value)
end

local function validate(spec, state)
    if type(spec) ~= 'table' then return false, 'momentum_spec_missing' end
    if not valid_integer(spec.minimum, 0) or not valid_integer(spec.maximum, spec.minimum or 0)
        or spec.maximum < spec.minimum then return false, 'momentum_bounds_invalid' end
    if type(spec.thresholds) ~= 'table' then return false, 'momentum_thresholds_missing' end
    if type(state) ~= 'table' or not valid_integer(state.value, spec.minimum)
        or state.value > spec.maximum then return false, 'momentum_state_invalid' end
    local previous = spec.minimum - 1
    for _, threshold in ipairs(spec.thresholds) do
        if type(threshold) ~= 'table' or type(threshold.key) ~= 'string' or threshold.key == ''
            or not valid_integer(threshold.at, spec.minimum)
            or threshold.at > spec.maximum or threshold.at <= previous then
            return false, 'momentum_thresholds_invalid'
        end
        previous = threshold.at
    end
    if type(state.applied_events) ~= 'table' then return false, 'momentum_event_ledger_invalid' end
    local seen = {}
    for _, event_id in ipairs(state.applied_events) do
        if type(event_id) ~= 'string' or event_id == '' or seen[event_id] then
            return false, 'momentum_event_ledger_invalid'
        end
        seen[event_id] = true
    end
    return true
end

local function active_band(spec, value)
    local active
    for _, threshold in ipairs(spec.thresholds) do
        if value >= threshold.at then active = threshold.key end
    end
    return active
end

local function contains(list, item)
    for _, value in ipairs(list) do if value == item then return true end end
    return false
end

local function copy_state(state)
    local events = {}
    for i, id in ipairs(state.applied_events) do events[i] = id end
    return {value = state.value, applied_events = events, last_change_turn = state.last_change_turn}
end

function M.plan_change(spec, state, delta, event_id, turn)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    local ok, reason = validate(spec, state)
    if not ok then result.blockers[#result.blockers + 1] = reason end
    if type(delta) ~= 'number' or delta ~= math.floor(delta) then result.blockers[#result.blockers + 1] = 'momentum_delta_invalid' end
    if type(event_id) ~= 'string' or event_id == '' then result.blockers[#result.blockers + 1] = 'momentum_event_id_missing' end
    if turn ~= nil and not valid_integer(turn, 0) then result.blockers[#result.blockers + 1] = 'momentum_turn_invalid' end
    if #result.blockers > 0 then return result end
    if contains(state.applied_events, event_id) then
        result.ready = true
        result.action = 'duplicate_noop'
        result.state = state
        return result
    end
    local next_state = copy_state(state)
    next_state.value = math.max(spec.minimum, math.min(spec.maximum, state.value + delta))
    next_state.applied_events[#next_state.applied_events + 1] = event_id
    if turn ~= nil then next_state.last_change_turn = turn end
    local old_band, new_band = active_band(spec, state.value), active_band(spec, next_state.value)
    result.ready = true
    result.action = next_state.value == state.value and 'bounded_noop' or 'change'
    result.state = next_state
    result.old_band = old_band
    result.new_band = new_band
    if old_band ~= new_band then
        result.intents[1] = {kind = 'change_momentum_band', from = old_band, to = new_band}
    end
    return result
end

function M.plan_inactivity(spec, state, current_turn)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    local ok, reason = validate(spec, state)
    if not ok then result.blockers[#result.blockers + 1] = reason end
    if not valid_integer(current_turn, 0) then result.blockers[#result.blockers + 1] = 'momentum_turn_invalid' end
    if type(spec) == 'table' and (not valid_integer(spec.inactivity_after, 1)
        or not valid_integer(spec.inactivity_loss, 1)) then
        result.blockers[#result.blockers + 1] = 'inactivity_policy_invalid'
    end
    if #result.blockers > 0 then return result end
    local last = state.last_change_turn
    if not valid_integer(last, 0) then
        result.blockers[#result.blockers + 1] = 'last_change_turn_missing'
        return result
    end
    if current_turn - last < spec.inactivity_after or state.value == spec.minimum then
        result.ready = true
        result.action = 'none'
        result.state = state
        return result
    end
    -- Use a turn-derived stable event identity so retries cannot decay twice.
    return M.plan_change(spec, state, -spec.inactivity_loss,
        'inactivity:' .. tostring(current_turn), current_turn)
end

return M
