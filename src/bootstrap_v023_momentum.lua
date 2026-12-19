-- V0.2.3 original Momentum system. Underlying Lua state and benefits only;
-- custom UI is not fabricated. Rewards are bounded and event-deduplicated.
local env = getfenv(1)
local config = fgll_config
local mvp = config.mvp
local spec = mvp.momentum

if spec then
    local mvp_adapter = fgll_mvp_adapter(env)
    local momentum_adapter = fgll_momentum_adapter(env)

    local function log(message)
        local line = '[FGLL 190 V023 MOMENTUM] ' .. tostring(message)
        if type(env.ModLog) == 'function' then
            local ok = pcall(env.ModLog, line)
            if ok then return end
        end
        if type(env.out) == 'function' then pcall(env.out, line) end
    end

    local function load_state()
        local info = momentum_adapter.load_state(config)
        if info.error then return nil end
        if not info.exists then
            return {value=spec.minimum, applied_events={}, last_change_turn=0}
        end
        if type(info.raw) ~= 'string' then return nil end
        local value, turn, events = info.raw:match('^value=(%d+);turn=(%d+);events=(.*)$')
        value, turn = tonumber(value), tonumber(turn)
        if not value or value < spec.minimum or value > spec.maximum or not turn then return nil end
        local ledger = {}
        if events ~= '' then
            for id in events:gmatch('[^,]+') do ledger[#ledger+1] = id end
        end
        return {value=value, applied_events=ledger, last_change_turn=turn}
    end

    local function save_state(state)
        local ids = {}
        for i=1,#state.applied_events do
            ids[i] = tostring(state.applied_events[i])
        end
        local raw = 'value=' .. tostring(state.value)
            .. ';turn=' .. tostring(state.last_change_turn or 0)
            .. ';events=' .. table.concat(ids, ',')
        momentum_adapter.save_state(config, raw)
    end

    local function apply_change(delta, event_id, turn)
        local state = load_state()
        if not state then
            log('BLOCKER corrupt_momentum_state')
            return
        end
        local result = fgll_momentum.plan_change(spec, state, delta, event_id, turn)
        if not result.ready then
            log('BLOCKER momentum_change=' .. table.concat(result.blockers, ','))
            return
        end
        if result.action == 'duplicate_noop' then
            log('NOOP duplicate=' .. tostring(event_id))
            return
        end
        save_state(result.state)
        log('CHANGE event=' .. tostring(event_id) .. ' value=' .. tostring(result.state.value)
            .. ' band=' .. tostring(result.new_band))
        if result.new_band == 'renowned' then
            local paid, detail = momentum_adapter.grant_treasury(config, 250)
            log('BENEFIT renowned treasury_ok=' .. tostring(paid) .. ' result=' .. tostring(detail))
            momentum_adapter.replenish_leader(config)
        elseif result.new_band == 'legendary' then
            local paid, detail = momentum_adapter.grant_treasury(config, 500)
            log('BENEFIT legendary treasury_ok=' .. tostring(paid) .. ' result=' .. tostring(detail))
            momentum_adapter.replenish_leader(config)
        end
    end

    env.cm:add_first_tick_callback(function()
        local session = mvp_adapter.session(config)
        if not session or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            return
        end

        core:add_listener(
            'fgll_v023_momentum_battle',
            'CampaignBattleLoggedEvent',
            true,
            function(context)
                env.cm:callback(function()
                    local turn = env.cm:turn_number()
                    local entry = context:log_entry()
                    local won = false
                    local defeated_generals = 0
                    local winning = entry:winning_factions()
                    for i=0, winning:num_items()-1 do
                        if winning:item_at(i):name() == config.faction then won=true end
                    end
                    local losing = entry:losing_factions()
                    local lost = false
                    for i=0, losing:num_items()-1 do
                        if losing:item_at(i):name() == config.faction then lost=true end
                    end
                    if won then
                        local losing_chars = entry:losing_characters()
                        defeated_generals = losing_chars:num_items()
                        apply_change(4 + defeated_generals,
                            'battle:' .. tostring(turn) .. ':win:' .. tostring(defeated_generals), turn)
                    elseif lost then
                        apply_change(-5, 'battle:' .. tostring(turn) .. ':defeat', turn)
                    end
                end, 0.1)
            end,
            false
        )

        core:add_listener(
            'fgll_v023_momentum_turn',
            'FactionTurnStart',
            function(context)
                return context:faction():name() == config.faction
                    and context:faction():is_human()
            end,
            function()
                env.cm:callback(function()
                    local turn = env.cm:turn_number()
                    local raids = momentum_adapter.raid_count(config) or 0
                    if raids > 0 then
                        apply_change(math.min(3, raids), 'raid:' .. tostring(turn), turn)
                    end
                    local state = load_state()
                    if state then
                        local result = fgll_momentum.plan_inactivity(spec, state, turn)
                        if result.ready and result.action ~= 'none'
                            and result.action ~= 'duplicate_noop' then
                            save_state(result.state)
                            log('INACTIVITY value=' .. tostring(result.state.value))
                        end
                    end
                end, 0.5)
            end,
            false
        )
    end)
end
