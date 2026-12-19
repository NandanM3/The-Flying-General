-- Pure opening diplomacy plan. All deal/faction keys arrive via spec.
local M = {}

local function blockers_for(spec, snapshot)
    local blockers = {}
    local function block(reason) blockers[#blockers + 1] = reason end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return blockers
    end
    local target = snapshot.target or {}
    local enemy = snapshot.enemy or {}
    local diplomacy = snapshot.diplomacy
    if not target.exists then block('target_missing') end
    if target.exists and target.dead then block('target_dead') end
    if not enemy.exists then block('enemy_missing') end
    if enemy.exists and enemy.dead then block('enemy_dead') end
    if type(diplomacy) ~= 'table' then
        block('diplomacy_snapshot_missing')
        return blockers
    end
    if type(diplomacy.at_war) ~= 'boolean' then block('war_status_unknown') end
    local master = diplomacy.vassal_master
    local independence_target = spec.independence_target or spec.enemy
    if master ~= nil then
        if type(master) ~= 'string' or master == '' then
            block('vassal_master_unknown')
        elseif master == spec.target then
            block('vassal_master_is_self')
        elseif master ~= independence_target then
            block('unexpected_vassal_master:' .. master)
        end
    end
    return blockers
end

function M.plan(spec, snapshot)
    local blockers = blockers_for(spec, snapshot)
    local result = {ready = false, blockers = blockers, steps = {}}
    if #blockers > 0 then return result end

    local diplomacy = snapshot.diplomacy
    local independence_target = spec.independence_target or spec.enemy
    if diplomacy.vassal_master == independence_target then
        if type(spec.independence_deal) ~= 'string' or spec.independence_deal == '' then
            result.blockers[#result.blockers + 1] = 'independence_deal_missing'
            return result
        end
        result.steps[#result.steps + 1] = {
            action = 'break_vassalage',
            primary = spec.target,
            target = independence_target,
            deal = spec.independence_deal,
        }
    end
    if diplomacy.at_war ~= true then
        result.steps[#result.steps + 1] = {
            action = 'declare_war',
            primary = spec.target,
            target = spec.enemy,
        }
    end
    result.ready = true
    return result
end

return M
