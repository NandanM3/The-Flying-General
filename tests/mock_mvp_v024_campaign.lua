-- Stateful mocked campaign engine for V0.2.4 opening-fix tests.
-- NOT a game runtime. Models only the verified API shapes used by V0.2.4.
local function list(items)
    return {num_items=function() return #items end,
            item_at=function(_, i) return items[i+1] end}
end

local mock = {}
local factions, faction_order, fq = {}, {}, {}
local characters = {}
local forces, force_order = {}, {}
local regions, region_order = {}, {}
local next_cqi = 1000
local next_force_id = 100
local saved = {}
local nullq = {is_null_interface=function() return true end}
local logs, listeners, callbacks, first_tick_callbacks = {}, {}, {}, {}
local deal_calls, war_calls, bundle_calls = {}, {}, {}
local create_calls, move_calls, force_calls, attach_calls = {}, {}, {}, {}
local region_transfer_calls, diplomacy_enable_calls, events = {}, {}, {}
local vassal_of, war_pairs = {}, {}
local diplomacy_precheck_calls = {}
-- V0.2.8: dilemma/incident launches and the cross-check answer per dilemma key.
local trigger_calls, choice_made = {}, {}
local opts = {allow_break=true, allow_war=true, allow_attach=true,
              allow_create_force=true, allow_region_transfer=true,
              allow_create=true}
local state = {campaign='3k_main_campaign_map', turn=1,
               local_faction='3k_main_faction_gao_gan', multiplayer=false}

local function event(name)
    events[#events+1] = name
end
local fire_event -- assigned below; used by force creation to raise events
local char_query -- assigned below; used by force_query:general_character

-- Methods removed by mock.drop_method(kind, name), modelling documented 3K
-- methods that are absent at runtime (V0.2.6: default_force_orientation_angle).
-- kind is one of faction, force, character, modify_character, modify_model,
-- modify_force; objects are stripped when built.
local dropped = {}
local function strip(kind, object)
    for name in pairs(dropped[kind] or {}) do object[name] = nil end
    return object
end

local function find_char_cqi(cqi)
    for _, ch in ipairs(characters) do
        if ch.cqi == cqi then return ch end
    end
end

local function find_char_template(template)
    for _, ch in ipairs(characters) do
        if ch.template == template then return ch end
    end
end

local function force_commander(force)
    for _, ch in ipairs(characters) do
        if ch.has_force and ch.force == force.id and not ch.dead then return ch end
    end
end

-- Retinue commanders of a force: its general first, then attached members
-- in cqi order. A 3K army holds up to three retinues.
local function force_retinue_chars(force)
    local result = {}
    local commander = force_commander(force)
    if commander then result[#result+1] = commander end
    local cqis = {}
    for cqi in pairs(force.members or {}) do cqis[#cqis+1] = cqi end
    table.sort(cqis)
    for _, cqi in ipairs(cqis) do
        local ch = find_char_cqi(cqi)
        if ch and ch ~= commander then result[#result+1] = ch end
    end
    return result
end

local function force_query(force)
    local q = {}
    q.is_null_interface = function() return false end
    q.command_queue_index = function() return force.id end
    q.unit_list = function()
        local items = {}
        for i = 1, force.units do items[i] = {is_null_interface=function() return false end} end
        return list(items)
    end
    q.military_force_retinues = function()
        local items = {}
        for _, ch in ipairs(force_retinue_chars(force)) do
            items[#items+1] = {
                is_null_interface=function() return false end,
                retinue_commander=function()
                    local cq = {}
                    cq.is_null_interface=function() return false end
                    cq.cqi=function() return ch.cqi end
                    return cq
                end,
            }
        end
        return list(items)
    end
    q.character_list = function()
        local items = {}
        for _, ch in ipairs(force_retinue_chars(force)) do items[#items+1] = char_query(ch) end
        return list(items)
    end
    q.has_general = function() return force_commander(force) ~= nil end
    q.is_armed_citizenry = function() return force.armed_citizenry and true or false end
    q.upkeep = function() return force.upkeep or 0 end
    q.active_stance = function()
        return 'MILITARY_FORCE_ACTIVE_STANCE_TYPE_NONE'
    end
    q.faction = function() return fq[force.faction] or nullq end
    q.general_character = function()
        for _, ch in ipairs(characters) do
            if ch.has_force and ch.force == force.id then return char_query(ch) end
        end
        return nullq
    end
    return strip('force', q)
end

local function region_query(reg)
    local q = {}
    q.is_null_interface = function() return false end
    q.name = function() return reg.key end
    q.owning_faction = function() return fq[reg.owner] or nullq end
    return q
end

char_query = function(ch)
    local q = {}
    q.cqi = function() return ch.cqi end
    q.is_null_interface = function() return false end
    q.is_dead = function() return ch.dead and true or false end
    q.generation_template_key = function() return ch.template end
    q.faction = function() return fq[ch.faction] or nullq end
    q.has_military_force = function() return ch.has_force and true or false end
    q.military_force = function()
        local fid = ch.has_force and ch.force or ch.retinue_force
        -- Hypothesis switch: a retinue general may not report the army it
        -- serves in through military_force(); only force lists show it.
        if not ch.has_force and opts.retinue_hidden_from_character_force then fid = nil end
        if not fid or not forces[fid] then return nullq end
        return force_query(forces[fid])
    end
    q.is_embedded_in_military_force = function()
        return ch.retinue_force ~= nil and true or false
    end
    q.commanded_military_force_retinue = function()
        return {is_null_interface=function() return true end,
                owning_military_force=function()
                    error('owning_military_force called on null interface')
                end}
    end
    q.is_faction_leader = function()
        local data = factions[ch.faction]
        return data ~= nil and data.leader_cqi == ch.cqi
    end
    q.get_is_deployable = function() return ch.deployable and true or false end
    q.is_deployed = function()
        return (ch.has_force or ch.retinue_force ~= nil) and true or false
    end
    q.character_post = function() return nullq end
    return strip('character', q)
end

local function add_force(faction_key, id, units, commander_cqi)
    local force = {id=id, faction=faction_key, units=units, members={}}
    forces[id] = force
    force_order[#force_order+1] = id
    if id >= next_force_id then next_force_id = id + 1 end
    if commander_cqi then
        local ch = find_char_cqi(commander_cqi)
        if ch then
            ch.has_force = true
            ch.force = id
        end
    end
    return force
end

local function add_region(key, owner)
    regions[key] = {key=key, owner=owner}
    region_order[#region_order+1] = key
end

local function add_faction(key, data)
    data = data or {}
    data.key = key
    data.dead = data.dead or false
    data.human = data.human or false
    data.bundles = data.bundles or {}
    data.treasury = data.treasury or 0
    factions[key] = data
    faction_order[#faction_order+1] = key
    local q = {}
    q.name = function() return key end
    q.is_null_interface = function() return false end
    q.is_dead = function() return data.dead and true or false end
    q.is_human = function() return data.human and true or false end
    q.treasury = function() return data.treasury end
    q.region_list = function()
        local items = {}
        for _, rk in ipairs(region_order) do
            if regions[rk].owner == key then items[#items+1] = region_query(regions[rk]) end
        end
        return list(items)
    end
    q.military_force_list = function()
        local items = {}
        for _, fid in ipairs(force_order) do
            if forces[fid].faction == key then items[#items+1] = force_query(forces[fid]) end
        end
        return list(items)
    end
    q.character_list = function()
        local items = {}
        for _, ch in ipairs(characters) do
            if ch.faction == key then
                -- Expose observations unchanged; the production adapter owns
                -- identity deduplication and consistency checks.
                items[#items+1] = char_query(ch)
            end
        end
        return list(items)
    end
    q.has_effect_bundle = function(_, bundle) return data.bundles[bundle] ~= nil end
    -- 3K reference (doc only): projected_net_income(), losing_money().
    q.projected_net_income = function() return data.net_income or 0 end
    q.losing_money = function() return (data.net_income or 0) < 0 end
    q.faction_leader = function()
        if data.leader_cqi == nil then return nullq end
        local ch = find_char_cqi(data.leader_cqi)
        if not ch or ch.faction ~= key then return nullq end
        return char_query(ch)
    end
    q.get_valid_spawn_location_in_region = function(_, region_key, ignored)
        if opts.allow_spawn == false then return false end
        if not regions[region_key] then return false end
        return true, 11, 22
    end
    q.is_vassal = function() return vassal_of[key] ~= nil end
    q.has_specified_diplomatic_deal_with = function(_, component, other)
        return false
    end
    -- QUERY_FACTION:can_apply_automatic_diplomatic_deal(deal, other, params).
    q.can_apply_automatic_diplomatic_deal = function(_, deal, other, params)
        diplomacy_precheck_calls[#diplomacy_precheck_calls+1] = {faction=key,
            deal=deal, other=other and other:name() or nil, params=params}
        if opts.can_apply_result ~= nil then return opts.can_apply_result end
        if deal == 'data_defined_situation_vassal_declares_independence' then
            return other ~= nil and vassal_of[key] == other:name()
        end
        return false
    end
    fq[key] = strip('faction', q)
end

local function opt(spec, key)
    if type(spec) ~= 'table' then return nil end
    return spec[key]
end

local function add_character(spec)
    assert(type(spec) == 'table', 'add_character requires a Lua table')
    assert(type(spec.template) == 'string' and type(spec.faction) == 'string',
        'add_character requires template and faction')
    local cqi = opt(spec, 'cqi')
    if cqi == nil then
        cqi = next_cqi
        next_cqi = next_cqi + 1
    elseif cqi >= next_cqi then
        next_cqi = cqi + 1
    end
    local ch = {
        cqi=cqi, template=opt(spec, 'template'), faction=opt(spec, 'faction'),
        dead=opt(spec, 'dead') and true or false,
        has_force=opt(spec, 'has_force') and true or false,
        force=opt(spec, 'force'), retinue_force=nil, deployable=false,
    }
    characters[#characters+1] = ch
    return cqi
end

local model = {}
model.campaign_name = function() return state.campaign end
-- 3K reference documents a string; base scripts compare the result with a
-- number (dilemma_choice_made(q_faction, key) == 1). The mock returns what a
-- test sets (number or string), default -1.
model.event_generator_interface = function()
    return {dilemma_choice_made=function(_, faction, key)
        if choice_made[key] == nil then return -1 end
        return choice_made[key]
    end}
end
model.character_for_template = function(_, template)
    local ch = find_char_template(template)
    if ch then return char_query(ch) end
    return nullq
end
model.world = function()
    return {
        faction_list=function()
            local items = {}
            for _, key in ipairs(faction_order) do items[#items+1] = fq[key] end
            return list(items)
        end,
        region_manager=function()
            return {region_by_key=function(_, key)
                if regions[key] then return region_query(regions[key]) end
                return nullq
            end}
        end,
    }
end

local cm = {}
cm.query_model = function() return model end
cm.query_faction = function(_, key) return fq[key] or nullq end
cm.turn_number = function() return state.turn end
cm.is_multiplayer = function() return state.multiplayer and true or false end
cm.get_local_faction = function() return state.local_faction end
cm.add_first_tick_callback = function(_, fn)
    first_tick_callbacks[#first_tick_callbacks+1] = fn
end
-- clock.now only advances when opts.use_clock is set (V0.2.5 tests). Without
-- it, callbacks run in ascending delay order exactly as before.
local clock = {now=0}
cm.callback = function(_, fn, delay)
    callbacks[#callbacks+1] = {fn=fn, delay=delay or 0, due=clock.now + (delay or 0)}
    return true
end
cm.modify_faction = function(_, key)
    local data = factions[key]
    if not data then return nullq end
    local m = {is_null_interface=function() return false end, key=key}
    m.create_character_from_template = function(_, category, subtype, template, adult)
        create_calls[#create_calls+1] = {faction=key, category=category,
            subtype=subtype, template=template, adult=adult}
        event('create_character:' .. tostring(template))
        if opts.allow_create == false then return nil end
        return add_character({template=template, faction=key})
    end
    m.apply_effect_bundle = function(_, bundle, duration)
        bundle_calls[#bundle_calls+1] = {action='apply', faction=key,
            bundle=bundle, duration=duration}
        event('apply_bundle:' .. tostring(bundle))
        if opts.allow_bundle == false then return end
        data.bundles[bundle] = duration or -1
    end
    m.remove_effect_bundle = function(_, bundle)
        bundle_calls[#bundle_calls+1] = {action='remove', faction=key, bundle=bundle}
        data.bundles[bundle] = nil
    end
    m.increase_treasury = function(_, amount)
        if opts.treasury_increase_noop then return end
        data.treasury = data.treasury + amount
    end
    -- 3K reference (doc only): trigger_dilemma/trigger_incident(keys_csv, fire_immediately) -> bool.
    m.trigger_dilemma = function(_, keys, immediate)
        trigger_calls[#trigger_calls+1] = {kind='dilemma', faction=key, key=keys, immediate=immediate}
        event('dilemma:' .. tostring(keys))
        if opts.trigger_result ~= nil then return opts.trigger_result end
        return true
    end
    m.trigger_incident = function(_, keys, immediate)
        trigger_calls[#trigger_calls+1] = {kind='incident', faction=key, key=keys, immediate=immediate}
        event('incident:' .. tostring(keys))
        if opts.trigger_result ~= nil then return opts.trigger_result end
        return true
    end
    m.decrease_treasury = function(_, amount) data.treasury = data.treasury - amount end
    return strip('modify_faction', m)
end
-- Shared force spawn for both creation paths. Hypothesis switches (off by
-- default; none is engine evidence):
--   force_creation_async_delay  force appears after N seconds of clock time
--   max_units_per_general       silently reject larger lists (3K retinue cap)
--   require_deployable          silently reject undeployable characters
local function spawn_force_for(ch, faction_key, unit_list, region_key, id)
    local count = 0
    if type(unit_list) == 'string' and unit_list ~= '' then
        local _, commas = unit_list:gsub(',', ',')
        count = commas + 1
    end
    if type(opts.max_units_per_general) == 'number' and count > opts.max_units_per_general then
        event('force_rejected_unit_cap:' .. tostring(count))
        return nil
    end
    if opts.require_deployable and not ch.deployable then
        event('force_rejected_undeployable')
        return nil
    end
    local function materialise()
        local fid = next_force_id
        next_force_id = next_force_id + 1
        add_force(faction_key, fid, count, nil)
        ch.faction = faction_key
        ch.has_force = true
        ch.force = fid
        ch.retinue_force = nil
        event('force_spawned:' .. tostring(region_key))
        if id ~= nil then
            fire_event('ScriptedForceCreated', {id=function() return id end})
        end
        fire_event('MilitaryForceCreated', {
            military_force_created=function() return force_query(forces[fid]) end})
    end
    if type(opts.force_creation_async_delay) == 'number' then
        cm.callback(cm, materialise, opts.force_creation_async_delay)
        return nil
    end
    materialise()
    return nil
end

cm.modify_character = function(_, target)
    local cqi
    if type(target) == 'number' then cqi = target
    elseif type(target) == 'table' and target.cqi then
        if type(target.cqi) == 'function' then cqi = target:cqi() else cqi = target.cqi end
    end
    local ch = cqi and find_char_cqi(cqi) or nil
    if not ch then return nullq end
    local m = {is_null_interface=function() return false end, _char=ch}
    m.set_is_deployable = function(_, value)
        ch.deployable = value and true or false
        return m
    end
    m.replenish_action_points = function(_)
        ch.action_points = 3
        return m
    end
    m.assign_faction_leader = function(_)
        local data = factions[ch.faction]
        if data then data.leader_cqi = ch.cqi end
        event('assign_leader:' .. tostring(ch.template))
        return m
    end
    m.move_to_faction_and_make_recruited = function(_, faction_key)
        move_calls[#move_calls+1] = {cqi=ch.cqi, template=ch.template,
            from=ch.faction, to=faction_key}
        event('move:' .. tostring(ch.template))
        if opts.allow_move == false or not factions[faction_key] then return end
        ch.faction = faction_key
        -- Observed in V0.2.5 runtime: the moved commander leaves his old force.
        if ch.has_force then
            ch.has_force = false
            ch.force = nil
        end
        ch.deployable = false
    end
    m.default_force_orientation_angle = function(_) return 1.5 end
    -- 3K reference: MODIFY_CHARACTER:create_force(region_key, unit_list, x, y,
    -- id, starting_health_percentage_override, starting_orientation_angle).
    m.create_force = function(_, region_key, unit_list, x, y, id, health, orientation)
        force_calls[#force_calls+1] = {method='character', cqi=ch.cqi,
            faction=ch.faction, unit_list=unit_list, region_key=region_key, x=x, y=y,
            id=id, health=health, orientation=orientation}
        event('create_force:' .. tostring(region_key))
        if opts.allow_create_force == false then return end
        assert(type(region_key) == 'string' and type(unit_list) == 'string',
            'create_force expects region_key then unit_list strings')
        if not regions[region_key] or regions[region_key].owner ~= ch.faction then return end
        spawn_force_for(ch, ch.faction, unit_list, region_key, id)
    end
    return strip('modify_character', m)
end
cm.modify_model = function()
    local m = {is_null_interface=function() return false end}
    m.enable_diplomacy = function(_, a, b, components, mode)
        diplomacy_enable_calls[#diplomacy_enable_calls+1] = {a=a, b=b,
            components=components, mode=mode}
    end
    m.get_modify_military_force = function(_, force_arg)
        local fid
        if type(force_arg) == 'table' and force_arg.command_queue_index then
            fid = force_arg:command_queue_index()
        end
        if not fid or not forces[fid] then return nullq end
        local mf = {is_null_interface=function() return false end, force_id=fid}
        mf.add_existing_character_as_retinue = function(_, modify_char, flag)
            local ch = modify_char and modify_char._char
            if not ch then return end
            attach_calls[#attach_calls+1] = {force=fid, cqi=ch.cqi,
                template=ch.template, flag=flag}
            if opts.allow_attach == false then return end
            if opts.attach_fails_for == ch.template then return end
            -- Hypothesis switch: the engine accepts the call and changes nothing.
            if opts.retinue_attach_noop then return end
            if type(opts.max_retinues_per_force) == 'number'
                and #force_retinue_chars(forces[fid]) >= opts.max_retinues_per_force then
                event('attach_rejected_full:' .. tostring(ch.template))
                return
            end
            ch.retinue_force = fid
            forces[fid].members[ch.cqi] = true
            event('attach:' .. tostring(ch.template))
        end
        return strip('modify_force', mf)
    end
    m.get_modify_character = function(_, char_arg)
        local cqi
        if type(char_arg) == 'table' and char_arg.cqi then
            if type(char_arg.cqi) == 'function' then cqi = char_arg:cqi() else cqi = char_arg.cqi end
        elseif type(char_arg) == 'number' then cqi = char_arg end
        local ch = cqi and find_char_cqi(cqi) or nil
        if not ch then return nullq end
        return {is_null_interface=function() return false end, _char=ch}
    end
    m.get_modify_region = function(_, region_arg)
        local key = region_arg and region_arg:name() or nil
        if not key or not regions[key] then return nullq end
        local mr = {is_null_interface=function() return false end, region_key=key}
        mr.settlement_gifted_as_if_by_payload = function(_, recipient_modify)
            region_transfer_calls[#region_transfer_calls+1] = {region=key,
                to=recipient_modify and recipient_modify.key or nil}
            if opts.allow_region_transfer == false then return end
            local target = recipient_modify and recipient_modify.key
            if target and factions[target] then
                regions[key].owner = target
                event('transfer:' .. tostring(key))
            end
        end
        return mr
    end
    return strip('modify_model', m)
end
cm.create_force_with_existing_general = function(_, cqi, faction_key, unit_list,
        region_key, x, y, category, subtype, size)
    force_calls[#force_calls+1] = {cqi=cqi, faction=faction_key,
        unit_list=unit_list, region_key=region_key, x=x, y=y,
        category=category, subtype=subtype, size=size}
    event('create_force:' .. tostring(region_key))
    if opts.allow_create_force == false then return nil end
    -- V0.2.5 runtime evidence: the legacy wrapper returned without error and
    -- created nothing when given a bare cqi. Opt-in model of that observation.
    if opts.legacy_wrapper_noop then return nil end
    local ch = find_char_cqi(cqi)
    if not ch or not factions[faction_key] then return nil end
    if not regions[region_key] or regions[region_key].owner ~= faction_key then return nil end
    spawn_force_for(ch, faction_key, unit_list, region_key, nil)
    return nil
end
cm.saved_value_exists = function(_, key, group)
    local bucket = saved[group or false]
    return bucket ~= nil and bucket[key] ~= nil
end
cm.get_saved_value = function(_, key, group)
    local bucket = saved[group or false]
    if bucket == nil or bucket[key] == nil then
        error('saved value does not exist: ' .. tostring(key))
    end
    return bucket[key]
end
cm.set_saved_value = function(_, key, value, group)
    local g = group or false
    saved[g] = saved[g] or {}
    saved[g][key] = value
    return true
end
setmetatable(cm, {__index=function(_, key)
    error('Unexpected cm API: ' .. tostring(key))
end})

local diplomacy = {}
diplomacy.get_vassal_master = function(_, faction_key)
    local master = vassal_of[faction_key]
    if master == nil then return nil end
    return fq[master] or nil
end
diplomacy.is_at_war_with = function(_, a, b)
    return war_pairs[a .. '|' .. b] == true or war_pairs[b .. '|' .. a] == true
end
diplomacy.has_specified_diplomatic_deal = function(_, a, b, deal)
    return false
end
diplomacy.apply_automatic_deal_between_factions = function(_, primary, target, deal, silent)
    deal_calls[#deal_calls+1] = {primary=primary, target=target, deal=deal, silent=silent}
    if opts.allow_break == false then return false end
    if deal == 'data_defined_situation_vassal_declares_independence' then
        if vassal_of[primary] ~= target then return false end
        if opts.break_ignores_effect ~= true then
            vassal_of[primary] = nil
            if opts.independence_causes_war then war_pairs[primary .. '|' .. target] = true end
        end
        event('break_vassalage:' .. tostring(target))
        return true
    end
    if deal == 'data_defined_situation_military_access' then return true end
    return false
end
diplomacy.force_declare_war = function(_, primary, target, silent)
    war_calls[#war_calls+1] = {primary=primary, target=target, silent=silent}
    if opts.allow_war == false then return false end
    if primary == target then return false end
    if diplomacy:is_at_war_with(primary, target) then return false end
    if opts.war_ignores_effect ~= true then
        war_pairs[primary .. '|' .. target] = true
    end
    event('declare_war:' .. tostring(target))
    return true
end

local env = {
    cm = cm,
    diplomacy_manager = diplomacy,
    ModLog = function(message) logs[#logs+1] = message end,
    out = function(message) logs[#logs+1] = message end,
    core = {
        add_listener = function(_, name, evt, condition, callback, persistent)
            listeners[name] = {event=evt, condition=condition,
                callback=callback, persistent=persistent and true or false}
        end,
        remove_listener = function(_, name) listeners[name] = nil end,
    },
}
setmetatable(env, {__index=_G})

fire_event = function(event_name, context)
    local names = {}
    for name in pairs(listeners) do names[#names+1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local listener = listeners[name]
        if listener and listener.event == event_name then
            local ok, matched = pcall(listener.condition, context)
            if ok and matched then
                if not listener.persistent then listeners[name] = nil end
                listener.callback(context)
            end
        end
    end
end

mock.env = env
mock.diplomacy_precheck_calls = diplomacy_precheck_calls
-- Remove a documented method, as observed at runtime for
-- default_force_orientation_angle. 'diplomacy' edits the shared manager;
-- other kinds strip objects as they are built (existing factions included).
mock.drop_method = function(kind, name)
    if kind == 'diplomacy' then
        diplomacy[name] = nil
        return
    end
    dropped[kind] = dropped[kind] or {}
    dropped[kind][name] = true
    if kind == 'faction' then
        for _, q in pairs(fq) do q[name] = nil end
    end
end
mock.logs = logs
mock.listeners = listeners
mock.callbacks = callbacks
mock.first_tick_callbacks = first_tick_callbacks
mock.saved = saved
mock.deal_calls = deal_calls
mock.war_calls = war_calls
mock.bundle_calls = bundle_calls
mock.create_calls = create_calls
mock.move_calls = move_calls
mock.force_calls = force_calls
mock.attach_calls = attach_calls
mock.region_transfer_calls = region_transfer_calls
mock.diplomacy_enable_calls = diplomacy_enable_calls
mock.events = events
mock.factions = factions
mock.regions = regions
mock.forces = forces
mock.vassal_of = vassal_of
mock.war_pairs = war_pairs
mock.options = opts
mock.state = state
mock.add_faction = add_faction
mock.add_character = add_character
mock.add_force = add_force
mock.add_region = add_region
mock.get_character = function(template) return find_char_template(template) end
mock.count_template = function(template)
    local n = 0
    for _, ch in ipairs(characters) do
        if ch.template == template and not ch.dead then n = n + 1 end
    end
    return n
end
mock.template_faction = function(template)
    local ch = find_char_template(template)
    if ch and not ch.dead then return ch.faction end
end
mock.region_owner = function(key)
    return regions[key] and regions[key].owner or nil
end
mock.get_saved = function(group, key)
    local bucket = saved[group or false]
    if bucket == nil then return nil end
    return bucket[key]
end
mock.has_saved = function(group, key)
    local bucket = saved[group or false]
    return bucket ~= nil and bucket[key] ~= nil
end
mock.run_first_tick_callbacks = function()
    while #first_tick_callbacks > 0 do
        local fn = table.remove(first_tick_callbacks, 1)
        fn()
    end
end
mock.pending_callbacks = function() return #callbacks end
mock.run_next_callback = function()
    if #callbacks == 0 then error('No pending callback') end
    local key = opts.use_clock and 'due' or 'delay'
    local best = 1
    for i = 2, #callbacks do
        if callbacks[i][key] < callbacks[best][key] then best = i end
    end
    local cb = table.remove(callbacks, best)
    if opts.use_clock and cb.due > clock.now then clock.now = cb.due end
    cb.fn()
    return cb.delay
end
mock.run_all_callbacks = function()
    local guard = 0
    while #callbacks > 0 do
        guard = guard + 1
        if guard > 200 then error('Callback loop') end
        mock.run_next_callback()
    end
end
mock.now = function() return clock.now end
local function turn_context(faction_key, turn)
    local t = turn or state.turn
    return {
        query_model=function()
            return {turn_number=function() return t end}
        end,
        faction=function() return fq[faction_key] or nullq end,
    }
end
mock.fire_turn_start = function(faction_key, turn)
    fire_event('FactionTurnStart', turn_context(faction_key, turn))
end
mock.fire_turn_end = function(faction_key, turn)
    fire_event('FactionTurnEnd', turn_context(faction_key, turn))
end
mock.fire_incident = function(incident)
    fire_event('IncidentOccuredEvent',
        {incident=function() return incident end})
end
-- DilemmaChoiceMadeEvent: choice() is 0-based (base scripts test == 0 for the
-- first choice); crosscheck, if given, is what dilemma_choice_made reports.
mock.fire_dilemma_choice = function(key, index, faction_key, crosscheck)
    choice_made[key] = crosscheck
    fire_event('DilemmaChoiceMadeEvent', {
        dilemma=function() return key end,
        choice=function() return index end,
        faction=function() return fq[faction_key or state.local_faction] or nullq end,
    })
end
mock.trigger_calls = trigger_calls
mock.listener_count = function()
    local n = 0
    for _ in pairs(listeners) do n = n + 1 end
    return n
end

local HOST = '3k_main_faction_gao_gan'
local DONG = '3k_main_faction_dong_zhuo'
local YUAN = '3k_main_faction_yuan_shao'
local LU = '3k_main_faction_lu_bu'
add_faction(HOST, {human=true, leader_cqi=10, treasury=2000})
add_faction(DONG, {human=false, leader_cqi=40, treasury=5000})
add_faction(YUAN, {human=false, leader_cqi=30, treasury=5000})
add_faction(LU, {human=false, leader_cqi=1, treasury=500})
add_region('3k_main_region_taiyuan', HOST)
add_region('3k_main_region_shangdang', HOST)
add_region('3k_main_region_luoyang', DONG)
add_character({cqi=10, template='3k_main_template_historical_gao_gan_hero_metal',
               faction=HOST})
add_force(HOST, 50, 4, 10)
add_character({cqi=11, template='3k_main_template_historical_gao_minister_test',
               faction=HOST})
add_character({cqi=1, template='3k_main_template_historical_lu_bu_hero_fire',
               faction=LU})
add_character({cqi=2, template='3k_main_template_historical_gao_shun_hero_fire',
               faction=LU})
add_character({cqi=40, template='3k_main_template_historical_dong_zhuo_hero_earth',
               faction=DONG})
add_force(DONG, 60, 3, 40)
add_character({cqi=30, template='yuan_shao_test', faction=YUAN})
vassal_of[HOST] = YUAN

return mock
