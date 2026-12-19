-- Pure opening validation for the layered custom start.
local M = {}

local function character_blockers(config, spec, entry)
    local blockers = {}
    local living = entry and entry.living or {}
    if #living ~= 1 then
        blockers[#blockers + 1] = spec.role .. ':expected_one_living_character:' .. tostring(#living)
        return blockers
    end
    local character = living[1]
    if character.cqi == nil then blockers[#blockers + 1] = spec.role .. ':missing_cqi' end
    if character.faction ~= config.faction then
        blockers[#blockers + 1] = spec.role .. ':wrong_faction'
    end
    if spec.require_force and character.force == nil then
        blockers[#blockers + 1] = spec.role .. ':not_deployed'
    end
    if spec.require_leader and character.is_leader ~= true then
        blockers[#blockers + 1] = spec.role .. ':not_faction_leader'
    end
    return blockers
end

-- Preflight before any mutation: 190E must already have installed Lü Bu as
-- leader with Gao Shun's army, and the enemy must be alive.
function M.preflight(config, snapshot)
    local result = {ready = true, blockers = {}}
    local function block(reason)
        result.ready = false
        result.blockers[#result.blockers + 1] = reason
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target = snapshot.target or {}
    local enemy = snapshot.enemy or {}
    if not target.exists then block('target_missing') end
    if target.exists and target.dead then block('target_dead') end
    if target.exists and target.is_human ~= true then block('target_not_human') end
    if not enemy.exists then block('enemy_missing') end
    if enemy.exists and enemy.dead then block('enemy_dead') end
    for _, spec in ipairs(config.mvp.characters) do
        if spec.bootstrap_required then
            local blockers = character_blockers(config, spec, snapshot.characters[spec.template])
            for _, reason in ipairs(blockers) do block(reason) end
        end
    end
    if target.leader ~= nil then
        for _, spec in ipairs(config.mvp.characters) do
            if spec.require_leader then
                local entry = snapshot.characters[spec.template]
                local living = entry and entry.living or {}
                if #living == 1 and living[1].cqi ~= nil and living[1].cqi ~= target.leader then
                    block(spec.role .. ':leader_cqi_mismatch')
                end
            end
        end
    end
    return result
end

-- Final opening check. Used for diagnostics and to report readiness.
function M.evaluate(config, snapshot)
    local result = {ready = true, blockers = {}}
    local function block(reason)
        result.ready = false
        result.blockers[#result.blockers + 1] = reason
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target = snapshot.target or {}
    local enemy = snapshot.enemy or {}
    local diplomacy = snapshot.diplomacy or {}
    local opening = config.mvp.opening or {}
    if not target.exists then block('target_missing') end
    if target.exists and target.dead then block('target_dead') end
    if target.exists and target.is_human ~= true then block('target_not_human') end
    if target.exists and opening.require_zero_regions and target.regions ~= 0 then
        block('target_has_settlements')
    end
    if target.exists and opening.min_forces and (target.forces or 0) < opening.min_forces then
        block('expected_at_least_forces:' .. tostring(opening.min_forces))
    end
    if not enemy.exists then block('enemy_missing') end
    if enemy.exists and enemy.dead then block('enemy_dead') end
    if opening.require_at_war_with_enemy and diplomacy.at_war ~= true then
        block('required_war_not_confirmed')
    end
    local survival = config.mvp.survival
    if survival and survival.require_at_start then
        if type(target.regionless_bundle) ~= 'boolean' then
            block('regionless_bundle_state_unknown')
        elseif target.regionless_bundle ~= true then
            block('regionless_bundle_missing')
        end
    end
    for _, spec in ipairs(config.mvp.characters) do
        local blockers = character_blockers(config, spec, snapshot.characters[spec.template])
        for _, reason in ipairs(blockers) do block(reason) end
    end
    return result
end

return M
