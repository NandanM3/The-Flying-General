-- Pure fail-closed opening order for V0.2.4. No game calls.
local M = {}

local function valid_key(value)
    return type(value) == 'string' and value ~= ''
end

function M.plan(spec, snapshot)
    local result = {ready=false, blockers={}, steps={}}
    local function block(reason)
        result.blockers[#result.blockers+1] = reason
    end
    if type(spec) ~= 'table' or not valid_key(spec.faction)
        or not valid_key(spec.enemy) or not valid_key(spec.recipient) then
        block('opening_spec_invalid')
    end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target, enemy, recipient = snapshot.target or {}, snapshot.enemy or {}, snapshot.recipient or {}
    if not target.exists or target.dead then block('host_missing_or_dead') end
    if target.is_human ~= true then block('host_not_human') end
    if not enemy.exists or enemy.dead then block('enemy_missing_or_dead') end
    if not recipient.exists or recipient.dead then block('recipient_missing_or_dead') end
    if recipient.at_war == true then block('recipient_at_war') end
    if type(target.regions) ~= 'number' or target.regions < 0 then block('host_regions_unknown') end
    if type(target.forces) ~= 'number' or target.forces < 0 then block('host_forces_unknown') end
    if type(target.treasury) ~= 'number' then block('host_treasury_unknown') end
    if type(target.regionless_bundle) ~= 'boolean' then block('regionless_bundle_unknown') end
    if type(snapshot.diplomacy) ~= 'table'
        or type(snapshot.diplomacy.at_war) ~= 'boolean' then
        block('diplomacy_unknown')
    end
    if #result.blockers > 0 then return result end

    result.steps[#result.steps+1] = {action='establish_lu_bu_leadership'}
    result.steps[#result.steps+1] = {action='create_or_reuse_lu_bu_force'}
    result.steps[#result.steps+1] = {action='place_required_companions'}
    result.steps[#result.steps+1] = {action='transfer_unwanted_characters', recipient=spec.recipient}
    result.steps[#result.steps+1] = {action='break_vassalage', expected_master=spec.expected_master}
    result.steps[#result.steps+1] = {action='declare_war', enemy=spec.enemy}
    result.steps[#result.steps+1] = {action='apply_landless_support'}
    result.steps[#result.steps+1] = {action='verify_active_force'}
    if target.regions > 0 then
        result.steps[#result.steps+1] = {action='transfer_regions', recipient=spec.recipient}
    end
    result.steps[#result.steps+1] = {action='verify_landless_opening'}
    result.ready = true
    return result
end

function M.may_transfer_final_region(snapshot, required_templates, leader_template, bundle)
    local result = {ready=false, blockers={}}
    local function block(reason) result.blockers[#result.blockers+1] = reason end
    if type(snapshot) ~= 'table' or snapshot.error then
        block('snapshot_incomplete:' .. tostring(snapshot and snapshot.error or 'nil'))
        return result
    end
    local target = snapshot.target or {}
    if type(target.regions) ~= 'number' or target.regions < 1 then block('no_final_region') end
    if type(target.forces) ~= 'number' or target.forces < 1 then block('no_active_force') end
    if target.leader_template ~= leader_template then block('lu_bu_not_faction_leader') end
    if target.force_commander_template ~= leader_template then block('lu_bu_not_force_commander') end
    if target.regionless_bundle ~= true or bundle == nil or bundle == '' then
        block('landless_support_not_confirmed')
    end
    for _, template in ipairs(required_templates or {}) do
        local found = false
        for _, entry in ipairs((snapshot.characters or {})[template] and snapshot.characters[template].living or {}) do
            if entry.faction == target.faction and (entry.force ~= nil or template == leader_template) then
                found = true
            end
        end
        if not found then block('required_character_not_active:' .. tostring(template)) end
    end
    result.ready = #result.blockers == 0
    return result
end

return M
