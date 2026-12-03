# 0007. One Ruleset Module

Status: Accepted
In code since 2026-12-02 (Cleanup slice 20)

## Context
`vtt_engine_core` defines `IRulesetModule` to allow multiple game systems (such as a future World of Darkness ruleset alongside D&D 5e) to plug into the same tabletop engine. Within D&D 5e, however, having separate 2014 and 2024 module classes alongside `Dnd5eRulesetModule` duplicated the `IRulesetModule` surface for two editions of the same system.

## Decision
Keep `IRulesetModule` in `vtt_engine_core`, and represent D&D 5e with a single module class in `vtt_ruleset_dnd5e`: `Dnd5eRulesetModule`, parameterized by `RulesetEdition` (`Dnd5eRulesetModule.v2014()`, `Dnd5eRulesetModule.v2024()`, or `Dnd5eRulesetModule.forEdition(edition)`). Remove the separate 2014 and 2024 module classes.

## Consequences
- `IRulesetModule` remains the single extension boundary for multi-system support.
- D&D 5e edition divergence (2014 RAW vs 2024 Revised) lives inside one module class (`Dnd5eRulesetModule`) and its strategy/mechanic delegates, eliminating duplicate boilerplate.

## Rejected Options
- **Keeping separate per-edition `IRulesetModule` classes:** Rejected because 2014 and 2024 are two editions of the same D&D 5e ruleset, not distinct game systems, and maintaining three module classes duplicated capability wiring.
- **Removing `IRulesetModule`:** Rejected because the planned World of Darkness ruleset will be a second consumer of `IRulesetModule`.
