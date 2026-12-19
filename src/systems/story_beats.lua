-- Pure mapping from mechanical events to once-only story incidents.
-- Presentation only: it never pays, moves, creates or terminates anything.
-- Story state is a set of flags kept apart from the employment state.
local M = {}

local AUTO_END = {employer_dead = true, employer_human = true, war_with_employer = true}

function M.new_state() return {flags = {}} end

-- Returns {key=incident_key, flag=flag_or_nil} or nil.
-- event: {kind=..., ...}; facts: {diaochan_present=bool}
function M.beat(records, employer_id, state, event, facts)
    local story = records.story
    local flags = state.flags
    if event.kind == 'board_opened' then
        if not flags.spear then return {key = story.spear, flag = 'spear'} end
    elseif event.kind == 'contract_started' then
        if not flags.red_hare and employer_id then
            local variant = (facts and facts.diaochan_present) and '_d' or '_g'
            return {key = story.red_hare_prefix .. employer_id .. variant, flag = 'red_hare'}
        end
    elseif event.kind == 'stipend_paid' then
        local flag = 'silver_' .. tostring(event.contract)
        if event.first_of_contract and not flags[flag] then return {key = story.silver, flag = flag} end
    elseif event.kind == 'diaochan_joined' then
        if not flags.letter then return {key = story.letter, flag = 'letter'} end
    elseif event.kind == 'contract_ended' then
        if AUTO_END[event.reason] then return {key = story.contract_ended, flag = nil} end
    end
    return nil
end

function M.mark(state, flag)
    local flags = {}
    for k, v in pairs(state.flags) do flags[k] = v end
    if flag then flags[flag] = true end
    return {flags = flags}
end

function M.encode(state)
    local keys = {}
    for k in pairs(state.flags) do keys[#keys + 1] = k end
    table.sort(keys)
    return 'v1:' .. table.concat(keys, ',')
end

function M.decode(raw)
    if type(raw) ~= 'string' then return nil, 'story_not_string' end
    local body = raw:match('^v1:(.*)$')
    if not body then return nil, 'story_version' end
    local state = M.new_state()
    for flag in body:gmatch('[^,]+') do
        if not flag:match('^[%w_]+$') then return nil, 'story_malformed' end
        state.flags[flag] = true
    end
    return state
end

return M
