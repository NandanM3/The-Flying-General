-- Pure mercenary contract lifecycle planner. Mutations/payments are returned as intents.
local M = {}

local function valid_turn(value)
    return type(value) == 'number' and value >= 0 and value == math.floor(value)
end

local function valid_contract(spec)
    if type(spec) ~= 'table' then return false, 'contract_spec_missing' end
    if type(spec.id) ~= 'string' or spec.id == '' then return false, 'contract_id_missing' end
    if type(spec.mercenary) ~= 'string' or spec.mercenary == '' then return false, 'mercenary_key_missing' end
    if type(spec.objective) ~= 'table'
        or type(spec.objective.kind) ~= 'string' or spec.objective.kind == ''
        or type(spec.objective.target) ~= 'number' or spec.objective.target < 1
        or spec.objective.target ~= math.floor(spec.objective.target) then
        return false, 'objective_invalid'
    end
    if not valid_turn(spec.duration) or spec.duration < 1 then return false, 'duration_invalid' end
    if type(spec.deposit) ~= 'number' or spec.deposit < 0 then return false, 'deposit_invalid' end
    if type(spec.reward) ~= 'number' or spec.reward < 0 then return false, 'reward_invalid' end
    return true
end

local function copy_contract(contract)
    return {
        id = contract.id,
        mercenary = contract.mercenary,
        objective = {kind = contract.objective.kind, target = contract.objective.target},
        progress = contract.progress or 0,
        accepted_turn = contract.accepted_turn,
        deadline_turn = contract.deadline_turn,
        deposit = contract.deposit,
        reward = contract.reward,
        status = contract.status or 'active',
        settlement_id = contract.settlement_id,
    }
end

function M.plan_accept(spec, state, context)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    local valid, reason = valid_contract(spec)
    if not valid then result.blockers[#result.blockers + 1] = reason end
    if type(state) ~= 'table' then result.blockers[#result.blockers + 1] = 'contract_state_invalid' end
    if type(context) ~= 'table' or not valid_turn(context.turn) then
        result.blockers[#result.blockers + 1] = 'current_turn_invalid'
    end
    if type(context) == 'table' and (type(context.treasury) ~= 'number' or context.treasury < 0) then
        result.blockers[#result.blockers + 1] = 'treasury_invalid'
    end
    if #result.blockers > 0 then return result end
    if state.active ~= nil then
        result.blockers[#result.blockers + 1] = 'contract_already_active'
        return result
    end
    if context.treasury < spec.deposit then
        result.blockers[#result.blockers + 1] = 'deposit_unaffordable'
        return result
    end
    local contract = {
        id = spec.id,
        mercenary = spec.mercenary,
        objective = {kind = spec.objective.kind, target = spec.objective.target},
        progress = 0,
        accepted_turn = context.turn,
        deadline_turn = context.turn + spec.duration,
        deposit = spec.deposit,
        reward = spec.reward,
        status = 'active',
    }
    result.ready = true
    result.action = 'accept'
    result.state = {active = contract, settled = state.settled or {}}
    if spec.deposit > 0 then
        result.intents[1] = {kind = 'charge', amount = spec.deposit, id = spec.id .. ':deposit'}
    end
    return result
end

function M.plan_progress(contract, observed, turn)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    if type(contract) ~= 'table' or contract.status ~= 'active' then
        result.blockers[#result.blockers + 1] = 'contract_not_active'
    end
    if type(observed) ~= 'number' or observed < 0 or observed ~= math.floor(observed) then
        result.blockers[#result.blockers + 1] = 'objective_progress_invalid'
    end
    if not valid_turn(turn) then result.blockers[#result.blockers + 1] = 'current_turn_invalid' end
    if #result.blockers > 0 then return result end
    local next_contract = copy_contract(contract)
    if turn > contract.deadline_turn then
        next_contract.status = 'expired'
        result.action = 'expire'
    else
        next_contract.progress = math.min(contract.objective.target, math.max(contract.progress or 0, observed))
        if next_contract.progress >= contract.objective.target then
            next_contract.status = 'completed'
            result.action = 'complete'
        else
            result.action = 'progress'
        end
    end
    result.ready = true
    result.contract = next_contract
    result.intents[1] = {kind = 'objective_update', amount = next_contract.progress}
    return result
end

-- Settlement is idempotent by caller-provided identity. Rewards are never
-- emitted without a stable identity and are not directly paid by this module.
function M.plan_settlement(contract, settled_ids, outcome, settlement_id)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    if type(contract) ~= 'table' or (contract.status ~= 'completed' and contract.status ~= 'expired') then
        result.blockers[#result.blockers + 1] = 'contract_not_settleable'
    end
    if type(settled_ids) ~= 'table' then result.blockers[#result.blockers + 1] = 'settlement_ledger_invalid' end
    if outcome ~= 'success' and outcome ~= 'failure' then result.blockers[#result.blockers + 1] = 'outcome_invalid' end
    if type(settlement_id) ~= 'string' or settlement_id == '' then
        result.blockers[#result.blockers + 1] = 'settlement_id_missing'
    end
    if #result.blockers > 0 then return result end
    for _, existing in ipairs(settled_ids) do
        if existing == settlement_id then
            result.ready = true
            result.action = 'duplicate_noop'
            result.next_settled = settled_ids
            return result
        end
    end
    local next_settled = {}
    for i, existing in ipairs(settled_ids) do next_settled[i] = existing end
    next_settled[#next_settled + 1] = settlement_id
    result.ready = true
    result.action = 'settle'
    result.next_settled = next_settled
    result.intents[1] = {
        kind = outcome == 'success' and 'pay_reward' or 'release_reserve',
        amount = outcome == 'success' and contract.reward or contract.deposit,
        id = settlement_id,
    }
    return result
end

return M
