-- V0.2.8 player-facing text. Content only: no engine calls, no payments.
-- Used by tools/records_v028.py to generate localisation; the Lua runtime
-- only needs the record keys from config_v028 (mvp.records).
--
-- 'story' entries are the user's original drafts (docs/NEXT_INCREMENT.md),
-- kept verbatim except where the draft asks for state-driven terms; those
-- lines are generated from config_v028 at build time ({stipend}, {review},
-- {rehire}, {employer}) so the text always matches what the contract pays.
-- 'ui' entries are short functional texts written for this increment.
return {
    story = {
        spear = {
            draft = 'A Spear Without a Master',
            trigger = 'independence first confirmed; once per campaign',
            kind = 'incident',
            title = 'A Spear Without a Master',
            body = 'The seal of Yuan Shao lies split beneath your boot. Beyond the campfires, riders carry word that the Flying General bows to no lord. Freedom has come with hungry mouths, empty promises and enemies on every road. Gao Shun watches the men count their remaining grain. "A soldier may live without a master," he says. "He cannot live without pay."\n\nLet the warlords bid for our spears.',
            note = 'Incident (single acknowledgement). Opens the employment board; no automatic employer, tribute or vassalage.',
        },
        red_hare = {
            draft = 'The Price of Red Hare',
            trigger = 'first contract accepted; once per campaign',
            kind = 'incident',
            title = 'The Price of Red Hare',
            body_with_diaochan = 'Your new patron offers silk, silver and a place beside his banners. His envoy speaks of loyalty. You ask when the first payment will arrive. Across the table, Diaochan smiles at the answer neither man gives. Loyalty has a price. Whether it can be bought twice remains to be seen.',
            body_without_diaochan = 'Your new patron offers silk, silver and a place beside his banners. His envoy speaks of loyalty. You ask when the first payment will arrive. Gao Shun says nothing. His silence makes the envoy hurry. Loyalty has a price. Whether it can be bought twice remains to be seen.',
            terms = 'Terms agreed with {employer}: {stipend} gold at the start of each of your turns, from next turn. Every {review} turns you decide whether to keep serving. If the service ends, {employer} will not hire you again for {rehire} turns.',
            note = 'One variant per employer and per Diaochan presence; the runtime picks the variant.',
        },
        silver = {
            draft = 'Silver Before Blood',
            trigger = 'first verified recurring payment; once per contract',
            kind = 'incident',
            title = 'Silver Before Blood',
            body = 'The pay chests arrive before dawn. For the first time since the break with Yuan Shao, the camp sounds less like a court of exiles and more like an army. Your patron has bought another season of service. He has not bought your name.\n\nPay the men.',
            note = 'Narrative acknowledgement only; fired after the contract system has paid. Never pays.',
        },
        letter = {
            draft = 'A Letter Beneath the Lamp',
            trigger = 'Diaochan safely joins the faction; once per campaign',
            kind = 'incident',
            title = 'A Letter Beneath the Lamp',
            body = 'The letter bears no seal. "Every lord believes he can hold you with a title," Diaochan writes. "Let them believe it. A cage is easiest to leave when its keeper mistakes the door for a throne."\n\nThere is a place beside my fire.',
            note = 'Fired after the Diaochan stage confirmed her in the faction. Creates or moves nobody.',
        },
        oath = {
            draft = 'The Weight of an Oath',
            trigger = 'contract review while employed (every {review} turns): presentation before the real termination',
            kind = 'dilemma',
            title = 'The Weight of an Oath',
            body = 'The patron\'s messenger waits beyond the tent. Behind him lies the road back to paid service; beyond the hills, another warlord counts his enemies. Gao Shun asks only whether the men will march before sunrise. The oath was yours. So is the decision to break it.',
            choices = {
                FIRST = {title = 'Our service is finished',
                         label = 'The stipend stops at once. Your patron will not hire you again for {rehire} turns. No other penalty is applied.'},
                SECOND = {title = 'We honour the agreement',
                          label = 'Keep serving for {stipend_any} gold a turn. You will be asked again in {review} turns.'},
            },
        },
    },
    ui = {
        offer = {
            title = 'An Offer from {employer}',
            body = 'An envoy from {employer} offers {stipend} gold at the start of each of your turns for the service of your army. Accepting ends any service you hold now. Protection, military access and recruitment are not part of this contract.',
            choices = {
                FIRST = {title = 'Accept the contract', label = '{stipend} gold per turn from next turn. Review every {review} turns.'},
                SECOND = {title = 'Decline', label = '{employer} will not offer again for {decline} turns.'},
            },
        },
        status_unemployed = {
            title = 'Sword for Hire: No Patron',
            body = 'No contract. Employers will send offers. Temporary support: {support_amount} gold per turn for at most {support_turns} turns, ending when the first contract starts.',
        },
        status_serving = {
            title = 'Sword for Hire: Serving {employer}',
            body = 'Contract with {employer}: {stipend} gold at the start of each of your turns. Every {review} turns you decide whether to keep serving; rival employers may bid in between.',
        },
        contract_ended = {
            title = 'Contract Ended',
            body = 'Your contract has ended because the patron can no longer employ you (destroyed, at war with you, or under player control). The stipend has stopped. Employers will send new offers.',
        },
    },
}
