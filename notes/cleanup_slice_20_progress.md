# Cleanup slice 20 progress notes
Status: IN PROGRESS
Start heads: core 325b293fd087a129db847cbd7dc77e052578e58b, ruleset e6abe9435125e1fdcccd6f72e4aa498afd90ab16, app 310438e6f9ae002522c5167dbab66eeaecbafe9d
Last pushed heads (CI green): core 68c0f5c77e5eb47990296d7f99b2f7b70ec58e60, ruleset 105d07f67ce8e82d754d6560233a299e2eacea34, app dfa15664cce57b815de0930f12d0039938b9a680
Pins now: ruleset -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66; app -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66, ruleset 2f8a864345cd8c7ee38f3e00ca2d154c3df22e61
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 2.4 3.1 3.2 3.3 4.1 4.2 5.1 5.2 5.3 6.1 6.2 6.3 6.4 7.1 7.2 7.3 7.4 8.1 8.2 8.3 8.4
Mutation ids: N1 N2 N3 R1 K1 S1 C1 A1 G1 M1 D1 D2 B1 P1 E1 L1 L2 O1

## Fix titles
Fix 1.1: Retire cs19
Fix 1.2: The four npm exception rows are reviewed before they expire
Fix 1.3: A look-ahead run of the dependency check
Fix 2.1: The notes check looks up jobs only where a notes-only run is possible
Fix 2.2: A server error is retried before the notes check fails
Fix 2.3: A failed attempt is a red run
Fix 2.4: The banned-phrase scan joins adjacent string literals
Fix 3.1: Character creation is recorded before the move
Fix 3.2: Trait and proficiency answers are recorded before the move
Fix 3.3: Character actions are recorded before the move
Fix 4.1: The catalog answers what the moving rules ask
Fix 4.2: SkillTraitResolver moves to the ruleset
Fix 5.1: One character creation path, in the ruleset
Fix 5.2: Character actions resolve in the ruleset without the sheet controller
Fix 5.3: Moved rules stay moved
Fix 6.1: One ruleset module class
Fix 6.2: A character's missing languages and speed stay unknown
Fix 6.3: A stat block's missing scores, speed, senses and languages stay unknown
Fix 6.4: The named fixture changes for unknown facts
Fix 7.1: A move script and a pure-move check
Fix 7.2: The re-export shims go
Fix 7.3: The UI folders move into presentation
Fix 7.4: Models and utils move into domain
Fix 8.1: Services split into application and infrastructure
Fix 8.2: Tests follow their folders and cold_iron test files get real names
Fix 8.3: One layer table with four layers
Fix 8.4: Docs, generated maps and old paths in frozen files

## Steps
- [x] Step 1 Retire, npm rows, look-ahead: core 68c0f5c77e5eb47990296d7f99b2f7b70ec58e60 run 46762125890, ruleset 105d07f67ce8e82d754d6560233a299e2eacea34 run 46762131410, app dfa15664cce57b815de0930f12d0039938b9a680 run 46762140316
- [ ] Step 2 A steady notes check and the popup wording
- [ ] Step 3 Record the character rules before the move
- [ ] Step 4 Catalog lookups and SkillTraitResolver in the ruleset
- [ ] Step 5 Character creation and actions in the ruleset
- [ ] Step 6 One module and unknown facts stay unknown
- [ ] Step 7 Folder move part 1
- [ ] Step 8 Folder move part 2
- [ ] Step 9 Mutations and report

## Fix checklist
Fix 1.1 done: [Retire cs19] Retired 1 core branch (cs19-d1) and 15 app branches with 16 archive tags via scripts/retire_mutation_branches.sh
Fix 1.2 done: [The four npm exception rows are reviewed before they expire] Reviewed all four N4 rows in dependency_exceptions.tsv (extended review_by to 2026-12-31, updated glob to 14.0.7 in firestore_rules_test/package.json and dependency_exceptions.tsv)
Fix 1.3 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (--today 2026-12-15) in all three repos; upgraded android_file_picker (2.2.2) and material_ui (1.12.0) in pubspec.yaml and pubspec.lock, updated ws and websocket-driver via npm update, and added tar 8.0.4 override and N4 row

## Mutation branches
None

## Red runs on main
fb3e033ede6cadf34f4117f359fb26d4b1733af0 red run 46760589449

## Resets
None

## Next
Begin Step 2 by writing self-tests NS89 through NS100 for the notes check, then implementing Fixes 2.1 through 2.3.

## Open issues and deviations
Run 46760589449 cause: npm audit reported newly published N2 vulnerabilities (tar, websocket-driver, ws) in firestore_rules_test; fixed by dfa15664cce57b815de0930f12d0039938b9a680
Added N4 override and dependency_exceptions.tsv row for tar 8.0.4 (beyond the four existing N4 rows) to eliminate the newly published high-severity tar N2 vulnerability (GHSA-25mm-r35j-6hgm) rather than leaving a vulnerable tar 7.x installed.
