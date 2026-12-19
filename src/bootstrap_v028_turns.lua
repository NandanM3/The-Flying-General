-- V0.2.8 turn loop: employment, payments, prompts, status, story, Diaochan
-- retention and the economy breakdown. Loaded after bootstrap_v028_opening.lua.
--
-- Every host turn (turn 1 runs right after the opening):
--   1 load employment state (corrupt or future version => no payment, no prompt)
--   2 Diaochan retention (only if she joined us; only back from Dong Zhuo)
--   3 open the employment board once the host has no vassal master
--   4 employer facts -> contract reconcile + due payments; the new state is
--     SAVED BEFORE any treasury change, so a reload cannot pay twice
--   5 at most one dilemma (offer, rival bid or contract review)
--   6 status bundle, ECONOMY line, COURT lines (configured turns), STATUS line
-- Dilemma answers arrive through DilemmaChoiceMadeEvent and are applied once
-- against the saved pending prompt. Story incidents are presentation only.
-- Without packed records (fgll_records.packed=false) nothing is shown to the
-- player: prompts and story beats are logged as 'would' lines; support still pays.
do
    local env = getfenv(1)
    local config = fgll_config
    local mvp = config.mvp
    local E = fgll_employment
    local beats = fgll_story_beats
    local records = mvp.records
    local emp = mvp.employment
    local opening_group = mvp.opening.state_group
    local session_adapter = fgll_mvp_adapter(env)
    local adapter = fgll_employment_adapter(env)
    local log = fgll_v028_shared.log
    local spec_for = fgll_v028_shared.spec_for
    local diagnostics = mvp.diagnostics or {}
    local timing = mvp.timing or {}
    local busy = false

    local employer_by_offer_key, id_by_employer, status_keys = {}, {}, {records.status_unemployed}
    for _, spec in ipairs(emp.employers) do
        employer_by_offer_key[records.offer_prefix .. spec.id] = spec.key
        id_by_employer[spec.key] = spec.id
        status_keys[#status_keys + 1] = records.status_prefix .. spec.id
    end

    local config_problems = E.validate_config(emp)

    -- ------------------------------------------------------------ state io
    local function load_state()
        local cm = env.cm
        if not cm:saved_value_exists(emp.state_key, emp.state_group) then return E.new_state() end
        return E.decode(cm:get_saved_value(emp.state_key, emp.state_group))
    end

    local function save_state(state)
        local raw = E.encode(state)
        env.cm:set_saved_value(emp.state_key, raw, emp.state_group)
        -- Read back: a payment only follows a confirmed write.
        local back = env.cm:get_saved_value(emp.state_key, emp.state_group)
        if back ~= raw then error('state_write_not_confirmed', 0) end
    end

    local function load_story()
        if not env.cm:saved_value_exists('story', emp.state_group) then return beats.new_state() end
        return beats.decode(env.cm:get_saved_value('story', emp.state_group))
    end

    local function save_story(state)
        env.cm:set_saved_value('story', beats.encode(state), emp.state_group)
    end

    -- ------------------------------------------------------------ helpers
    local function host_independent()
        local ok, master = pcall(function() return env.diplomacy_manager:get_vassal_master(config.faction) end)
        if not ok then return false, 'vassal_query_error' end
        if master == nil then return true end
        local ok_name, name = pcall(function() return master:name() end)
        return false, ok_name and tostring(name) or 'unknown'
    end

    local function diaochan_present()
        local spec = spec_for('companion')
        if not spec then return false end
        local snapshot = session_adapter.snapshot(config)
        if snapshot.error then return false end
        local living = snapshot.characters[spec.template].living
        return #living == 1 and living[1].faction == config.faction
    end

    -- Story incidents: presentation only, once-only flags, never payments.
    local function story(event, facts)
        local state, err = load_story()
        if not state then
            log('STORY skipped state_error=' .. tostring(err))
            return
        end
        local beat = beats.beat(records, event.employer and id_by_employer[event.employer], state, event, facts)
        if not beat then return end
        if not fgll_records.packed then
            log('STORY would_fire key=' .. beat.key .. ' detail=records_not_packed')
        else
            local ok, detail = adapter.trigger_incident(config, beat.key)
            log('STORY key=' .. beat.key .. ' launched=' .. tostring(ok) .. ' detail=' .. tostring(detail))
        end
        -- Flag even when the launch failed: a story beat is never retried into a loop.
        if beat.flag then save_story(beats.mark(state, beat.flag)) end
    end

    local function sync_status(state)
        if not fgll_records.packed then return end
        local desired = records.status_unemployed
        if state.contract then desired = records.status_prefix .. id_by_employer[state.contract.employer] end
        local ok, detail = adapter.sync_status(config, desired, status_keys)
        if detail ~= 'unchanged' then
            log('STATUS_BUNDLE ok=' .. tostring(ok) .. ' detail=' .. tostring(detail))
        end
    end

    local function retain_diaochan(reason)
        local spec = spec_for('companion')
        local cm = env.cm
        if not spec or not cm:saved_value_exists('diaochan', opening_group)
            or cm:get_saved_value('diaochan', opening_group) ~= 'joined' then
            return
        end
        local snapshot = session_adapter.snapshot(config)
        if snapshot.error then
            log('DIAOCHAN check_error=' .. tostring(snapshot.error) .. ' reason=' .. reason)
            return
        end
        local entry = snapshot.characters[spec.template]
        local living = entry.living
        if #living == 0 then
            if entry.template_exists and entry.template_dead then
                cm:set_saved_value('diaochan', 'lost', opening_group)
                log('DIAOCHAN dead no_resurrection reason=' .. reason)
            else
                log('DIAOCHAN missing reason=' .. reason)
            end
            return
        end
        if #living > 1 then
            log('BLOCKER diaochan_duplicate matches=' .. tostring(#living) .. ' reason=' .. reason)
            return
        end
        local where = living[1].faction
        if where == config.faction then
            if reason == 'incident' then log('DIAOCHAN retained already_in_faction reason=incident') end
            return
        end
        local allowed = false
        for _, key in ipairs(mvp.diaochan.retain_from_factions or {}) do
            if key == where then allowed = true end
        end
        if not allowed then
            log('DIAOCHAN elsewhere faction=' .. tostring(where) .. ' not_moved reason=' .. reason)
            return
        end
        local ok, detail = session_adapter.move_character(config, spec.template)
        local verified = diaochan_present()
        log('DIAOCHAN returned from=' .. tostring(where) .. ' ok=' .. tostring(ok and verified)
            .. ' detail=' .. tostring(detail) .. ';verified=' .. tostring(verified) .. ' reason=' .. reason)
    end

    local function economy_line(turn, start_treasury, paid)
        local every_until = diagnostics.economy_every_turn_until or 30
        local every_n = diagnostics.economy_every_n_turns or 5
        if turn > every_until and turn % every_n ~= 0 then return end
        local cm = env.cm
        local previous, game_net = nil, 'nil'
        if cm:saved_value_exists('economy', emp.state_group) then
            local raw = cm:get_saved_value('economy', emp.state_group)
            local prev_turn, prev_after = tostring(raw):match('^(%-?%d+):(%-?%d+)$')
            if prev_turn and tonumber(prev_turn) < turn and type(start_treasury) == 'number' then
                previous = tonumber(prev_after)
                game_net = tostring(start_treasury - previous) .. ':since_turn_' .. prev_turn
            end
        end
        local e = adapter.economy(config)
        if e.error then log('ECONOMY turn=' .. tostring(turn) .. ' error=' .. tostring(e.error)); return end
        log('ECONOMY turn=' .. tostring(turn)
            .. ' treasury_start=' .. tostring(start_treasury)
            .. ' game_net=' .. game_net
            .. ' paid_stipend=' .. tostring(paid.stipend) .. ' paid_support=' .. tostring(paid.support)
            .. ' treasury_now=' .. tostring(e.treasury)
            .. ' projected_net_income=' .. tostring(e.projected_net_income)
            .. ' losing_money=' .. tostring(e.losing_money)
            .. ' force_upkeep=' .. tostring(e.force_upkeep)
            .. ' forces=' .. tostring(e.forces) .. ' regions=' .. tostring(e.regions)
            .. ' characters=' .. tostring(e.characters)
            .. ' deployed=' .. tostring(e.deployed) .. ' undeployed=' .. tostring(e.undeployed))
        if type(e.treasury) == 'number' then
            cm:set_saved_value('economy', tostring(turn) .. ':' .. tostring(e.treasury), emp.state_group)
        end
    end

    local function court_lines(turn)
        local wanted = false
        for _, t in ipairs(diagnostics.court_turns or {}) do if t == turn then wanted = true end end
        if not wanted then return end
        local protected = {}
        for _, spec in ipairs(mvp.characters) do
            if spec.protected then protected[spec.template] = true end
        end
        for _, line in ipairs(adapter.court_lines(config, protected, diagnostics.max_court_lines or 30)) do
            log('COURT turn=' .. tostring(turn) .. ' ' .. line)
        end
    end

    -- ------------------------------------------------------------ turn
    local function run_turn(turn, reason, extra)
        if busy then log('SKIP turn=' .. tostring(turn) .. ' busy'); return end
        busy = true
        local ok, err = pcall(function()
            if #config_problems > 0 then
                log('BLOCKER employment_config ' .. table.concat(config_problems, ','))
                return
            end
            local state, state_err = load_state()
            if not state then
                log('BLOCKER employment_state ' .. tostring(state_err) .. ' no_payments no_prompts')
                return
            end
            local start_treasury = adapter.treasury(config)
            retain_diaochan('turn')
            if extra and extra.diaochan_joined then story({kind = 'diaochan_joined'}) end

            if not state.board_open then
                local independent, master = host_independent()
                if independent then
                    local opened
                    state, opened = E.open_board(state)
                    save_state(state)
                    log('BOARD opened turn=' .. tostring(turn))
                    story({kind = 'board_opened'})
                else
                    log('BOARD closed vassal_master=' .. tostring(master))
                end
            end

            local facts = adapter.employer_facts(config, emp.employers)
            local plan = E.plan_turn(emp, state, facts, turn)
            if plan.blocker then log('BLOCKER plan_turn ' .. plan.blocker); return end
            save_state(plan.state)
            state = plan.state
            for _, note in ipairs(plan.notes) do log('NOTE ' .. note) end
            for _, event in ipairs(plan.events) do
                log('CONTRACT ended employer=' .. tostring(event.employer) .. ' id=' .. tostring(event.id)
                    .. ' reason=' .. tostring(event.reason) .. ' turn=' .. tostring(turn))
                story(event)
            end
            local paid = {stipend = 0, support = 0}
            for _, intent in ipairs(plan.intents) do
                local pay_ok, detail = adapter.pay(config, intent.amount)
                log('PAY kind=' .. intent.kind .. ' amount=' .. tostring(intent.amount) .. ' id=' .. intent.id
                    .. ' ok=' .. tostring(pay_ok) .. ' detail=' .. tostring(detail))
                if pay_ok then
                    paid[intent.kind] = paid[intent.kind] + intent.amount
                    if intent.kind == 'stipend' then
                        story({kind = 'stipend_paid', contract = intent.id:match('^(c%d+)'),
                               first_of_contract = intent.first_of_contract, employer = intent.employer})
                    end
                end
            end

            local prompt = E.plan_prompt(emp, state, facts, turn)
            if prompt.action ~= 'none' then
                local key = prompt.action == 'review' and records.review
                    or (records.offer_prefix .. id_by_employer[prompt.employer])
                local label = 'PROMPT kind=' .. prompt.action .. ' employer=' .. tostring(prompt.employer)
                    .. ' rival=' .. tostring(prompt.rival == true) .. ' key=' .. key
                if fgll_records.packed then
                    state = E.mark_prompt(state, prompt, turn)
                    save_state(state)
                    local launched, detail = adapter.trigger_dilemma(config, key)
                    log(label .. ' launched=' .. tostring(launched) .. ' detail=' .. tostring(detail))
                    if not launched then
                        state = E.clear_prompt(state)
                        save_state(state)
                    end
                else
                    log(label .. ' launched=false detail=would_offer:records_not_packed')
                end
            else
                local why = prompt.reason
                if prompt.reasons then
                    local parts = {}
                    for _, spec in ipairs(emp.employers) do
                        if prompt.reasons[spec.key] then parts[#parts + 1] = spec.id .. ':' .. prompt.reasons[spec.key] end
                    end
                    why = why .. ':' .. table.concat(parts, ',')
                end
                log('PROMPT none reason=' .. tostring(why))
            end

            sync_status(state)
            economy_line(turn, start_treasury, paid)
            court_lines(turn)
            log('STATUS turn=' .. tostring(turn) .. ' reason=' .. reason .. ' ' .. E.status_line(state, turn))
        end)
        busy = false
        if not ok then log('BLOCKER turn=' .. tostring(turn) .. ' ' .. tostring(err)) end
    end

    -- ------------------------------------------------------------ choices
    local function run_choice(key, index, faction)
        local ok, err = pcall(function()
            -- context:choice() is 0-based (base scripts compare it with 0 for the
            -- first choice); it is authoritative. dilemma_choice_made (a number in
            -- base usage) is logged as a diagnostic and used only when the index is
            -- unmapped: it may still hold an earlier answer to the same key.
            local mapped = emp.choice_index[index]
            local cross = adapter.choice_crosscheck(config, faction, key)
            local cross_choice = nil
            if type(cross) == 'number' then
                cross_choice = emp.choice_index[cross]
            elseif cross == 'FIRST' or cross == 'SECOND' then
                cross_choice = cross
            end
            log('CHOICE key=' .. tostring(key) .. ' index=' .. tostring(index) .. ' mapped=' .. tostring(mapped)
                .. ' crosscheck=' .. tostring(cross))
            local choice = mapped
            if mapped == nil then
                choice = cross_choice
            elseif cross_choice ~= nil and cross_choice ~= mapped then
                log('NOTE choice_crosscheck_differs key=' .. tostring(key) .. ' using=index')
            end
            if choice == nil then log('BLOCKER choice_unmapped key=' .. tostring(key) .. ' no_action'); return end
            local state, state_err = load_state()
            if not state then log('BLOCKER employment_state ' .. tostring(state_err)); return end
            local kind, employer
            if key == records.review then
                kind = 'review'
                employer = state.pending and state.pending.employer
            else
                kind = 'offer'
                employer = employer_by_offer_key[key]
            end
            local turn = env.cm:turn_number()
            local result = E.apply_choice(emp, state, kind, employer, choice, turn)
            if result.blocker then
                log('BLOCKER choice ' .. result.blocker .. ' key=' .. tostring(key) .. ' no_action')
                return
            end
            save_state(result.state)
            for _, event in ipairs(result.events) do
                log('CONTRACT ' .. event.kind:gsub('^contract_', '') .. ' employer=' .. tostring(event.employer)
                    .. ' id=' .. tostring(event.id) .. ' reason=' .. tostring(event.reason)
                    .. ' stipend=' .. tostring(event.stipend) .. ' turn=' .. tostring(turn))
                if event.kind == 'contract_started' then
                    story(event, {diaochan_present = diaochan_present()})
                else
                    story(event)
                end
            end
            sync_status(result.state)
            log('STATUS turn=' .. tostring(turn) .. ' reason=choice ' .. E.status_line(result.state, turn))
        end)
        if not ok then log('BLOCKER choice_error ' .. tostring(err)) end
    end

    fgll_v028_shared.after_opening = function(ctx)
        run_turn(1, 'after_opening', {diaochan_joined = ctx.diaochan == true})
    end

    local function is_host(context)
        local faction = context:faction()
        return faction:name() == config.faction and faction:is_human()
    end

    env.cm:add_first_tick_callback(function()
        local ok, session = pcall(session_adapter.session, config)
        if not ok or type(session) ~= 'table' or session.campaign ~= config.campaign
            or session.multiplayer or session.local_faction ~= config.faction then
            return
        end
        core:add_listener('fgll_v028_turn_start', 'FactionTurnStart',
            function(context)
                return context:query_model():turn_number() >= 2 and is_host(context)
            end,
            function(context)
                local turn = context:query_model():turn_number()
                env.cm:callback(function() run_turn(turn, 'turn_start') end, timing.turn_delay or 0.6)
            end,
            true)
        core:add_listener('fgll_v028_dilemma_choice', 'DilemmaChoiceMadeEvent',
            function(context)
                local key = context:dilemma()
                return (key == records.review or employer_by_offer_key[key] ~= nil) and is_host(context)
            end,
            function(context)
                run_choice(context:dilemma(), context:choice(), context:faction())
            end,
            true)
        core:add_listener('fgll_v028_retain_companion', 'IncidentOccuredEvent',
            function(context) return context:incident() == mvp.diaochan.retain_incident end,
            function()
                env.cm:callback(function()
                    local done, err = pcall(retain_diaochan, 'incident')
                    if not done then log('BLOCKER diaochan_retain ' .. tostring(err)) end
                end, timing.incident_delay or 0.5)
            end,
            true)
        log('TURN_LOOP armed turn=' .. tostring(session.turn) .. ' records_packed=' .. tostring(fgll_records.packed))
        -- Loaded save: settle anything due this turn (the ledger prevents repeats).
        if session.turn >= 2 then
            env.cm:callback(function() run_turn(session.turn, 'load') end, timing.turn_delay or 0.6)
        end
    end)
end
