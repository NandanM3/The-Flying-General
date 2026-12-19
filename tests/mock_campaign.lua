-- Minimal query-only engine stand-in. Any attempt to mutate the model fails.
local function list(items)
    return {num_items=function() return #items end, item_at=function(_, i) return items[i+1] end}
end
local factions, by_key, callbacks, listeners, logs = {}, {}, {}, {}, {}
local null = {is_null_interface=function() return true end}
local force = {is_null_interface=function() return false end, command_queue_index=function() return 8 end}
local templates = {
    '3k_main_template_historical_lu_bu_hero_fire',
    '3k_main_template_historical_lady_diao_chan_hero_water',
    '3k_main_template_historical_zhang_liao_hero_metal',
}
local function make_faction(key, human)
    local chars = {}
    local f = {
        name=function() return key end, is_null_interface=function() return false end,
        is_dead=function() return false end, is_human=function() return human end,
        region_list=function() return list({}) end,
        military_force_list=function() return list(human and {force} or {}) end,
        character_list=function() return list(chars) end,
        has_effect_bundle=function() return false end,
        faction_leader=function() return chars[1] or null end,
    }
    by_key[key] = f
    factions[#factions+1] = f
    return f, chars
end
local player, chars = make_faction('3k_main_faction_lu_bu', true)
local enemy, enemy_chars = make_faction('3k_main_faction_dong_zhuo', false)
local function make_char(id, template, faction)
    return {
        cqi=function() return id end, is_null_interface=function() return false end,
        is_dead=function() return false end, generation_template_key=function() return template end,
        faction=function() return faction end, has_military_force=function() return true end,
        military_force=function() return force end,
    }
end
for i, key in ipairs(templates) do chars[i] = make_char(i, key, player) end
local model = {
    campaign_name=function() return '3k_main_campaign_map' end,
    world=function() return {faction_list=function() return list(factions) end} end,
}
local cm = {
    query_model=function() return model end,
    query_faction=function(_, key) return by_key[key] or null end,
    turn_number=function() return 1 end,
    is_multiplayer=function() return false end,
    get_local_faction=function() return '3k_main_faction_lu_bu' end,
    add_first_tick_callback=function(_, callback) callbacks[#callbacks+1] = callback end,
    callback=function(_, callback) callback() end,
}
setmetatable(cm, {__index=function(_, key) error('Unexpected cm API: '..key) end})
local env = {
    cm=cm,
    core={add_listener=function(_, name, event, condition, callback, persistent)
        assert(not listeners[name], 'duplicate listener')
        listeners[name]={event=event, condition=condition, callback=callback, persistent=persistent}
    end},
    diplomacy_manager={is_at_war_with=function() return true end},
    ModLog=function(message) logs[#logs+1]=message end,
}
setmetatable(env, {__index=_G})
return {
    env=env, callbacks=callbacks, listeners=listeners, logs=logs,
    duplicate=function() enemy_chars[#enemy_chars+1]=make_char(22,templates[2],enemy) end,
    fire=function(event)
        for name, listener in pairs(listeners) do
            local context={faction=function() return player end}
            if listener.event == event and listener.condition(context) then
                listener.callback(context)
                if not listener.persistent then listeners[name]=nil end
            end
        end
    end,
}
