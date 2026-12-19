-- Compiled after local module declarations by the build tool.
-- No campaign mutations, saved-state writes, extra IO or listener removal.
local env = getfenv(1)
local config = fgll_config
local adapter = fgll_probe_adapter(env)
local emitted = {}

local function log(message)
    if type(env.ModLog) == 'function' then
        env.ModLog('[FGLL PROBE] ' .. message)
    elseif type(env.out) == 'function' then
        env.out('[FGLL PROBE] ' .. message)
    end
end

local function report(phase)
    if emitted[phase] then return end
    emitted[phase] = true
    local snapshot = adapter.capture(config)
    local assessment = fgll_landless_start.evaluate(config, snapshot)
    log('BEGIN phase=' .. phase .. ' turn=' .. tostring(snapshot.turn)
        .. ' player=' .. tostring(snapshot.local_faction)
        .. ' campaign=' .. tostring(snapshot.campaign))
    if snapshot.target then
        log('target exists=' .. tostring(snapshot.target.exists)
            .. ' regions=' .. tostring(snapshot.target.regions)
            .. ' armies=' .. tostring(snapshot.target.forces)
            .. ' regionless_bundle=' .. tostring(snapshot.target.regionless_bundle))
    end
    for _, spec in ipairs(config.characters) do
        local matches = snapshot.characters[spec.template] or {}
        log('character role=' .. spec.role .. ' count=' .. tostring(#matches))
        for _, ch in ipairs(matches) do
            log('  cqi=' .. tostring(ch.cqi) .. ' faction=' .. ch.faction
                .. ' army=' .. tostring(ch.force))
        end
    end
    for _, reason in ipairs(assessment.blockers) do log('BLOCKER ' .. reason) end
    log('END opening_conditions_met=' .. tostring(assessment.ready)
        .. ' gameplay_compatibility=UNTESTED')
end

env.cm:add_first_tick_callback(function()
    if env.cm:query_model():campaign_name() ~= config.campaign or env.cm:is_multiplayer() then return end
    report('first_tick')
    env.core:add_listener(config.namespace .. '_probe_first_player_turn', 'FactionTurnStart',
        function(context) return context:faction():is_human() end,
        function()
            -- Observe after the mod's delayed first-turn initialization.
            env.cm:callback(function() report('after_player_turn_start') end, 2)
        end, false)
    env.core:add_listener(config.namespace .. '_probe_first_player_turn_end', 'FactionTurnEnd',
        function(context) return context:faction():is_human() end,
        function() report('player_turn_end') end, false)
end)
