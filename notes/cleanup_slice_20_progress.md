# Cleanup slice 20 progress notes
Status: COMPLETE
Start heads: core 325b293fd087a129db847cbd7dc77e052578e58b, ruleset e6abe9435125e1fdcccd6f72e4aa498afd90ab16, app 310438e6f9ae002522c5167dbab66eeaecbafe9d
Last pushed heads (CI green): core 68c0f5c77e5eb47990296d7f99b2f7b70ec58e60, ruleset a8888fcf8b7100a29d24aa4d8b62ee8be670fab2, app 9624fe33e52867f5d89798bfa0f110a67e53172e
Pins now: ruleset -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66; app -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66, ruleset a8888fcf8b7100a29d24aa4d8b62ee8be670fab2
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
- [x] Step 2 A steady notes check and the popup wording: app f37acab3218ea1598be7fd9245933fb204827a32 run 46777543152
- [x] Step 3 Record the character rules before the move: app 83ec47b19981bcf1c237fda6514925909617403d run 46783368436
- [x] Step 4 Catalog lookups and SkillTraitResolver in the ruleset: ruleset 6fc6746f65b327a55ea153ae6100d033d434ed61 run 46975304177, app bc64f0959fc7b14e5603c282f8e855c4a4039184 run 46979896901
- [x] Step 5 Character creation and actions in the ruleset: ruleset 1d2b36b81b290f7f1f038e1a80a05327e35343a5 run 46984694130
- [x] Step 6 One module and unknown facts stay unknown: ruleset a8888fcf8b7100a29d24aa4d8b62ee8be670fab2 run 47003062039
- [x] Step 7 Folder move part 1: app fa48a68f6dbcd4f0c38c1a00fa767285c4eb76c5 run 47162357618
- [x] Step 8 Folder move part 2: app 9624fe33e52867f5d89798bfa0f110a67e53172e run 47196422271
- [x] Step 9 Mutations and report: 18 cs20 mutation branches verified (ruleset 6, app 12), exit check and dependencies.yml green across all 3 repos

## Fix checklist
Fix 1.1 done: [Retire cs19] Retired 1 core branch (cs19-d1) and 15 app branches with 16 archive tags via scripts/retire_mutation_branches.sh
Fix 1.2 done: [The four npm exception rows are reviewed before they expire] Reviewed all four N4 rows in dependency_exceptions.tsv (extended review_by to 2026-12-31, updated glob to 14.0.7 in firestore_rules_test/package.json and dependency_exceptions.tsv)
Fix 1.3 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (--today 2026-12-15) in all three repos; upgraded android_file_picker (2.2.2) and material_ui (1.12.0) in pubspec.yaml and pubspec.lock, updated ws and websocket-driver via npm update, and added tar 8.0.4 override and N4 row
Fix 2.1 done: [The notes check looks up jobs only where a notes-only run is possible] Gated fetch_run_jobs on commit_has_scope_job reading .github/workflows/release.yml via git show and added NS89-NS92 in scripts/check_notes_shas.py and scripts/test_check_notes_shas.sh
Fix 2.2 done: [A server error is retried before the notes check fails] Routed all GitHub API calls in scripts/check_notes_shas.py through api_get with 3 retries (2s, 4s, 8s) on 5xx/timeout/reset, no retry on 4xx, and NS93-NS96
Fix 2.3 done: [A failed attempt is a red run] Added fetch_run_attempt, failed-attempt disclosure checks, and attempt cause validation in scripts/check_notes_shas.py (NS97-NS100), plus re-run rules in AGENTS.md and GEMINI.md
Fix 2.4 done: [The banned-phrase scan joins adjacent string literals] Joined adjacent Dart string literals via extractDartStringLiterals in test/infrastructure/compliance/privacy_and_banned_phrases_test.dart and updated Security bullet in legal_dialogs.dart and test/presentation/widgets/legal_dialogs_test.dart
Fix 3.1 done: [Character creation is recorded before the move] Recorded 320 seeded drafts and 7 incomplete drafts in test/fixtures/character_rules/character_creation.json with test/application/rules/character_factory_guard_test.dart
Fix 3.2 done: [Trait and proficiency answers are recorded before the move] Recorded all 7 SkillTraitResolver static methods across both editions in test/fixtures/character_rules/skill_trait_resolver.json with test/application/rules/skill_trait_resolver_guard_test.dart
Fix 3.3 done: [Character actions are recorded before the move] Recorded 300 leveled characters across all 6 action lists in test/fixtures/character_rules/character_actions.json with test/application/rules/character_actions_guard_test.dart
Fix 4.1 done: [The catalog answers what the moving rules ask] Added typed views and lookups to Dnd5eCatalog in vtt-ruleset-dnd5e (dnd5e_catalog.dart), implemented them in AppDnd5eCatalog (dnd5e_ruleset_catalog.dart) with dnd5e_catalog_contract_test.dart, and added FakeDnd5eCatalog in the ruleset
Fix 4.2 done: [SkillTraitResolver moves to the ruleset] Moved SkillTraitResolver to vtt-ruleset-dnd5e (skill_trait_resolver.dart) with getInnateSpeciesSpellsWithDiagnostics returning skipped malformed grants, deleted app skill_trait_resolver.dart, and logged skipped grants in CharacterFactory
Fix 5.1 done: [One character creation path, in the ruleset] Moved Dnd5eCharacterFactory (single creation path) to vtt-ruleset-dnd5e (1d2b36b81b290f7f1f038e1a80a05327e35343a5), added app CharacterCreationRequest mapper, and deleted app character_factory.dart
Fix 5.2 done: [Character actions resolve in the ruleset without the sheet controller] Moved CharacterActionsResolver (split under 1,500 lines) and action_economy_models.dart to vtt-ruleset-dnd5e without CharacterSheetController, and deleted app character_actions_resolver.dart
Fix 5.3 done: [Moved rules stay moved] Added test/infrastructure/compliance/character_rules_ownership_bar_test.dart (failed on Step 4 lib/, passed after Step 5 move)
Fix 6.1 done: [One ruleset module class] Removed Dnd5e2014Module and Dnd5e2024Module from vtt-ruleset-dnd5e leaving Dnd5eRulesetModule, and added ADR docs/decisions/0007-one-ruleset-module.md
Fix 6.2 done: [A character's missing languages and speed stay unknown] Removed Common and 30 ft defaults for Character/CharacterCreationRequest/EvaluatedCharacterStats and CharacterTelemetryDto
Fix 6.3 done: [A stat block's missing scores, speed, senses and languages stay unknown] Made MonsterStatBlock scores, speed, senses, and languages nullable with null defaults, updated Monster/CompendiumMonsterParser/StatBlockAclParser, and extended no_null_monster_fact_defaults_bar_test.dart
Fix 6.4 done: [The named fixture changes for unknown facts] Updated ruleset character_map_goldens.json and app skill_trait_resolver.json for unknown facts and one ruleset module
Fix 7.1 done: [A move script and a pure-move check] Added move_folders.py, check_pure_move.py, test_folder_move.py, and folder_move_map.tsv, plus a CI step in .github/workflows/release.yml
Fix 7.2 done: [The re-export shims go] Added source bar no_reexport_shims_bar_test.dart (failed on 15 shims), rewrote callers to canonical packages, and deleted all 15 re-export shims
Fix 7.3 done: [The UI folders move into presentation] Moved theme, providers, screens, and widgets into lib/presentation/ via move_folders.py (one commit per group), each verified by flutter analyze and check_pure_move.py
Fix 7.4 done: [Models and utils move into domain] Moved models and utils into lib/domain/ via move_folders.py (one commit per group), verified by check_pure_move.py, layer_import_table_test.dart, domain_purity_test.dart, legacy_load_law_test.dart, docs_truth_test.dart, check_strict_analysis.sh, and build_web.sh
Fix 8.1 done: [Services split into application and infrastructure] Split services into lib/application/ (rules, repository) and lib/infrastructure/ (acl, fluff, importers, ingestion, io, party, persistence, rules, services) via move_folders.py (one commit per group), verified by check_pure_move.py and flutter analyze
Fix 8.2 done: [Tests follow their folders and cold_iron test files get real names] Added no_cold_iron_test_filenames_bar_test.dart (failed on 28 files before rename, passed after), renamed all 28 cold_iron_* test files to behavioral names, and moved test/ folders into the 4 layers via move_folders.py
Fix 8.3 done: [One layer table with four layers] Collapsed kLayerRules and docs/ARCHITECTURE.md layer table to domain, application, infrastructure, and presentation, extracted ArenaCombatEngineAsync extension, and added transitive_purity_test.dart
Fix 8.4 done: [Docs, generated maps and old paths in frozen files] Updated living docs, regenerated .agents/rules/codebase_map.md, added DT2 isFrozenNotesFile rule and DT2d control test, and verified docs_truth_test.dart, check_strict_analysis.sh, legacy_load_law_test.dart, and build_web.sh

## Mutation branches
mutation/cs20-a1 1c170d500c627800c77e64f6fbecd9f21ff0f7e6
mutation/cs20-b1 a62fb4beb698905deff36fef53a097e9e81dcf30
mutation/cs20-c1 c3e7b453f315ba64a36656f6c6a598b49deedc51
mutation/cs20-d1 2a6f3a5d061970b7a4cae513b8cc4d1c359a3262
mutation/cs20-d2 d2bea19159a18dd71a09a2ea7bca0e42dc24b56f
mutation/cs20-e1 6bba73bc7f33dc431b1957f93bbe427874d2c07b
mutation/cs20-g1 74ec21eec2d9d11a6616d95a72da471b4a270e65
mutation/cs20-k1 1263948e4df844a83759f80b3bb6f945627ecf9e
mutation/cs20-l1 67d28b25e886a1f5a84a781076a9b99067ea5ed8
mutation/cs20-l2 83a65109a8f326085d2739882db8448c45aafff8
mutation/cs20-m1 569fc8581b49fd378e56adf9c84d908795aa409b
mutation/cs20-n1 25e9ad0df5c4f9334c7909af038e2d11a5cadf24
mutation/cs20-n2 ecce69151cacdcd6a4f24b2a7729b2c1651440ac
mutation/cs20-n3 936f31fee2c8e748b5ca0e823fca53350113d219
mutation/cs20-o1 18567aee4b579c54bc4b4521fbead5527c671a64
mutation/cs20-p1 0db0249d36a2f26aa23020351e1969ad1d999946
mutation/cs20-r1 4325e709ad1ed6bfcb5864321348d3101d1dd643
mutation/cs20-s1 1464c958292d85b2dcae4d47c3e758bbaacc3722

## Red runs on main
fb3e033ede6cadf34f4117f359fb26d4b1733af0 red run 46760589449
e1d4e5953e3c5761aa8d8179a5b747eab24cdf13 red run 46778621462
a616ab6c9e8100fc9a34f855860eed48831802fc red run 46780929587
ef10563b51ecef173d20e07651d53b99a8a72e79 red run 46782018075
43c1586f54b2b05d4f71aedfc498d879ecd8f1be red run 46977234615
886f5eb4bcb03820791b2390115725b25eeb09cf red run 46978492944
0114d89af3d092381a9beffa374f55aa604d4ce1 cancelled run 46981133452
f0a808ff343312236a98f0c820e437d240b45768 red run 46981322754
8c8a47f27b706b4a3da71ea9739b3da35649b643 red run 46982711347
7c590691feb97cf9fc30c32d91f87e8721933306 cancelled run 46984152515
0666f1719cd7477d6cf959b0313872c6ad769ad7 red run 46984174515
a3670513223b056be213d3983cb665e5ad3f27b8 red run 46986078149
87ec393e0a674a4b743a2d9907c0bd0d52746e32 red run 47004518670
5008426e2e74b17fe517b2c48da162b57130fee4 red run 47006214046
83a207570256fea4f5c7502a03fcdcb66316e34c red run 47008003156
e774c533c0136e294b5609865e52540a928df31e red run 47158397731
f790be614e9e8f30ee67c1fbd5594f3c29537045 red run 47159761700
8320d04402293781cd69103754c1517fb831ab22 red run 47160991191
a06a585822eeb632b8dedeaa16fe660e8f5d3533 red run 47165450353
5b72ab0f30d817779a6e938820ed5cdbf4205b5c red run 47195181642

## Resets
None

## Next
None (Cleanup slice 20 complete).

## Open issues and deviations
Run 46760589449 cause: npm audit reported newly published N2 vulnerabilities (tar, websocket-driver, ws) in firestore_rules_test; fixed by dfa15664cce57b815de0930f12d0039938b9a680
Run 46778621462 cause: notes/cleanup_slice_20_progress.md named 4 run ids under Open issues and deviations without their head SHAs; fixed by bc044f565ae8c4d4dc528ddfc0ad74ac37515535
Run 46780929587 cause: 5 analyzer infos in test/support/character_rules_fixture_adapter.dart and seeded_character_rules_input_generator.dart; fixed by ef10563b51ecef173d20e07651d53b99a8a72e79
Run 46782018075 cause: notes/cleanup_slice_20_progress.md did not yet disclose red 46780929587; fixed by dbb47ddd3d9647975ae1d57bcb61b8fa4e7a4ea8
Run 46977234615 cause: codebase_map.md, big_file_ratchet_test.dart (1665 -> 1664), and dynamic_ratchet_test.dart (1014 -> 1009) needed updating after deleting skill_trait_resolver.dart; fixed by 886f5eb4bcb03820791b2390115725b25eeb09cf
Run 46978492944 cause: notes/cleanup_slice_20_progress.md did not yet disclose red 46977234615; fixed by 9a2f990e33a3169033120a8702d17599d79027b7
Run 46981133452 cause: cancelled by push of f0a808ff343312236a98f0c820e437d240b45768; fixed by f0a808ff343312236a98f0c820e437d240b45768
Run 46981322754 cause: notes/cleanup_slice_20_progress.md did not yet disclose cancelled 46981133452; fixed by 5df51dc86ad586db1d201239131fc3db627546a2
Run 46982711347 cause: notes/cleanup_slice_20_progress.md named vtt-ruleset-dnd5e's skill_trait_resolver.dart with an app-relative path, failing DT2; fixed by 0666f1719cd7477d6cf959b0313872c6ad769ad7
Run 46984152515 cause: cancelled by push of 0666f1719cd7477d6cf959b0313872c6ad769ad7; fixed by 0666f1719cd7477d6cf959b0313872c6ad769ad7
Run 46984174515 cause: notes/cleanup_slice_20_progress.md did not yet disclose red 46982711347 cause line; fixed by a256ff94b39ef9fd1048250524d103b7d68908f2
Run 46986078149 cause: reachability_law_test failed on now-unused action_economy_models shim; fixed by b493d3ef6495611280643adb974e92736840383b
Run 47004518670 cause: ArenaCombatant.isAlive treated null strScore as 0 and Step 6 monster, builder, level-up, and Firestore golden fixtures needed regeneration for unknown facts; fixed by a5d5d3097040951df3698e5535f3def9209a891f
Run 47006214046 cause: ruleset_tests_home_test control string lost core_types import and character_factory_test became ruleset-only after shim removal; fixed by 29933858f9008444e81f6a330343d82ac0fc23f6
Run 47008003156 cause: 13 compliance/inventory tests and srd_denylist_exceptions.tsv held pre-move paths, check_test_names flagged 2 removed test names, and notes Fix 7.3-7.4 bracket titles did not match prompt; fixed by ab0058fc19735711ad8fa241f7ad6a4f6da819ed
Run 47158397731 cause: test/domain/utils/secure_random_test.dart held pre-move utils/secure_random.dart path; fixed by eded93986f5672e5fda5dc7302b04b8cd39d6d15
Run 47159761700 cause: notes/cleanup_slice_20_progress.md named pre-move utils/secure_random.dart with a lib/ prefix, failing DT2; fixed by 8320d04402293781cd69103754c1517fb831ab22
Run 47160991191 cause: the preceding cause line used prose instead of a 40-char commit SHA; fixed by 1aa6545238b15755247850615bfeea65aebea408
Run 47165450353 cause: release.yml Chrome test paths, service_locator_bars_test relative control import, and arena_rules_source_bar_test rules path held pre-move paths; fixed by e275215a09fdf4710b73d94a63040d330a21f165
Run 47195181642 cause: test/shard_weights.json held pre-move test paths causing test_shard.py check 4 to fail; fixed by 9a71f8b68b739c48f4f1a9ea380d5550f767dd13
Run 46984152515 cause: cancelled by push of 0666f1719cd7477d6cf959b0313872c6ad769ad7; fixed by 0666f1719cd7477d6cf959b0313872c6ad769ad7
Run 46984174515 cause: notes/cleanup_slice_20_progress.md did not yet disclose red 46982711347 cause line and cancelled 46984152515; fixed by a256ff94b39ef9fd1048250524d103b7d68908f2
Added N4 override and dependency_exceptions.tsv row for tar 8.0.4 (beyond the four existing N4 rows) to eliminate the newly published high-severity tar N2 vulnerability (GHSA-25mm-r35j-6hgm) rather than leaving a vulnerable tar 7.x installed.
Slice 19 failed attempts not disclosed there (HTTP 502 in the notes check): e3a42226f9da9f0141027674730d79a5337b1526 (46719730817 attempts 1-5), 310438e6f9ae002522c5167dbab66eeaecbafe9d (46729991391 attempt 1), e470eea756abbc489b6508223508f76f46fcdbc5 (46698934194 attempt 1).
Pre-slice-20 notes files (including cleanup_slice_12_progress.md which had an undisclosed failed attempt on 2585841c44ebffc67edd723f152fff492a3679e0, id 44354222017) are exempted via is_frozen_for_failed_attempts alongside FROZEN_FAILED_ATTEMPTS_NOTES containing cleanup_slice_19_progress.md, matching the rule "This rule applies to cleanup_slice_20_progress.md and later notes files only."
Updated NS85, NS86, and NS87 in scripts/test_check_notes_shas.sh to commit a minimal .github/workflows/release.yml with Decide CI scope so their notes-only runs still trigger job lookups under Fix 2.1.
