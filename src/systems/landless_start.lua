-- Pure startup validation. No engine calls and no faction-specific identifiers.
local M = {}

function M.evaluate(config, snapshot)
    local result = {ready = true, blockers = {}, observations = {}}
    local function block(message)
        result.ready = false
        result.blockers[#result.blockers + 1] = message
    end
    if snapshot.error then block('snapshot_incomplete:' .. snapshot.error) end
    if snapshot.campaign ~= config.campaign then block('wrong_campaign') end
    if snapshot.multiplayer then block('multiplayer_unsupported') end
    if snapshot.local_faction ~= config.faction then block('target_not_player') end
    if not snapshot.target or not snapshot.target.exists then
        block('target_missing')
        return result
    end
    if snapshot.target.dead then block('target_dead') end
    if snapshot.target.regions ~= 0 then block('target_has_settlements') end
    if snapshot.target.forces ~= 1 then block('expected_one_army') end
    local shared_force
    for _, spec in ipairs(config.characters) do
        local matches = snapshot.characters[spec.template] or {}
        if #matches ~= 1 then
            block(spec.role .. ':expected_one_living_character:' .. tostring(#matches))
        else
            local ch = matches[1]
            if ch.faction ~= config.faction then block(spec.role .. ':wrong_faction') end
            if not ch.force then
                block(spec.role .. ':not_deployed')
            elseif shared_force and ch.force ~= shared_force then
                block(spec.role .. ':different_army')
            else
                shared_force = ch.force
            end
            if spec.role == 'leader' and ch.cqi ~= snapshot.target.leader then
                block('leader:not_faction_leader')
            end
        end
    end
    if not snapshot.enemy or not snapshot.enemy.exists or snapshot.enemy.dead then
        block('enemy_missing_or_dead')
    end
    if snapshot.at_war ~= true then block('required_war_not_confirmed') end
    result.observations.regionless_bundle = snapshot.target.regionless_bundle
    return result
end

return M
