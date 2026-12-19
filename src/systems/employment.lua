-- Pure employment ("sword for hire") state machine. No engine calls.
--
-- One active contract at most. Employers make offers (player accepts or
-- declines); while employed, the player is asked periodically whether to keep
-- serving, and rival employers may bid (accepting one switches employer).
-- Payments are returned as intents with stable ids; the caller persists the
-- returned state BEFORE executing a payment, so a reload can never pay twice
-- (at worst a failed payment is reported and not retried).
--
-- Temporary support is separate from employer pay: a bounded allowance paid
-- only while unemployed, for at most support.max_turns turns and
-- support.max_total gold, ending for good when the first contract starts.
local M = {}

M.VERSION = 1

local function valid_turn(value)
    return type(value) == 'number' and value >= 0 and value == math.floor(value)
end

local function copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

function M.new_state()
    return {
        version = M.VERSION,
        status = 'unemployed',
        contract = nil,
        seq = 0,
        board_open = false,
        cursor = 0,
        last_offer_turn = -1,
        last_rival_turn = -1,
        pending = nil,
        declined = {},
        rehire_block = {},
        support = {paid_turns = 0, total = 0, last_paid_turn = -1, ended = false},
        ended = nil,
    }
end

-- Employer specs: {key, id, name, stipend}. Returns map key -> spec.
local function employer_specs(config)
    local by_key = {}
    for i, spec in ipairs(config.employers or {}) do by_key[spec.key] = {spec = spec, index = i} end
    return by_key
end

function M.employer(config, key)
    local entry = employer_specs(config)[key]
    return entry and entry.spec or nil
end

function M.validate_config(config)
    local problems = {}
    if type(config) ~= 'table' then return {'config_missing'} end
    if type(config.employers) ~= 'table' or #config.employers == 0 then problems[#problems + 1] = 'employers_missing' end
    local ids, keys = {}, {}
    for _, spec in ipairs(config.employers or {}) do
        if type(spec.key) ~= 'string' or not spec.key:match('^[%w_]+$') then problems[#problems + 1] = 'employer_key_invalid' end
        if type(spec.id) ~= 'string' or not spec.id:match('^[%w_]+$') then problems[#problems + 1] = 'employer_id_invalid' end
        if type(spec.stipend) ~= 'number' or spec.stipend <= 0 or spec.stipend ~= math.floor(spec.stipend) then
            problems[#problems + 1] = 'stipend_invalid:' .. tostring(spec.id)
        end
        if ids[spec.id] or keys[spec.key] then problems[#problems + 1] = 'employer_duplicate:' .. tostring(spec.id) end
        ids[spec.id or ''] = true
        keys[spec.key or ''] = true
    end
    for _, name in ipairs({'review_interval', 'rival_interval', 'decline_cooldown', 'rehire_cooldown',
                           'first_offer_turn', 'pending_expiry_turns'}) do
        if not valid_turn(config[name]) then problems[#problems + 1] = name .. '_invalid' end
    end
    local support = config.support
    if type(support) ~= 'table' or type(support.amount) ~= 'number' or support.amount < 0
        or not valid_turn(support.max_turns) or type(support.max_total) ~= 'number'
        or not valid_turn(support.start_turn) then
        problems[#problems + 1] = 'support_invalid'
    end
    return problems
end

-- facts[key] = {valid=bool, alive=bool, human=bool, at_war=bool, error=string|nil}
-- Returns ordered list of eligible employer keys and a map key -> reason for the rest.
function M.eligibility(config, state, facts, turn)
    local eligible, reasons = {}, {}
    local current = state.contract and state.contract.employer or nil
    for _, spec in ipairs(config.employers) do
        local key = spec.key
        local fact = facts and facts[key]
        local reason
        if type(fact) ~= 'table' then reason = 'no_facts'
        elseif fact.error then reason = 'query_error'
        elseif fact.valid ~= true then reason = 'faction_missing'
        elseif fact.alive ~= true then reason = 'dead'
        elseif fact.human == true then reason = 'human'
        elseif fact.at_war ~= false then reason = 'at_war'
        elseif key == config.enemy then reason = 'enemy'
        elseif key == current then reason = 'current_employer'
        elseif (state.rehire_block[key] or -1) > turn then reason = 'rehire_cooldown'
        elseif (state.declined[key] or -1) > turn then reason = 'declined_recently'
        end
        if reason then reasons[key] = reason else eligible[#eligible + 1] = key end
    end
    return eligible, reasons
end

local function next_employer(config, state, eligible)
    if #eligible == 0 then return nil end
    local specs = employer_specs(config)
    local best, best_rank
    local n = #config.employers
    for _, key in ipairs(eligible) do
        local index = specs[key].index
        -- Rotate: first eligible employer after the cursor position.
        local rank = (index - state.cursor - 1) % n
        if best_rank == nil or rank < best_rank then best, best_rank = key, rank end
    end
    return best, specs[best].index
end

local function end_contract(config, state, turn, reason)
    local contract = state.contract
    state.ended = {employer = contract.employer, turn = turn, reason = reason, id = contract.id}
    state.rehire_block[contract.employer] = turn + config.rehire_cooldown
    state.contract = nil
    state.status = 'unemployed'
    state.last_offer_turn = turn
    return {kind = 'contract_ended', employer = contract.employer, reason = reason, id = contract.id}
end

local function start_contract(config, state, employer, turn)
    local spec = M.employer(config, employer)
    state.seq = state.seq + 1
    state.contract = {
        id = 'c' .. tostring(state.seq), employer = employer, stipend = spec.stipend,
        start_turn = turn, last_paid_turn = turn, payments = 0,
        next_review_turn = turn + config.review_interval,
    }
    state.status = 'employed'
    state.last_rival_turn = turn
    if not state.support.ended then
        state.support.ended = true
        state.support.ended_reason = 'employed'
    end
    return {kind = 'contract_started', employer = employer, id = state.contract.id,
            stipend = spec.stipend, first_ever = state.seq == 1}
end

-- Per-turn reconcile and payments. Returns {state, intents, events, notes}.
-- intents: {kind='stipend'|'support', amount, id} -- execute only after persisting state.
function M.plan_turn(config, state, facts, turn)
    local result = {state = nil, intents = {}, events = {}, notes = {}}
    if not valid_turn(turn) then result.blocker = 'turn_invalid'; return result end
    local s = copy(state)
    if s.pending and turn > s.pending.turn + config.pending_expiry_turns then
        result.notes[#result.notes + 1] = 'pending_expired:' .. s.pending.kind .. ':' .. tostring(s.pending.employer)
        s.pending = nil
    end
    if s.contract then
        local fact = facts and facts[s.contract.employer]
        if type(fact) ~= 'table' or fact.error then
            -- Unknown relationship: no payment, no termination (fail closed).
            result.notes[#result.notes + 1] = 'employer_unknown:no_payment'
        else
            local reason
            if fact.valid ~= true or fact.alive ~= true then reason = 'employer_dead'
            elseif fact.human == true then reason = 'employer_human'
            elseif fact.at_war ~= false then reason = 'war_with_employer'
            end
            if reason then
                result.events[#result.events + 1] = end_contract(config, s, turn, reason)
            elseif turn > s.contract.last_paid_turn then
                s.contract.last_paid_turn = turn
                s.contract.payments = s.contract.payments + 1
                result.intents[#result.intents + 1] = {
                    kind = 'stipend', amount = s.contract.stipend,
                    id = s.contract.id .. ':t' .. tostring(turn), employer = s.contract.employer,
                    first_of_contract = s.contract.payments == 1,
                }
            end
        end
    end
    local support = s.support
    if not s.contract and not support.ended and turn >= config.support.start_turn
        and turn > support.last_paid_turn then
        if support.paid_turns >= config.support.max_turns then
            support.ended = true
            support.ended_reason = 'max_turns'
        else
            local amount = math.min(config.support.amount, config.support.max_total - support.total)
            if amount <= 0 then
                support.ended = true
                support.ended_reason = 'max_total'
            else
                support.paid_turns = support.paid_turns + 1
                support.total = support.total + amount
                support.last_paid_turn = turn
                result.intents[#result.intents + 1] = {
                    kind = 'support', amount = amount, id = 'support:t' .. tostring(turn),
                }
            end
        end
    end
    result.state = s
    return result
end

-- Which dilemma (if any) to present this turn. Returns {action='offer'|'review'|'none', ...}.
function M.plan_prompt(config, state, facts, turn)
    if not valid_turn(turn) then return {action = 'none', reason = 'turn_invalid'} end
    if not state.board_open then return {action = 'none', reason = 'board_closed'} end
    if state.pending then return {action = 'none', reason = 'pending:' .. state.pending.kind} end
    if turn < config.first_offer_turn then return {action = 'none', reason = 'before_first_offer_turn'} end
    local eligible, reasons = M.eligibility(config, state, facts, turn)
    if state.contract then
        if turn >= state.contract.next_review_turn then
            return {action = 'review', employer = state.contract.employer, id = state.contract.id}
        end
        if config.rival_interval > 0 and turn >= state.last_rival_turn + config.rival_interval then
            local employer, index = next_employer(config, state, eligible)
            if employer then
                return {action = 'offer', employer = employer, rival = true, cursor = index}
            end
            return {action = 'none', reason = 'no_rival_eligible', reasons = reasons}
        end
        return {action = 'none', reason = 'employed'}
    end
    if state.last_offer_turn == turn then return {action = 'none', reason = 'already_offered_this_turn'} end
    local employer, index = next_employer(config, state, eligible)
    if not employer then return {action = 'none', reason = 'no_eligible_employer', reasons = reasons} end
    return {action = 'offer', employer = employer, rival = false, cursor = index}
end

-- Record that a prompt was presented (call, persist, then trigger the dilemma).
function M.mark_prompt(state, prompt, turn)
    local s = copy(state)
    s.pending = {kind = prompt.action, employer = prompt.employer, turn = turn, rival = prompt.rival or false}
    if prompt.action == 'offer' then
        s.cursor = prompt.cursor or s.cursor
        if prompt.rival then s.last_rival_turn = turn else s.last_offer_turn = turn end
    end
    return s
end

-- Undo mark_prompt when the engine refused to show the dilemma.
function M.clear_prompt(state)
    local s = copy(state)
    s.pending = nil
    return s
end

function M.open_board(state)
    local s = copy(state)
    local opened = not s.board_open
    s.board_open = true
    return s, opened
end

-- choice: 'FIRST' or 'SECOND'. kind/employer identify the dilemma answered.
-- Returns {state, events, blocker}.
function M.apply_choice(config, state, kind, employer, choice, turn)
    local result = {events = {}}
    local pending = state.pending
    if not pending then result.blocker = 'no_pending_prompt'; return result end
    if pending.kind ~= kind or pending.employer ~= employer then
        result.blocker = 'prompt_mismatch:' .. tostring(pending.kind) .. ':' .. tostring(pending.employer)
        return result
    end
    if choice ~= 'FIRST' and choice ~= 'SECOND' then result.blocker = 'choice_unknown'; return result end
    local s = copy(state)
    s.pending = nil
    if kind == 'offer' then
        if choice == 'FIRST' then
            if s.contract then
                if s.contract.employer == employer then result.blocker = 'already_serving'; return result end
                result.events[#result.events + 1] = end_contract(config, s, turn, 'switched')
            end
            result.events[#result.events + 1] = start_contract(config, s, employer, turn)
        else
            s.declined[employer] = turn + config.decline_cooldown
            result.events[#result.events + 1] = {kind = 'offer_declined', employer = employer}
        end
    elseif kind == 'review' then
        if not s.contract or s.contract.employer ~= employer then result.blocker = 'contract_changed'; return result end
        if choice == 'FIRST' then
            result.events[#result.events + 1] = end_contract(config, s, turn, 'ended_by_player')
        else
            s.contract.next_review_turn = turn + config.review_interval
            result.events[#result.events + 1] = {kind = 'contract_kept', employer = employer}
        end
    else
        result.blocker = 'prompt_kind_unknown'
        return result
    end
    result.state = s
    return result
end

function M.status_line(state, turn)
    local c = state.contract
    local parts = {'status=' .. state.status}
    if c then
        parts[#parts + 1] = 'employer=' .. c.employer
        parts[#parts + 1] = 'contract=' .. c.id
        parts[#parts + 1] = 'stipend=' .. tostring(c.stipend)
        parts[#parts + 1] = 'since_turn=' .. tostring(c.start_turn)
        parts[#parts + 1] = 'payments=' .. tostring(c.payments)
        parts[#parts + 1] = 'next_review_turn=' .. tostring(c.next_review_turn)
    end
    parts[#parts + 1] = 'board=' .. tostring(state.board_open)
    parts[#parts + 1] = 'pending=' .. (state.pending and (state.pending.kind .. ':' .. tostring(state.pending.employer)) or 'none')
    parts[#parts + 1] = 'support_paid=' .. tostring(state.support.total) .. '/' .. tostring(state.support.paid_turns) .. 't'
    parts[#parts + 1] = 'support_ended=' .. tostring(state.support.ended)
    if state.ended then
        parts[#parts + 1] = 'last_ended=' .. state.ended.employer .. ':' .. state.ended.reason .. ':t' .. tostring(state.ended.turn)
    end
    return table.concat(parts, ' ')
end

-- ------------------------------------------------------------------ codec
-- Flat 'k=v;' text; faction keys and ids are [%w_] only. Unknown or future
-- versions and malformed fields are rejected (caller must fail closed).

local function encode_map(map)
    local keys = {}
    for k in pairs(map) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = k .. ':' .. tostring(map[k]) end
    return table.concat(out, ',')
end

local function decode_map(text)
    local map = {}
    if text == '' then return map end
    for item in (text .. ','):gmatch('([^,]*),') do
        local k, v = item:match('^([%w_]+):(%-?%d+)$')
        if not k then return nil end
        map[k] = tonumber(v)
    end
    return map
end

function M.encode(state)
    local c = state.contract
    local p = state.pending
    local sp = state.support
    local fields = {
        'v=' .. tostring(state.version),
        'st=' .. state.status,
        'seq=' .. tostring(state.seq),
        'bo=' .. (state.board_open and '1' or '0'),
        'cur=' .. tostring(state.cursor),
        'lot=' .. tostring(state.last_offer_turn),
        'lrt=' .. tostring(state.last_rival_turn),
        'dc=' .. encode_map(state.declined),
        'rb=' .. encode_map(state.rehire_block),
        'sp=' .. table.concat({sp.paid_turns, sp.total, sp.last_paid_turn, sp.ended and 1 or 0}, ',')
            .. (sp.ended_reason and (',' .. sp.ended_reason) or ''),
    }
    if c then
        fields[#fields + 1] = 'c=' .. table.concat({c.id, c.employer, c.stipend, c.start_turn,
            c.last_paid_turn, c.payments, c.next_review_turn}, ',')
    end
    if p then
        fields[#fields + 1] = 'p=' .. table.concat({p.kind, p.employer or '-', p.turn, p.rival and 1 or 0}, ',')
    end
    if state.ended then
        local e = state.ended
        fields[#fields + 1] = 'e=' .. table.concat({e.employer, e.turn, e.reason, e.id or '-'}, ',')
    end
    return table.concat(fields, ';')
end

local function int(text)
    if type(text) ~= 'string' or not text:match('^%-?%d+$') then return nil end
    return tonumber(text)
end

local function split(text)
    local out = {}
    for item in (text .. ','):gmatch('([^,]*),') do out[#out + 1] = item end
    return out
end

function M.decode(raw)
    if type(raw) ~= 'string' or raw == '' then return nil, 'state_not_string' end
    local fields = {}
    for item in (raw .. ';'):gmatch('([^;]*);') do
        local k, v = item:match('^(%w+)=(.*)$')
        if not k or fields[k] ~= nil then return nil, 'state_malformed' end
        fields[k] = v
    end
    if int(fields.v) ~= M.VERSION then return nil, 'state_version:' .. tostring(fields.v) end
    local s = M.new_state()
    if fields.st ~= 'employed' and fields.st ~= 'unemployed' then return nil, 'state_status' end
    s.status = fields.st
    s.seq, s.cursor = int(fields.seq), int(fields.cur)
    s.last_offer_turn, s.last_rival_turn = int(fields.lot), int(fields.lrt)
    if not (s.seq and s.cursor and s.last_offer_turn and s.last_rival_turn) then return nil, 'state_numbers' end
    if fields.bo ~= '0' and fields.bo ~= '1' then return nil, 'state_board' end
    s.board_open = fields.bo == '1'
    s.declined, s.rehire_block = decode_map(fields.dc or ''), decode_map(fields.rb or '')
    if not s.declined or not s.rehire_block then return nil, 'state_maps' end
    local sp = split(fields.sp or '')
    if #sp < 4 or #sp > 5 then return nil, 'state_support' end
    s.support = {paid_turns = int(sp[1]), total = int(sp[2]), last_paid_turn = int(sp[3]),
                 ended = sp[4] == '1', ended_reason = sp[5]}
    if not (s.support.paid_turns and s.support.total and s.support.last_paid_turn)
        or (sp[4] ~= '0' and sp[4] ~= '1') then return nil, 'state_support' end
    if fields.c then
        local c = split(fields.c)
        if #c ~= 7 then return nil, 'state_contract' end
        s.contract = {id = c[1], employer = c[2], stipend = int(c[3]), start_turn = int(c[4]),
                      last_paid_turn = int(c[5]), payments = int(c[6]), next_review_turn = int(c[7])}
        for _, k in ipairs({'stipend', 'start_turn', 'last_paid_turn', 'payments', 'next_review_turn'}) do
            if s.contract[k] == nil then return nil, 'state_contract' end
        end
        if not c[1]:match('^c%d+$') or not c[2]:match('^[%w_]+$') then return nil, 'state_contract' end
    end
    if (s.status == 'employed') ~= (s.contract ~= nil) then return nil, 'state_status_contract' end
    if fields.p then
        local p = split(fields.p)
        if #p ~= 4 or (p[1] ~= 'offer' and p[1] ~= 'review') or not int(p[3]) then return nil, 'state_pending' end
        s.pending = {kind = p[1], employer = p[2] ~= '-' and p[2] or nil, turn = int(p[3]), rival = p[4] == '1'}
    end
    if fields.e then
        local e = split(fields.e)
        if #e ~= 4 or not int(e[2]) then return nil, 'state_ended' end
        s.ended = {employer = e[1], turn = int(e[2]), reason = e[3], id = e[4] ~= '-' and e[4] or nil}
    end
    return s
end

return M
