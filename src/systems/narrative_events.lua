-- Data-driven narrative framework. Content is supplied as localization keys and records;
-- conditions are evaluated here, while consequence intents require an explicit adapter.
local M = {}

local CONSEQUENCES = {
    set_flag = true,
    add_momentum = true,
    offer_contract = true,
    set_patronage = true,
    offer_character = true,
}

local function valid_key(value)
    return type(value) == 'string' and value ~= ''
end

local function valid_condition(condition)
    if condition == nil then return true end
    if type(condition) ~= 'table' then return false end
    if condition.all ~= nil or condition.any ~= nil then
        if condition.all ~= nil and condition.any ~= nil then return false end
        local list = condition.all or condition.any
        if type(list) ~= 'table' or #list == 0 then return false end
        for _, child in ipairs(list) do if not valid_condition(child) then return false end end
        return true
    end
    if condition['not'] ~= nil then
        for key in pairs(condition) do if key ~= 'not' then return false end end
        return valid_condition(condition['not'])
    end
    if not valid_key(condition.fact) then return false end
    if condition.op == 'exists' then return condition.value == nil end
    if condition.op == 'eq' or condition.op == 'neq' then return condition.value ~= nil end
    if condition.op == 'gte' or condition.op == 'lte' then return type(condition.value) == 'number' end
    if condition.op == 'in' then return type(condition.value) == 'table' and #condition.value > 0 end
    return false
end

local function validate_consequences(consequences)
    if type(consequences) ~= 'table' then return false end
    for _, item in ipairs(consequences) do
        if type(item) ~= 'table' or not CONSEQUENCES[item.kind] then return false end
        if item.kind == 'set_flag' and (not valid_key(item.key) or type(item.value) ~= 'boolean') then return false end
        if item.kind == 'add_momentum'
            and (not valid_key(item.event_id) or type(item.amount) ~= 'number'
                or item.amount ~= math.floor(item.amount)) then return false end
        if item.kind == 'offer_contract' and not valid_key(item.contract_id) then return false end
        if item.kind == 'set_patronage' and not valid_key(item.patron) then return false end
        if item.kind == 'offer_character' and not valid_key(item.character) then return false end
    end
    return true
end

function M.validate(event)
    local result = {valid = false, blockers = {}}
    if type(event) ~= 'table' then
        result.blockers[1] = 'event_missing'
        return result
    end
    if not valid_key(event.id) then result.blockers[#result.blockers + 1] = 'event_id_missing' end
    if not valid_key(event.dialogue_key) then result.blockers[#result.blockers + 1] = 'dialogue_key_missing' end
    if not valid_condition(event.condition) then result.blockers[#result.blockers + 1] = 'event_condition_invalid' end
    if type(event.choices) ~= 'table' or #event.choices == 0 then
        result.blockers[#result.blockers + 1] = 'event_choices_missing'
    else
        local seen = {}
        for _, choice in ipairs(event.choices) do
            if type(choice) ~= 'table' or not valid_key(choice.id) then
                result.blockers[#result.blockers + 1] = 'choice_id_invalid'
            else
                if seen[choice.id] then result.blockers[#result.blockers + 1] = 'choice_id_duplicate:' .. choice.id end
                seen[choice.id] = true
                if not valid_key(choice.label_key) then result.blockers[#result.blockers + 1] = 'choice_label_key_missing:' .. choice.id end
                if not valid_condition(choice.condition) then result.blockers[#result.blockers + 1] = 'choice_condition_invalid:' .. choice.id end
                if not validate_consequences(choice.consequences or {}) then
                    result.blockers[#result.blockers + 1] = 'choice_consequences_invalid:' .. choice.id
                end
            end
        end
    end
    result.valid = #result.blockers == 0
    return result
end

local function evaluate_condition(condition, facts)
    if condition == nil then return true end
    if condition.all then
        for _, child in ipairs(condition.all) do if not evaluate_condition(child, facts) then return false end end
        return true
    end
    if condition.any then
        for _, child in ipairs(condition.any) do if evaluate_condition(child, facts) then return true end end
        return false
    end
    if condition['not'] then return not evaluate_condition(condition['not'], facts) end
    local value = facts[condition.fact]
    if condition.op == 'exists' then return value ~= nil end
    if condition.op == 'eq' then return value == condition.value end
    if condition.op == 'neq' then return value ~= condition.value end
    if condition.op == 'gte' then return type(value) == 'number' and value >= condition.value end
    if condition.op == 'lte' then return type(value) == 'number' and value <= condition.value end
    if condition.op == 'in' then
        for _, candidate in ipairs(condition.value) do if value == candidate then return true end end
        return false
    end
    return false
end

function M.available(event, facts)
    local result = {ready = false, choices = {}, blockers = {}}
    local validation = M.validate(event)
    if not validation.valid then
        result.blockers = validation.blockers
        return result
    end
    if type(facts) ~= 'table' then
        result.blockers[1] = 'narrative_facts_missing'
        return result
    end
    result.ready = true
    result.event_id = event.id
    result.dialogue_key = event.dialogue_key
    if not evaluate_condition(event.condition, facts) then
        result.action = 'unavailable'
        return result
    end
    for _, choice in ipairs(event.choices) do
        if evaluate_condition(choice.condition, facts) then
            result.choices[#result.choices + 1] = {
                id = choice.id,
                label_key = choice.label_key,
            }
        end
    end
    result.action = #result.choices > 0 and 'show' or 'no_available_choices'
    return result
end

function M.plan_choice(event, choice_id, facts)
    local result = {ready = false, action = 'block', blockers = {}, intents = {}}
    local available = M.available(event, facts)
    if not available.ready then result.blockers = available.blockers; return result end
    if available.action ~= 'show' then
        result.blockers[1] = 'event_not_available'
        return result
    end
    local selected
    for _, choice in ipairs(event.choices) do
        if choice.id == choice_id then selected = choice; break end
    end
    if not selected or not evaluate_condition(selected.condition, facts) then
        result.blockers[1] = 'choice_not_available'
        return result
    end
    result.ready = true
    result.action = 'apply_consequences'
    result.event_id = event.id
    result.choice_id = selected.id
    result.intents = selected.consequences or {}
    return result
end

return M
