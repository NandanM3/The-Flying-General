-- V0.2.2 mercenary/patronage experiment. Reuses pure contract/patronage rules
-- and enables native 190E mercenary treaty components only; no UI/DB/assets invented.
local env = getfenv(1)
local config = fgll_config
local mvp = config.mvp
local merc = mvp.mercenary

if merc then
    local mvp_adapter = fgll_mvp_adapter(env)
    local merc_adapter = fgll_mercenary_adapter(env)

    local function log(message)
        local line = '[FGLL 190 V022 MERC] ' .. tostring(message)
        if type(env.ModLog) == 'function' then
            local ok = pcall(env.ModLog, line)
            if ok then return end
        end
        if type(env.out) == 'function' then pcall(env.out, line) end
    end

    local function initialize_mercenary()
        local session = mvp_adapter.session(config)
        if not session or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            log('SKIP wrong_session_or_turn')
            return
        end
        local enabled, detail = merc_adapter.enable_native_contract_diplomacy(config)
        log('STEP diplomacy_components ok=' .. tostring(enabled)
            .. ' result=' .. tostring(detail))
        if not enabled then log('BLOCKER native_contracts_not_available'); return end

        local offers = {}
        for _, employer in ipairs(merc.employers) do
            local status = merc_adapter.query_employer(config, employer)
            if status.error then
                log('EMPLOYER query_error=' .. tostring(employer)
                    .. ' detail=' .. tostring(status.error))
            elseif status.alive and not status.at_war then
                offers[#offers + 1] = employer
                log('OFFER employer=' .. tostring(employer)
                    .. ' military_access=' .. tostring(status.military_access)
                    .. ' human=' .. tostring(status.human))
            end
        end

        env.cm:set_saved_value(merc.state_key, table.concat(offers, ','), merc.state_group)
        log('END offers=' .. tostring(table.concat(offers, ',')))
    end

    env.cm:add_first_tick_callback(function()
        local session = mvp_adapter.session(config)
        if not session or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            return
        end
        core:add_listener(
            'fgll_v022_mercenary_turn_start',
            'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() == 1
                    and context:faction():name() == config.faction
                    and context:faction():is_human()
            end,
            function()
                env.cm:callback(initialize_mercenary, mvp.timing.mercenary_delay or 0.8)
            end,
            false
        )
    end)
end
