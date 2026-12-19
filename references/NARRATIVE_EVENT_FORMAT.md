# Flying General narrative event format

The `narrative_events.lua` module validates and evaluates records without story text or engine calls. A campaign author supplies localization keys, facts, conditions and consequence records.

## Minimal record

```json
{
  "id": "fgll_contract_betrayal",
  "dialogue_key": "fgll_contract_betrayal_title",
  "condition": {"fact":"reputation",""op":"lte",""value":-10},
  "choices":[
    {
      "id":"repair",
      "label_key":"fgll_contract_betrayal_repair",
      "condition":{"fact":"treasury","op":"gte","value":500},
      "consequences":[
        {"kind":"set_flag","key":"betrayal_pending","value":false},
        {"kind":"add_momentum","amount":5,"event_id":"narrative:repair_betrayal"}
      ]
    },
    {
      "id":"accept_consequences",
      "label_key":"fgll_contract_betrayal_accept",
      "consequences":[
        {"kind":"set_patronage","patron":""}
      ]
    }
  ]
}
```

## Supported conditions

- `eq`, `neq`: exact value comparison.
- `gte`, `lte`: numeric threshold.
- `exists`: fact is present.
- `in`: value is one of a supplied list.
- `not`: negate a child condition.
- `all`: every child condition must pass.
- `any`: at least one child condition must pass.

Conditions use namespaced fact keys. The campaign adapter decides how to collect facts from diplomacy, treasury, regions, contracts, patronage, reputation and Momentum. It must reject unknown facts rather than silently using defaults.

## Supported consequence intents

- `set_flag`: set a persistent boolean narrative flag.
- `add_momentum`: request a Momentum change with a stable event identity.
- `offer_contract`: offer a configured contract ID.
- `set_patronage`: accept or end patronage for a configured patron key.
- `offer_character`: offer a known character template/key.

Consequences are not directly paid or mutated by `narrative_events.lua`. An explicit adapter executes them after capability and state checks. Stable identities are required for payments and Momentum.

## Persistent state recommendations

Use a versioned per-event or per-module saved group. Store:

- event ID and fire count;
- stable choice ID;
- turn selected;
- consequence execution identity;
- branch flags;
- patron/contract/reputation references;
- completion/cooldown state.

Reject corrupt or future versions, never replay rewards, and reconcile consequences after reload. No actual story, localization or UI assets are included yet.
