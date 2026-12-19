-- Pure character placement plan. Engine calls stay in the adapter.
local M = {}

-- entry = {
--   living = { {cqi=..., faction=..., ...}, ... }, -- living matches across all courts
--   template_exists = boolean, template_dead = boolean,
-- }
function M.plan(target_faction, entry, allow_create)
    if type(target_faction) ~= 'string' or target_faction == '' then
        return {action = 'block', reason = 'invalid_target_faction'}
    end
    if type(entry) ~= 'table' or type(entry.living) ~= 'table' then
        return {action = 'block', reason = 'missing_character_scan'}
    end
    local living = entry.living
    if #living > 1 then
        return {action = 'block', reason = 'duplicate_character', matches = #living}
    end
    if #living == 1 then
        local character = living[1]
        if character == nil or character.cqi == nil then
            return {action = 'block', reason = 'missing_cqi'}
        end
        if character.faction == target_faction then
            return {action = 'none', reason = 'already_in_faction', cqi = character.cqi}
        end
        return {
            action = 'move', reason = 'wrong_faction',
            cqi = character.cqi, from = character.faction,
        }
    end
    if entry.template_exists == true and entry.template_dead == true then
        return {action = 'block', reason = 'template_dead'}
    end
    if entry.template_exists == true then
        -- A living template missing from the court scan means incomplete queries.
        return {action = 'block', reason = 'template_scan_mismatch'}
    end
    if allow_create == true then
        return {action = 'create', reason = 'template_missing'}
    end
    return {action = 'block', reason = 'missing_character'}
end

return M
