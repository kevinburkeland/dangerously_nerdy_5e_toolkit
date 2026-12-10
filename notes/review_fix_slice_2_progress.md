# Review fix slice 2 progress notes
Status: IN PROGRESS
Start heads: core 87dc22e60b12dd9ba10a387e5a8d218dfc6b189e, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9, app 3ad3e294fe725b646340b8de952b734dbcec44d8
Last pushed heads (CI green): core 497d4282adc1f767aad9d0f21db810362a1ddc98, ruleset 7fe337a9338f5df80f3078c9c489d00771fb5729, app 3377fe9c78102cebcea52ba82356c83387bdace5
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 2.4 2.5 3.1 3.2 3.3 4.1 4.2 4.3 5.1 5.2 5.3 5.4 5.5 5.6
Mutation ids: H1 R1 T1 S1 W1 B1

## Fix titles
Fix 1.1: Retire rfix1
Fix 1.2: A look-ahead run of the dependency check
Fix 1.3: CI checks this slice's fixture commits from its start head
Fix 2.1: The index generator decodes hyphens correctly
Fix 2.2: The generator fails on an odd character in a name
Fix 2.3: The generator finds every stat block and checks frozen names against the text
Fix 2.4: The exceptions file has an other-edition class and closure rules
Fix 2.5: The index and the frozen list are regenerated and the ceiling is lowered
Fix 3.1: Synced sets have one strict decoder
Fix 3.2: A law shows a corrupted set is rejected and never brings an item back
Fix 3.3: The CRDT decoders have no silent catch
Fix 4.1: One roster store matches characters by id only
Fix 4.2: A law shows saving a character never changes another one
Fix 4.3: The legacy roster and concurrent saves are probed
Fix 5.1: One list of local stores
Fix 5.2: Delete Everything clears every local store and restarts the app
Fix 5.3: A law shows nothing survives Delete Everything
Fix 5.4: The dialogs say exactly what they do and the backup is named for what it holds
Fix 5.5: The personal backup includes characters and never a campaign secret
Fix 5.6: The mutation table for this slice is committed

## Steps
- [x] Step 1 Retire, look-ahead and fixture baseline: core 497d4282adc1f767aad9d0f21db810362a1ddc98 run 48675571688, ruleset 7fe337a9338f5df80f3078c9c489d00771fb5729 run 48675583415, app 3377fe9c78102cebcea52ba82356c83387bdace5 run 48675681531
- [ ] Step 2 The SRD index is fixed
- [ ] Step 3 A broken removal marker is rejected
- [ ] Step 4 Saving matches by id only
- [ ] Step 5 Delete Everything and the personal backup
- [ ] Step 6 Mutations and report

## Fix checklist
Fix 1.1 done: [Retire rfix1] Retired rfix1 mutation branches across all three repos (core 0, ruleset 1 archived at c193df629d84a6161ec6276da59958ee5e3126b9, app 5 archived at fa0f433706021104eb869885e3dd974f91524bf0) leaving 0 active mutation branches.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-24) in all three repos; app passed immediately, and core and ruleset passed after local pub upgrade of untracked pubspec.lock to http_parser 4.1.3.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated the Verify Fixture Commits CI step to --slice rfix2 from each repo's start head in core .github/workflows/ci.yml, ruleset .github/workflows/ci.yml, and app .github/workflows/release.yml, and updated CHANGELOG.md in all three repos.

## Mutation branches
None

## Red runs on main
None

## Resets
None

## Next
Begin Step 2: fix hyphen decoding, add the odd-character and frozen-name controls to the SRD index generator, add the other-edition class and closure rules to the SRD name index bar, and regenerate the index and exceptions file.

## Open issues and deviations
- Core and ruleset 14-day dependency look-ahead (2026-12-24) initially flagged transitive dependency http_parser 4.1.2 behind 4.1.3 (published 2026-12-10); because pubspec.lock is untracked in core and ruleset, running local dart pub upgrade resolved it without touching pubspec.yaml or any pin.
- This gh CLI version does not expose attempt in gh run list --json or gh run view --json, so run attempts are verified via gh api repos/.../actions/runs/<id>.
