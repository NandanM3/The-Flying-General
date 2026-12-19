-- Stateful mocked campaign engine for the layered V0.1 add-on tests.
-- This is NOT a game runtime. It models just the verified API shapes used by
-- src/bootstrap_mvp.lua and src/adapters/three_kingdoms_mvp.lua so guard,
-- ordering, reconciliation and persistence rules can be tested locally.
local function list(items)
    return {num_items=function() return #items end, item_at=function(_, i) return items[i+1] end}
end

local mock = {}
local factions, faction_order, fq = {}, {}, {}
local characters = {}
local next_cqi = 1
local saved = {}
local nullq = {is_null_interface=function() return true end}

local logs = {}
local listeners = {}
local callbacks = {}
local first_tick_callbacks = {}
local deal_calls = {}
local war_calls = {}
local bundle_calls = {}
local create_calls = {}
local move_calls = {}
local vassal_of = {}
local war_pairs = {}
local opts = {allow_break=true, allow_war=true}
local state = {
    campaign='3k_main_campaign_map', turn=1,
    local_faction='3k_main_faction_lu_bu', multiplayer=false,
}

local function find_by_cqi(cqi)
    for _, ch in ipairs(characters) do
        if ch.cqi == cqi then return ch end
    end
end

local function char_query(ch)
    local q = {}
    q.cqi = function() return ch.cqi end
    q.is_null_interface = function() return false end
    q.is_dead = function() return ch.dead and true or false end
    q.generation_template_key = function() return ch.template end
    q.faction = function() return fq[ch.faction] or nullq end
    q.has_military_force = function() return ch.has_force and true or false end
    q.military_force = function()
        if not ch.has_force then return nullq end
        return {
            is_null_interface=function() return false end,
            command_queue_index=function() return ch.force or 0 end,
        }
    end
    q.is_faction_leader = function()
        local data = factions[ch.faction]
        return data ~= nil and data.leader_cqi == ch.cqi
    end
    return q
end

local function add_faction(key, data)
    data = data or {}
    data.key = key
    data.dead = data.dead or false
    data.human = data.human or false
    data.regions = data.regions or 0
    data.forces = data.forces or 0
    data.bundles = data.bundles or {}
    factions[key] = data
    faction_order[#faction_order+1] = key
    local q = {}
    q.name = function() return key end
    q.is_null_interface = function() return false end
    q.is_dead = function() return data.dead and true or false end
    q.is_human = function() return data.human and true or false end
    q.region_list = function() return {num_items=function() return data.regions end} end
    q.military_force_list = function() return {num_items=function() return data.forces end} end
    q.character_list = function()
        local items = {}
        for _, ch in ipairs(characters) do
            if ch.faction == key then items[#items+1] = char_query(ch) end
        end
        return list(items)
    end
    q.has_effect_bundle = function(_, bundle) return data.bundles[bundle] ~= nil end
    q.faction_leader = function()
        if data.leader_cqi == nil then return nullq end
        local ch = find_by_cqi(data.leader_cqi)
        if not ch or ch.faction ~= key then return nullq end
        return char_query(ch)
    end
    fq[key] = q
end

local function opt(t, key, default)
    if type(t) ~= 'table' and type(t) ~= 'userdata' then return default end
    local ok, value = pcall(function() return t[key] end)
    if ok and value ~= nil then return value end
    return default
end

local function add_character(spec)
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
        force=opt(spec, 'force'), deployable=false,
    }
    characters[#characters+1] = ch
    return cqi
end

local model = {}
model.campaign_name = function() return state.campaign end
model.world = function()
    return {
        faction_list=function()
            local items = {}
            for _, key in ipairs(faction_order) do items[#items+1] = fq[key] end
            return list(items)
        end,
    }
end
model.character_for_template = function(_, template)
    for _, ch in ipairs(characters) do
        if ch.template == template then return char_query(ch) end
    end
    return nullq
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
cm.callback = function(_, fn, delay)
    callbacks[#callbacks+1] = {fn=fn, delay=delay}
    return true
end
cm.modify_faction = function(_, key)
    local data = factions[key]
    if not data then return nullq end
    local m = {is_null_interface=function() return false end}
    m.create_character_from_template = function(_, category, subtype, template, adult)
        create_calls[#create_calls+1] = {
            faction=key, category=category, subtype=subtype,
            template=template, adult=adult,
        }
        if opts.allow_create == false then return nil end
        return add_character({template=template, faction=key})
    end
    m.apply_effect_bundle = function(_, bundle, duration)
        bundle_calls[#bundle_calls+1] = {
            action='apply', faction=key, bundle=bundle, duration=duration,
        }
        if opts.allow_bundle == false then return end
        data.bundles[bundle] = duration or -1
    end
    m.remove_effect_bundle = function(_, bundle)
        bundle_calls[#bundle_calls+1] = {
            action='remove', faction=key, bundle=bundle,
        }
        data.bundles[bundle] = nil
    end
    return m
end
cm.modify_character = function(_, target)
    local cqi
    if type(target) == 'number' then cqi = target
    elseif type(target) == 'table' and target.cqi then cqi = target:cqi()
    end
    local ch = cqi and find_by_cqi(cqi) or nil
    if not ch then return nullq end
    local m = {}
    m.is_null_interface = function() return false end
    m.set_is_deployable = function(_, value)
        if opts.allow_move == false then return m end
        ch.deployable = value and true or false
        return m
    end
    m.move_to_faction_and_make_recruited = function(_, faction_key)
        move_calls[#move_calls+1] = {
            cqi=ch.cqi, template=ch.template, from=ch.faction, to=faction_key,
        }
        if opts.allow_move == false or not factions[faction_key] then return end
        ch.faction = faction_key
    end
    return m
end
cm.saved_value_exists = function(_, key, group)
    local bucket = saved[group or false]
    return bucket ~= nil and bucket[key] ~= nil
end
cm.get_saved_value = function(_, key, group)
    local bucket = saved[group or false]
    if bucket == nil or bucket[key] == nil then
        error('saved value does not exist: '..tostring(key))
    end
    return bucket[key]
end
cm.set_saved_value = function(_, key, value, group)
    local g = group or false
    saved[g] = saved[g] or {}
    saved[g][key] = value
    return true
end
setmetatable(cm, {__index=function(_, key) error('Unexpected cm API: '..tostring(key)) end})

local diplomacy = {}
diplomacy.get_vassal_master = function(_, faction_key)
    local master = vassal_of[faction_key]
    if master == nil then return nil end
    return fq[master] or nil
end
diplomacy.is_at_war_with = function(_, a, b)
    return war_pairs[a..'|'..b] == true or war_pairs[b..'|'..a] == true
end
diplomacy.apply_automatic_deal_between_factions = function(_, primary, target, deal, silent)
    deal_calls[#deal_calls+1] = {
        primary=primary, target=target, deal=deal, silent=silent,
    }
    if opts.allow_break == false then return false end
    if deal ~= 'data_defined_situation_vassal_declares_independence' then return false end
    if vassal_of[primary] ~= target then return false end
    if opts.break_ignores_effect ~= true then vassal_of[primary] = nil end
    return true
end
diplomacy.force_declare_war = function(_, primary, target, silent)
    war_calls[#war_calls+1] = {primary=primary, target=target, silent=silent}
    if opts.allow_war == false then return false end
    if primary == target then return false end
    if diplomacy:is_at_war_with(primary, target) then return false end
    if opts.war_ignores_effect ~= true then
        war_pairs[primary..'|'..target] = true
    end
    return true
end

local env = {
    cm = cm,
    diplomacy_manager = diplomacy,
    ModLog = function(message) logs[#logs+1] = message end,
    out = function(message) logs[#logs+1] = message end,
    core = {
        add_listener = function(_, name, event, condition, callback, persistent)
            listeners[name] = {
                event=event, condition=condition, callback=callback,
                persistent=persistent and true or false,
            }
        end,
    },
}
setmetatable(env, {__index=_G})

local function fire_event(event, context)
    local names = {}
    for name in pairs(listeners) do names[#names+1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local listener = listeners[name]
        if listener and listener.event == event then
            local ok, matched = pcall(listener.condition, context)
            if ok and matched then
                if not listener.persistent then listeners[name] = nil end
                listener.callback(context)
            end
        end
    end
end

mock.env = env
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
mock.factions = factions
mock.vassal_of = vassal_of
mock.war_pairs = war_pairs
mock.options = opts
mock.state = state

mock.add_faction = add_faction
mock.add_character = add_character
mock.set_regions = function(key, regions) factions[key].regions = regions end
mock.set_dead = function(cqi, dead)
    local ch = find_by_cqi(cqi)
    if ch then ch.dead = dead and true or false end
end
mock.set_dead_by_template = function(template, dead)
    for _, ch in ipairs(characters) do
        if ch.template == template then ch.dead = dead and true or false end
    end
end
mock.set_template_force = function(template, has_force, force)
    for _, ch in ipairs(characters) do
        if ch.template == template then
            ch.has_force = has_force and true or false
            ch.force = force
        end
    end
end
mock.move_template = function(template, faction_key)
    for _, ch in ipairs(characters) do
        if ch.template == template then ch.faction = faction_key end
    end
end
mock.count_template = function(template)
    local n = 0
    for _, ch in ipairs(characters) do
        if ch.template == template and not ch.dead then n = n + 1 end
    end
    return n
end
mock.template_faction = function(template)
    for _, ch in ipairs(characters) do
        if ch.template == template and not ch.dead then return ch.faction end
    end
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
    local cb = table.remove(callbacks, 1)
    if not cb then error('No pending callback') end
    cb.fn()
    return cb.delay
end
mock.run_all_callbacks = function()
    local guard = 0
    while #callbacks > 0 do
        guard = guard + 1
        if guard > 100 then error('Callback loop') end
        mock.run_next_callback()
    end
end
mock.fire_turn_start = function(faction_key, turn)
    local t = turn or state.turn
    local context = {
        query_model=function()
            return {turn_number=function() return t end}
        end,
        faction=function() return fq[faction_key] or nullq end,
    }
    fire_event('FactionTurnStart', context)
end
mock.fire_turn_end = function(faction_key, turn)
    local t = turn or state.turn
    local context = {
        query_model=function()
            return {turn_number=function() return t end}
        end,
        faction=function() return fq[faction_key] or nullq end,
    }
    fire_event('FactionTurnEnd', context)
end
mock.fire_incident = function(incident)
    local context = {incident=function() return incident end}
    fire_event('IncidentOccuredEvent', context)
end
mock.listener_count = function()
    local n = 0
    for _ in pairs(listeners) do n = n + 1 end
    return n
end

-- Default state models the world after 190E's turn-1 Lu Bu initialization:
-- Lu Bu is leader with no settlements, Gao Shun commands the army, and Lu Bu
-- is Dong Zhuo's vassal at peace. Diaochan is not yet present.
add_faction('3k_main_faction_lu_bu', {human=true, regions=0, forces=1, leader_cqi=1})
add_faction('3k_main_faction_dong_zhuo', {human=false, regions=5, forces=3, leader_cqi=3})
add_character({cqi=1, template='3k_main_template_historical_lu_bu_hero_fire',
               faction='3k_main_faction_lu_bu', has_force=false})
add_character({cqi=2, template='3k_main_template_historical_gao_shun_hero_fire',
               faction='3k_main_faction_lu_bu', has_force=true, force=8})
add_character({cqi=3, template='3k_main_template_historical_dong_zhuo_hero_earth',
               faction='3k_main_faction_dong_zhuo', has_force=true, force=9})
vassal_of['3k_main_faction_lu_bu'] = '3k_main_faction_dong_zhuo'

return mock
