# Review fix slice 2 progress notes
Status: COMPLETE
Start heads: core 87dc22e60b12dd9ba10a387e5a8d218dfc6b189e, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9, app 3ad3e294fe725b646340b8de952b734dbcec44d8
Last pushed heads (CI green): core 497d4282adc1f767aad9d0f21db810362a1ddc98, ruleset 7fe337a9338f5df80f3078c9c489d00771fb5729, app 16335a18a8178f5d20b7dd7a5fe3232091707661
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
- [x] Step 2 The SRD index is fixed: app ae54e1b8c4495068554d11820d81663399b0e798 run 48678725058
- [x] Step 3 A broken removal marker is rejected: app b7416875a32cad09018fa30c774952bfb5ad6164 run 48834465698
- [x] Step 4 Saving matches by id only: app deda055fcaf32647f0fec06c0a09bdd393155791 run 49416593657
- [x] Step 5 Delete Everything and the personal backup: app c40d0534c5a8c417441e3d0676650e613e3c45f8 run 49424552949
- [x] Step 6 Mutations and report: app 16335a18a8178f5d20b7dd7a5fe3232091707661 run 49441040055

## Fix checklist
Fix 1.1 done: [Retire rfix1] Retired rfix1 mutation branches across all three repos (core 0, ruleset 1 archived at c193df629d84a6161ec6276da59958ee5e3126b9, app 5 archived at fa0f433706021104eb869885e3dd974f91524bf0) leaving 0 active mutation branches.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-24) in all three repos; app passed immediately, and core and ruleset passed after local pub upgrade of untracked pubspec.lock to http_parser 4.1.3.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated the Verify Fixture Commits CI step to --slice rfix2 from each repo's start head in core .github/workflows/ci.yml, ruleset .github/workflows/ci.yml, and app .github/workflows/release.yml, and updated CHANGELOG.md in all three repos.
Fix 2.1 done: [The index generator decodes hyphens correctly] Collapsed ASCII+soft+Unicode hyphen runs (-, U+00AD, U+2010, U+2011) to one hyphen in clean_raw_line in tool/srd_index/build_srd_name_index.py with self-test SI7 in tool/srd_index/test_build_srd_name_index.sh.
Fix 2.2 done: [The generator fails on an odd character in a name] Added odd-character control in run_controls in tool/srd_index/build_srd_name_index.py with self-test SI8 in tool/srd_index/test_build_srd_name_index.sh.
Fix 2.3 done: [The generator finds every stat block and checks frozen names against the text] Verified SRD 5.1 has no Allosaurus/Ankylosaurus/Pteranodon (they are in SRD 5.2.1), expanded KNOWN_PRESENT, and added check_frozen_names (--exceptions) and REVIEWED_NON_HEADING_HITS in tool/srd_index/build_srd_name_index.py with self-tests SI9-SI11.
Fix 2.4 done: [The exceptions file has an other-edition class and closure rules] Added other-edition class and closure rules to test/support/srd_name_index_loader.dart with new example tests in test/infrastructure/compliance/srd_name_index_bar_test.dart.
Fix 2.5 done: [The index and the frozen list are regenerated and the ceiling is lowered] Regenerated compliance/srd_index/srd_5_1_names.tsv (fixing the 3 garbled monster names), reseeded compliance/srd_index/srd_name_exceptions.tsv (3 deleted, 6 other-edition, 1 display-variant), lowered kNotInSrdCeiling from 30 to 20, and updated AGENTS.md and CHANGELOG.md.
Fix 3.1 done: [Synced sets have one strict decoder] Deleted CrdtOrSetDto.fromMap and CrdtLwwRegisterDto.fromMap, routed RoomSyncPayloadMapper synced OR-set decoding through strict validation + CrdtOrSet.fromMap with non-fatal logging (including non-Map side channels), updated affected tests, and lowered kDynamicCeiling from 981 to 973.
Fix 3.2 done: [A law shows a corrupted set is rejected and never brings an item back] Added test/infrastructure/dtos/crdt/or_set_corruption_law_test.dart exercising both OrSetDeltaSyncMessage and pinned_rules_crdt side channel across all corruption kinds with controls.
Fix 3.3 done: [The CRDT decoders have no silent catch] Added repo-text source bar test/infrastructure/dtos/crdt/crdt_no_silent_catch_bar_test.dart with example tests.
Fix 4.1 done: [One roster store matches characters by id only] Added lib/infrastructure/persistence/character_roster_store.dart with id-only indexOfSlug matching, delegated CharacterPersistenceService and LocalCharacterRepository to it, updated codebase_map.md, lowered kDynamicCeiling to 947, and added test/infrastructure/persistence/character_roster_source_bar_test.dart.
Fix 4.2 done: [A law shows saving a character never changes another one] Added test/infrastructure/persistence/character_roster_additive_law_test.dart exercising single and batch saves across both stores with Carbon probe 5D control.
Fix 4.3 done: [The legacy roster and concurrent saves are probed] Added test/infrastructure/persistence/character_roster_probes_test.dart; Probe (a) failed at start head and was fixed via legacy SharedPreferences fallback in CharacterRosterStore.loadRawRoster; Probe (b) passed and is guarded by a zone-safe serialized write queue in CharacterRosterStore.enqueueWrite.
Fix 5.1 done: [One list of local stores] Added AppDatabaseService.allBoxNames with loop-based init in lib/infrastructure/persistence/app_database_service.dart, added lib/infrastructure/persistence/local_storage_inventory.dart, and added test/infrastructure/persistence/local_storage_inventory_bar_test.dart.
Fix 5.2 done: [Delete Everything clears every local store and restarts the app] Updated AppBackupService.clearAllAppData to clear every Hive box, SharedPreferences, and BlobStorePort.clearAll() without swallowing errors, added AppRestartPort (web and stub adapters) wired via injection_container.dart, and updated settings_screen.dart to restart on success or report failed stores.
Fix 5.3 done: [A law shows nothing survives Delete Everything] Added test/infrastructure/persistence/wipe_completeness_law_test.dart seeding every local store plus raw keys and verifying nothing survives clearAllAppData, with an un-wiped control.
Fix 5.4 done: [The dialogs say exactly what they do and the backup is named for what it holds] Updated Delete Everything and personal backup dialogs in lib/presentation/screens/settings_screen.dart using LocalStorageInventory labels, renamed Full Backup to Characters & Homebrew across lib/ and README.md, and added test/presentation/screens/settings_delete_and_backup_dialog_test.dart.
Fix 5.5 done: [The personal backup includes characters and never a campaign secret] Bumped AppBackupService to schema version 4 including valid characters via CharacterRosterStore with id-only restore and schema v3 compatibility, and added test/infrastructure/persistence/personal_backup_round_trip_law_test.dart with privacy and inventory checks.
Fix 5.6 done: [The mutation table for this slice is committed] Committed tool/mutations/review_fix_slice_2.tsv with all six app mutations (H1, R1, T1, S1, W1, B1) and updated CHANGELOG.md.

## Mutation branches
mutation/rfix2-h1 35e4f9a4c4753a7e459621cfbc092a23cd5c4b85
mutation/rfix2-r1 1722eb48612b6c628a9727dc5c89fd7494ab7169
mutation/rfix2-t1 8c2ede460f5ce1328edf60efeed738c084b1dd67
mutation/rfix2-s1 804555d757fd0ae16bbd296e23262156228de22a
mutation/rfix2-w1 2b831b51a6c052e0f6b0729b1bc97b48cd2104a4
mutation/rfix2-b1 e4a0fae4fe8137d549ed69275aad6c8f4a136c80

## Red runs on main
7230265e115b2411cb08e69dc22959815784c0e1 red run 48831648505
d7ea3bddfda08ecfad0f084ce567a06fa569c595 red run 48832962494
45798c5e28744bf4b4aa81ad7349704a5fe02dd1 red run 48843417732
ef09e8619908ae19d0c3b4ec50d72bb2317e44f1 red run 49414940067
cf40da69632d7fb8b583fc5f39275e8c757ba24a red run 49422371496

## Resets
None

## Next
None; Review fix slice 2 is complete.

## Open issues and deviations
- Core and ruleset 14-day dependency look-ahead (2026-12-24) initially flagged transitive dependency http_parser 4.1.2 behind 4.1.3 (published 2026-12-10); because pubspec.lock is untracked in core and ruleset, running local dart pub upgrade resolved it without touching pubspec.yaml or any pin.
- This gh CLI version does not expose attempt in gh run list --json or gh run view --json, so run attempts are verified via gh api repos/.../actions/runs/<id>.
- SRD 5.1 source text does not contain Allosaurus, Ankylosaurus, or Pteranodon (they appear only in SRD 5.2.1 on pages 344 and 359); they were placed under 5.2.1 in KNOWN_PRESENT and Allosaurus/Ankylosaurus were reclassified as other-edition.
- SRD 5.1 lists the Halfling subrace heading as Lightfoot rather than Lightfoot Halfling; KNOWN_PRESENT checks Lightfoot in 5.1 and Lightfoot Halfling is reclassified as other-edition pointing to Lightfoot.
Run 48831648505 cause: dynamic_ratchet_test.dart required lowering kDynamicCeiling from 981 to 973 after deleting CrdtOrSetDto.fromMap and CrdtLwwRegisterDto.fromMap; fixed by d7ea3bddfda08ecfad0f084ce567a06fa569c595
Run 48832962494 cause: notes-shas failed because the prior failure on 7230265e115b2411cb08e69dc22959815784c0e1 was not yet disclosed in notes/review_fix_slice_2_progress.md; fixed by 1f705428f424eefe21c53f7ab6446785ca2d1b09
Run 48843417732 cause: static Future _writeTail in CharacterRosterStore leaked across testWidgets FakeAsync zones and synchronized 3.6.1+2 fell behind 3.6.1+3; fixed by 80a23948a45ed60a930ba5856de0545b512db59c
Run 49414940067 cause: CharacterRosterStore failed Source Bar K (catch (_)), Collaborator Hygiene Rule 1 (nullable static field), MissingPluginException on unmocked SharedPreferences, and stale codebase_map.md; fixed by 361a1bbed10f53f11fb20a6cbeed874ed5c09d4c
Run 49422371496 cause: Step 5 commit failed di_graph_law_test (missing AppRestartPort probe), campaign_record_ownership_source_bar_test (boxCampaignProfiles reference in local_storage_inventory.dart), and service_locator_bars_test (direct injection_container imports and collaborator ?? defaults in app_backup_service.dart and settings_screen.dart); fixed by 2ead2f47c5d41363822eaa3fa82cb75308198524
