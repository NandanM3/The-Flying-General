# Next increment: a playable sword for hire

## Confirmed user test and accepted compromise

V0.2.7 installed hash independently checked: 6443c8a312c7bc1a03011557a3c8f5cd995468ad4a6c8c5542ca49c16a295bb6. User reports independence from Yuan Shao, war with Yuan Shao and Dong Zhuo, Lu Bu faction leader with one-turn cooldown, army containing Gao Gan/Gao Shun/Guo Yuan, one retained Gao Gan settlement, treasury 8000 and initially -1000/turn. Manual Lu Bu swap is available for 3000; later reported balance is -1300/turn. Availability of swap is confirmed, completion is not independently verified. Diaochan absent from court. Salary-heavy court reported; exact expense attribution needs tooltip evidence.

User explicitly accepts keeping the settlement and manual deployment. Stop treating a landless start or Lu Bu as first army general as release gates. Mercenary mechanics and sustainable finances are now the priority. Preserve V0.2.7 as a partial-success baseline, not a fully verified release. On collection, current lua_mod_log.txt contained no V027-tagged lines; do not invent a transcript. Prior user observations above are manual reports, not fresh engine-log evidence.

## Claude implementation brief

Read CLAUDE.md, HANDOVER.md, VERIFIED_API.md, MERCENARY_PLAN.md and this file. This revised user instruction supersedes the old strict opening gate. Update persistent instructions accordingly. Work on a feature branch with meaningful commits and push it for review. Do not deploy. All engine testing is on the separate gaming PC.

1. Stabilize expenses: obtain court salary versus army upkeep breakdown; use verified faction-specific operations for unnecessary inherited court cleanup or a narrowly scoped temporary support mechanic. Protect Lu Bu, Diaochan and Gao Shun. Avoid globally modifying salaries or hiding deficits with repeated unlimited grants. Keep an explicit economy breakdown.
2. Deliver a minimal player-accessible employment loop: eligible employer selection, one active contract, recurring once-per-turn stipend, clear status, termination and switching. Reuse existing modules. Propose stipend and costs using the observed -1300 baseline, accounting for loss of settlement income; distinguish temporary support from employer pay. Validate save/reload and no duplicate payments. Protection, access, recruitment and replenishment must each be implemented through verified mechanics or explicitly marked pending, never promised from a tooltip. Do not recreate Yuan Shao vassalage merely to simulate employment.
3. Diaochan: search all factions by verified historical template; transfer an existing living instance, create only if absent, never duplicate or resurrect implicitly. Preserve identity/ownership safety checks.
4. Rage of Lu Bu: user requests more damage. First identify the actual installed/localized ability and its complete DB damage relationship using targeted local inspection. Do not guess keys, schemas or whether damage is direct, periodic or a stat buff. Provisional balance target: +25% to the identified damage component only, with cooldown, duration, radius and other effects unchanged. If the row is shared with AI Lu Bu or other users, document scope and prefer an isolated submod override where supported. Do not bypass DLC or copy complete third-party tables. Ask for targeted keys/schema evidence from gaming PC. Record exact before/after values and test comparable battles; no claim of a buff until the real record is changed and packed.
5. Integrate the original story drafts below incrementally with employment. Verify incident/dilemma/localization plumbing before implementing; no invented APIs or UI. Keep narrative definitions separate from engine adapters. If UI infrastructure is unavailable, retain these as authored content with explicit pending status, not as supposedly working events.

Acceptance: playable independent campaign retaining settlement; stable explainable finances; visible and usable contract choice, payment and termination; no duplicate stipends after reload; protected character identities; each implemented feature has a focused test and separate manual checklist. Before packaging verify new engine call shapes against compatible source evidence. Return exact pull/build commands and artifact identifiers. Keep game files, saves and proprietary extracts local.

## Original story content (drafts; not active events)

### A Spear Without a Master
Trigger: independence first confirmed; once per campaign.

The seal of Yuan Shao lies split beneath your boot. Beyond the campfires, riders carry word that the Flying General bows to no lord. Freedom has come with hungry mouths, empty promises and enemies on every road. Gao Shun watches the men count their remaining grain. "A soldier may live without a master," he says. "He cannot live without pay."

Choice: "Let the warlords bid for our spears." Open the implemented employment interface if available. No automatic employer, tribute or vassalage.

### The Price of Red Hare
Trigger: first contract accepted; once per campaign.

Your new patron offers silk, silver and a place beside his banners. His envoy speaks of loyalty. You ask when the first payment will arrive. Across the table, Diaochan smiles at the answer neither man gives. Loyalty has a price. Whether it can be bought twice remains to be seen.

Use the Diaochan sentence only if she is present; otherwise use: "Gao Shun says nothing. His silence makes the envoy hurry." Display the actual agreed stipend and termination terms from contract state, not hard-coded prose amounts.

### Silver Before Blood
Trigger: first verified recurring payment; once per contract.

The pay chests arrive before dawn. For the first time since the break with Yuan Shao, the camp sounds less like a court of exiles and more like an army. Your patron has bought another season of service. He has not bought your name.

Choice: "Pay the men." Narrative acknowledgement only; the contract system has already paid. Never grant the stipend a second time through the event.

### A Letter Beneath the Lamp
Trigger: Diaochan safely joins the faction; once per campaign.

The letter bears no seal. "Every lord believes he can hold you with a title," Diaochan writes. "Let them believe it. A cage is easiest to leave when its keeper mistakes the door for a throne."

Choice: "There is a place beside my fire." No additional character creation or transfer in the narrative handler.

### The Weight of an Oath
Trigger: player elects to end an active contract; presentation before the real termination action.

The patron's messenger waits beyond the tent. Behind him lies the road back to paid service; beyond the hills, another warlord counts his enemies. Gao Shun asks only whether the men will march before sunrise. The oath was yours. So is the decision to break it.

Choices: "Our service is finished" (invoke confirmed termination once; show actual penalties) / "We honour the agreement" (cancel). Do not invent diplomatic penalties or apply consequences twice.
