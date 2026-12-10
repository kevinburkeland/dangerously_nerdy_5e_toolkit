# Review fix slice 1 progress notes
Status: IN PROGRESS
Start heads: core d2cae4c2bdd6d73bba5c9a9c4c6afc73db2dfb67, ruleset 03b2c19c7b1899f3b66d84a88b2d0376e637914d, app 3a84543912cc6e7e1c122edbd291ad647e4e02c1
Last pushed heads (CI green): core 4e72231ed3cec3cf59897470dfa9387fdfde5638, ruleset 40780f82805f5c185ade0581038f21856457f829, app b1c41356bf2050ca09d84fb3a07dfee0ecb36e99
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 2.4 3.1 3.2 3.3 3.4 3.5 3.6 4.1 4.2 4.3 4.4 4.5
Mutation ids: E1 I1 L1 V1 C1 N1

## Fix titles
Fix 1.1: The app strict gate runs again with today's counts
Fix 1.2: CI fails when the strict gate does not end with its OK line
Fix 1.3: A test fails when a script that CI runs is empty
Fix 2.1: Retire net6
Fix 2.2: A look-ahead run of the dependency check
Fix 2.3: CI checks this slice's fixture commits from its start head
Fix 2.4: Core and ruleset CI check their strict gate's OK line
Fix 3.1: Compliance tests fail when a file they check is missing
Fix 3.2: The legal test reads the real legal dialog file
Fix 3.3: The ruleset has one SRD citation and it is CC-BY only
Fix 3.4: The crab apparatus has its SRD name in both editions
Fix 3.5: The reaction spells entry names only SRD spells
Fix 3.6: The denylist knows the two removed names
Fix 4.1: The two SRD source documents are recorded with checksums
Fix 4.2: An SRD name index is generated from the source documents
Fix 4.3: Every bundled name is in the SRD index or a frozen exception
Fix 4.4: The hand-written SRD allowlist is replaced by the index
Fix 4.5: The mutation table for this slice is committed

## Steps
- [x] Step 1 The strict gate works again: app 9483b1735e08d08057798ecc2e795e6746866731 run 48650730179
- [x] Step 2 Retire, look-ahead, fixture check baseline and OK lines: core 4e72231ed3cec3cf59897470dfa9387fdfde5638 run 48653930140, ruleset 40780f82805f5c185ade0581038f21856457f829 run 48653935812, app b1c41356bf2050ca09d84fb3a07dfee0ecb36e99 run 48656135724
- [ ] Step 3 No silent skips and no non-SRD leaks
- [ ] Step 4 Bundled names are checked against the SRD index
- [ ] Step 5 Mutations and report

## Fix checklist
Fix 1.1 done: [The app strict gate runs again with today's counts] Restored scripts/check_strict_analysis.sh from 8e1a246 with RAW_TYPE_CEILING=57 and replaced the 10 added print/ignore pairs with printOnFailure in test/application/rules/dice/remote_roll_validator_law_test.dart, test/infrastructure/adapters/transport_fallback_browser_test.dart, and test/infrastructure/services/dice_p2p_browser_test.dart.
Fix 1.2 done: [CI fails when the strict gate does not end with its OK line] Updated the strict analysis step in .github/workflows/release.yml to tee output and fail unless the last line is exactly OK.
Fix 1.3 done: [A test fails when a script that CI runs is empty] Added test/infrastructure/compliance/ci_scripts_not_empty_test.dart with example tests and a real-repo check over .github/workflows/.
Fix 2.1 done: [Retire net6] Retired 4 net6 mutation branches in app into mutations/net6/ and mutations/MANIFEST.tsv with archive tags; confirmed 0 net6 branches in core and ruleset.
Fix 2.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (--today 2026-12-24) across all three repos; core and ruleset passed; updated hive_ce, hive_ce_flutter, playwright, tar override, and dependency_exceptions.tsv in app and re-verified passing.
Fix 2.3 done: [CI checks this slice's fixture commits from its start head] Advanced check_fixture_commits.py to --slice rfix1 from each repo's start head in .github/workflows/ci.yml (core, ruleset) and .github/workflows/release.yml (app).
Fix 2.4 done: [Core and ruleset CI check their strict gate's OK line] Updated the strict analysis canary step in core and ruleset .github/workflows/ci.yml to tee output and fail unless the last line starts with OK:.

## Mutation branches
None

## Red runs on main
3a84543912cc6e7e1c122edbd291ad647e4e02c1 red run 48460333060 attempt 1
e48790009e024485a7744c4db1828e87496f443f red run 48649057248

## Resets
None

## Next
Run Step 3: unify the ruleset SRD citation to CC-BY only, add the two removed names to the shared denylist in all three repos, re-pin the ruleset in the app, add the no-silent-skip compliance bar and fix silent skips, fix the legal dialog path, and fix the crab apparatus 2014 name and reaction spells entry.

## Open issues and deviations
Run 48460333060 attempt 1 cause: runner hung while cloning sibling repos at the end of Network slice 6, before this slice; fixed by 3a84543912cc6e7e1c122edbd291ad647e4e02c1
Run 48649057248 cause: check_notes_shas.py failed because re-running 48460333060 made attempt 1 an undisclosed failed attempt in notes/network_slice_6_progress.md; fixed by 9483b1735e08d08057798ecc2e795e6746866731
- Deviation on pre-slice cancelled run disclosure format: the prompt asked to record it with the cancelled-run form, but after attempt 2 succeeded, check_notes_shas.py rejects that form when the latest conclusion is success and requires the failed-attempt form (used above and in notes/network_slice_6_progress.md).
