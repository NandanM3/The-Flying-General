-- Strict versioned key/value state. Pure Lua; no engine calls.
local M = {}

local ORDER = {
    'version', 'bootstrap_turn', 'reconciled_turn', 'diaochan',
    'survival', 'vassalage', 'war', 'incident_count', 'last_incident_turn',
    'last_incident_result',
}
local NUMBERS = {
    version = true, bootstrap_turn = true, reconciled_turn = true,
    incident_count = true, last_incident_turn = true,
}
local TEXTS = {
    diaochan = true, survival = true, vassalage = true, war = true,
    last_incident_result = true,
}
local TEXT_FIELDS = {'diaochan', 'survival', 'vassalage', 'war'}

local function valid_text(value)
    return value == 'ok' or value == 'blocked' or value == 'pending'
end

function M.new(version)
    local state = {version = version, incident_count = 0}
    for _, key in ipairs(TEXT_FIELDS) do state[key] = 'pending' end
    return state
end

function M.serialize(state)
    if type(state) ~= 'table' then return nil, 'state_not_table' end
    local parts = {}
    for _, key in ipairs(ORDER) do
        local value = state[key]
        if value ~= nil then
            if NUMBERS[key] then
                if type(value) ~= 'number' or value < 0 or value ~= math.floor(value) then
                    return nil, 'state_field_invalid:' .. key
                end
                value = string.format('%d', value)
            elseif TEXTS[key] then
                if type(value) ~= 'string' or not valid_text(value) then
                    return nil, 'state_field_invalid:' .. key
                end
            else
                return nil, 'state_field_unknown:' .. key
            end
            parts[#parts + 1] = key .. '=' .. value
        end
    end
    return table.concat(parts, ';')
end

-- Returns state, true on success; nil, false, reason on corrupt or future state.
function M.parse(raw, current_version)
    if type(current_version) ~= 'number' or current_version < 1 then
        return nil, false, 'state_current_version_invalid'
    end
    if type(raw) ~= 'string' or raw == '' then
        return nil, false, 'state_corrupt:empty'
    end
    local state, seen = {}, {}
    for token in raw:gmatch('[^;]+') do
        local key, value = token:match('^([a-z_]+)=([%w_%-]+)$')
        if not key then return nil, false, 'state_corrupt:token' end
        if seen[key] then return nil, false, 'state_corrupt:duplicate:' .. key end
        seen[key] = true
        if NUMBERS[key] then
            local number = tonumber(value)
            if not number or number < 0 or number ~= math.floor(number) then
                return nil, false, 'state_corrupt:number:' .. key
            end
            state[key] = number
        elseif TEXTS[key] then
            if not valid_text(value) then
                return nil, false, 'state_corrupt:value:' .. key
            end
            state[key] = value
        else
            return nil, false, 'state_corrupt:unknown_field:' .. key
        end
    end
    if state.version == nil then return nil, false, 'state_corrupt:missing_version' end
    if state.version < 1 then return nil, false, 'state_corrupt:version' end
    if state.version > current_version then
        return nil, false, 'state_future_version:' .. tostring(state.version)
    end
    -- Version 1 is the first format; later versions add explicit migrations here.
    if state.version < current_version then state.version = current_version end
    for _, key in ipairs(TEXT_FIELDS) do
        if state[key] == nil then state[key] = 'pending' end
    end
    if state.incident_count == nil then state.incident_count = 0 end
    return state, true
end

return M
