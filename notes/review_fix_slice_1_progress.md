# Review fix slice 1 progress notes
Status: COMPLETE
Start heads: core d2cae4c2bdd6d73bba5c9a9c4c6afc73db2dfb67, ruleset 03b2c19c7b1899f3b66d84a88b2d0376e637914d, app 3a84543912cc6e7e1c122edbd291ad647e4e02c1
Last pushed heads (CI green): core 87dc22e60b12dd9ba10a387e5a8d218dfc6b189e, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9, app 38f38f95aeeb8e876f46b68e58e096d4087be61f
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9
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
- [x] Step 3 No silent skips and no non-SRD leaks: core 87dc22e60b12dd9ba10a387e5a8d218dfc6b189e run 48658744392, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9 run 48658737438, app d43b7e0addb377416ecc27d3e4c610a3d2609204 run 48659973042
- [x] Step 4 Bundled names are checked against the SRD index: app 1fb0de2ad0c75a499cea78e88b48b0435048f579 run 48664061463
- [x] Step 5 Mutations and report: app 38f38f95aeeb8e876f46b68e58e096d4087be61f run 48666899490

## Fix checklist
Fix 1.1 done: [The app strict gate runs again with today's counts] Restored scripts/check_strict_analysis.sh from 8e1a246 with RAW_TYPE_CEILING=57 and replaced the 10 added print/ignore pairs with printOnFailure in test/application/rules/dice/remote_roll_validator_law_test.dart, test/infrastructure/adapters/transport_fallback_browser_test.dart, and test/infrastructure/services/dice_p2p_browser_test.dart.
Fix 1.2 done: [CI fails when the strict gate does not end with its OK line] Updated the strict analysis step in .github/workflows/release.yml to tee output and fail unless the last line is exactly OK.
Fix 1.3 done: [A test fails when a script that CI runs is empty] Added test/infrastructure/compliance/ci_scripts_not_empty_test.dart with example tests and a real-repo check over .github/workflows/.
Fix 2.1 done: [Retire net6] Retired 4 net6 mutation branches in app into mutations/net6/ and mutations/MANIFEST.tsv with archive tags; confirmed 0 net6 branches in core and ruleset.
Fix 2.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (--today 2026-12-24) across all three repos; core and ruleset passed; updated hive_ce, hive_ce_flutter, playwright, tar override, and dependency_exceptions.tsv in app and re-verified passing.
Fix 2.3 done: [CI checks this slice's fixture commits from its start head] Advanced check_fixture_commits.py to --slice rfix1 from each repo's start head in .github/workflows/ci.yml (core, ruleset) and .github/workflows/release.yml (app).
Fix 2.4 done: [Core and ruleset CI check their strict gate's OK line] Updated the strict analysis canary step in core and ruleset .github/workflows/ci.yml to tee output and fail unless the last line starts with OK:.
Fix 3.1 done: [Compliance tests fail when a file they check is missing] Added test/infrastructure/compliance/no_silent_skip_bar_test.dart and replaced all 23 silent-skip existsSync() guards across 11 compliance test files with explicit failures.
Fix 3.2 done: [The legal test reads the real legal dialog file] Updated tests 8 and 9 in test/infrastructure/compliance/srd_legal_compliance_test.dart to read lib/presentation/widgets/dialogs/legal_dialogs.dart and require every checked file to exist.
Fix 3.3 done: [The ruleset has one SRD citation and it is CC-BY only] Unified RulesetEdition.srdCitation as CC-BY-4.0 only in lib/src/rules/ruleset_edition.dart, delegated Dnd5eRulesetModule.srdCitation and legalCitation to it in lib/src/modules/dnd5e_ruleset_module.dart, added test/compliance/srd_citation_test.dart in ruleset, and re-pinned ruleset in app pubspec.yaml.
Fix 3.4 done: [The crab apparatus has its SRD name in both editions] Changed name2014 and comment to Apparatus of the Crab in lib/domain/models/magic_items/items/wondrous_items.dart, regenerated test/fixtures/catalog_goldens/item_catalog_golden.json under fixture_change_allowlist.tsv, and verified Apparatus of the Crab in the official SRD 5.1 PDF.
Fix 3.5 done: [The reaction spells entry names only SRD spells] Replaced a non-SRD reaction spell with Hellish Rebuke in action_reaction_spells in lib/domain/models/dm_screen_data.dart.
Fix 3.6 done: [The denylist knows the two removed names] Added the crab apparatus's old 2014 name keyword and a non-SRD reaction spell to compliance/srd_denylist.txt byte-identically across core, ruleset, and app.
Fix 4.1 done: [The two SRD source documents are recorded with checksums] Downloaded the official SRD 5.1 and SRD 5.2.1 CC-BY-4.0 PDFs outside the repo, converted them with pdftotext -layout, and recorded their URLs, sizes, SHA-256 checksums, and attribution statements in compliance/srd_index/SOURCES.md.
Fix 4.2 done: [An SRD name index is generated from the source documents] Added tool/srd_index/build_srd_name_index.py, tool/srd_index/small_kinds_seed.tsv, tool/srd_index/test_build_srd_name_index.sh (wired into .github/workflows/release.yml with an OK-line check), and generated compliance/srd_index/srd_5_1_names.tsv and compliance/srd_index/srd_5_2_1_names.tsv.
Fix 4.3 done: [Every bundled name is in the SRD index or a frozen exception] Added test/support/srd_name_index_loader.dart, test/infrastructure/compliance/srd_name_index_bar_test.dart, and seeded compliance/srd_index/srd_name_exceptions.tsv with kNotInSrdCeiling frozen at 30.
Fix 4.4 done: [The hand-written SRD allowlist is replaced by the index] Rewrote the Canonical SRD Dataset Allowlist Verification tests in test/infrastructure/compliance/srd_legal_compliance_test.dart to use the generated SRD index and deleted canonical_srd_allowlists.dart.
Fix 4.5 done: [The mutation table for this slice is committed] Committed tool/mutations/review_fix_slice_1.tsv with all 6 mutation rows (E1, I1, L1, V1, C1, N1) and documented the SRD index bar in AGENTS.md.

## Mutation branches
mutation/rfix1-e1 3440e5d01397191dd3d56fe8ddab4a1b32e2d62a
mutation/rfix1-i1 c148b5b729013c74e18eb2680859babff65072de
mutation/rfix1-l1 e476e2a8cea5cf668dcc5ba369c84e979ad2041e
mutation/rfix1-v1 160054c34bef905aad7c6eaba612e9d1ec0783ad
mutation/rfix1-c1 4af0575b3266cb2861f92fad51c74fcdfa97426a
mutation/rfix1-n1 3b44fce157ba12efd93e0c99ba0178af55f96da4

## Red runs on main
3a84543912cc6e7e1c122edbd291ad647e4e02c1 red run 48460333060 attempt 1
e48790009e024485a7744c4db1828e87496f443f red run 48649057248

## Resets
None

## Next
None; Review fix slice 1 is complete.

## Open issues and deviations
Run 48460333060 attempt 1 cause: runner hung while cloning sibling repos at the end of Network slice 6, before this slice; fixed by 3a84543912cc6e7e1c122edbd291ad647e4e02c1
Run 48649057248 cause: check_notes_shas.py failed because re-running 48460333060 made attempt 1 an undisclosed failed attempt in notes/network_slice_6_progress.md; fixed by 9483b1735e08d08057798ecc2e795e6746866731
- Deviation on pre-slice cancelled run disclosure format: the prompt asked to record it with the cancelled-run form, but after attempt 2 succeeded, check_notes_shas.py rejects that form when the latest conclusion is success and requires the failed-attempt form (used above and in notes/network_slice_6_progress.md).
