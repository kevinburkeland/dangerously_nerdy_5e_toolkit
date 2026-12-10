# Network slice 5 progress notes
Status: COMPLETE
Start heads: core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b, app 40cc8eb3ca335e356c1df63ea263a94623238950
Last pushed heads (CI green): core 99e08b3b0df1805d0ba3f1552213fd7322780967, ruleset 88a814d779b3aa76a9f428afeab35733d9656ebc, app fa90324ff032f05bfcecb1e214a0b8e442e47006
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 2.4 2.5 3.1 3.2 3.3 4.1 4.2 4.3 5.1 5.2 6.1 6.2 6.3
Mutation ids: L1 R1 E1 U1 Z1 A1 P1 H1 C1 M1

## Fix titles
Fix 1.1: Retire net4
Fix 1.2: A look-ahead run of the dependency check
Fix 1.3: CI checks this slice's fixture commits from its start head
Fix 2.1: An imported old vault item never beats a real change
Fix 2.2: An imported old roster entry never beats a real change
Fix 2.3: The import skips old events that a full history would drop
Fix 2.4: New party events are stamped in UTC
Fix 2.5: Events dated too far ahead are refused
Fix 3.1: The room record model has no player list
Fix 3.2: No app code writes player names to the room record
Fix 3.3: The two lobby goldens drop the player list
Fix 4.1: The Firestore rules allow only the room record, host proof, signals, relay and the cleanup of old copies
Fix 4.2: Rules tests for the smaller rules
Fix 4.3: The privacy page's collection list matches the rules with no exemption
Fix 5.1: Each device reads the old copies at most once
Fix 5.2: The DM's device deletes the old copies with host proof
Fix 6.1: The docs say what Firestore holds now
Fix 6.2: The privacy page says what Firestore holds now
Fix 6.3: The mutation table for this slice is committed

## Steps
- [x] Step 1 Retire, look-ahead and fixture check baseline: core 99e08b3b0df1805d0ba3f1552213fd7322780967 run 48415113667, ruleset 88a814d779b3aa76a9f428afeab35733d9656ebc run 48415116097, app 6f10b4f9f7048a86883993bdcf93054a952caa18 run 48415119317
- [x] Step 2 Import and event time fixes from Network slice 4: app c44f23e8aa9b1e4cfcccaf916725fca216b9fecb run 48423702799
- [x] Step 3 The room record stops holding player names: app 1d2d00944a512e62d3fadb7fe69cda34912bbd2e run 48426622783
- [x] Step 4 The Firestore rules shrink: app 78b54f15a2602cc4e994c12dc8165de9dce17a67 run 48429503895
- [x] Step 5 Old copies are read once and deleted by the DM's device: app d12d303ae5063c9a9e57c0be72bc29d4c3446099 run 48434793895
- [x] Step 6 Docs, privacy page and mutation table: app 9131c7ef625f0b046268f7e06c325bb7727b4982 run 48437184040
- [x] Step 7 Mutations and report: app fa90324ff032f05bfcecb1e214a0b8e442e47006 run 48440294818

## Fix checklist
Fix 1.1 done: [Retire net4] Retired net4 mutation branches in core and app (ruleset had none) via scripts/retire_mutation_branches.sh, archived patches and tags, and verified zero mutation branches remain.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead in all three repos; updated dev_dependency test floor in core and ruleset pubspec.yaml, updated pubspec.yaml, pubspec.lock, dependency_exceptions.tsv, firestore_rules_test/package.json, and firestore_rules_test/package-lock.json in app, and verified look-ahead passes in all three.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated the fixture commit check step in core, ruleset, and app CI workflows to --slice net5 from each repo's Network slice 5 start head, and added CHANGELOG.md entries.
Fix 2.1 done: [An imported old vault item never beats a real change] Added legacyImportTimestamp using fixed physicalTime 1 and SHA-256 content prefix in legacy_vault_import.dart, removed nextTimestamp from importLegacyVaultAndHistory, and verified with two-device merge tests in legacy_import_and_event_time_test.dart.
Fix 2.2 done: [An imported old roster entry never beats a real change] Updated PartyLedgerLegacyImport.importLegacyLedger in party_ledger_legacy_import.dart to stamp roster adds with fixed low legacyRosterStamp, and verified with late-import removal test.
Fix 2.3 done: [The import skips old events that a full history would drop] Updated importLegacyVaultAndHistory in legacy_vault_import.dart to skip old events sorting at or before the oldest kept event of a full 200-event log and skip updateProfile when nothing survives, verified with repeated-run tests.
Fix 2.4 done: [New party events are stamped in UTC] Updated buildPartyEvent in party_event_helpers.dart and logCampaignEvent in campaign_profile_service.dart to stamp UTC while preserving zone-less PartyEvent.fromMap/toMap round-trips, verified with writer and round-trip tests.
Fix 2.5 done: [Events dated too far ahead are refused] Added kMaxEventFutureSkew and filterIncomingFutureEvents in party_event_filter.dart, exposed PartyLootLimits.maxEventFutureSkew in party_loot_limits.dart, filtered future-dated events in room_sync_orchestrator.dart and legacy_vault_import.dart, and added 300-seed VM/Chrome law future_event_skew_law_test.dart to release.yml.
Fix 3.1 done: [The room record model has no player list] Removed activePlayers from PartyRoomLobby, PartySessionState, AssignLootDialog, and party_loot_item_card.dart while keeping legacy fromMap tolerance, verified by room_record_no_player_list_test.dart.
Fix 3.2 done: [No app code writes player names to the room record] Removed activePlayers Firestore writes from party_room_service.dart and dice_room_service.dart, lowered party_room_service.dart line ratchet to 3440, and added no_firestore_active_players_bar_test.dart.
Fix 3.3 done: [The two lobby goldens drop the player list] Added net5 Fix 3.3 rows to fixture_change_allowlist.tsv, updated golden_firestore_payloads_test.dart, and dropped activePlayers from lobby_hostless.json and lobby_hosted.json in a dedicated fixture change commit.
Fix 4.1 done: [The Firestore rules allow only the room record, host proof, signals, relay and the cleanup of old copies] Shrunk firestore.rules to drop activePlayers, partyTelemetry, and sharedCharacters from allowedLobbyKeys, allow host-proof full removal of legacyLobbyKeys, restrict loot and events to read and host-proof delete, and remove rolls and signaling blocks.
Fix 4.2 done: [Rules tests for the smaller rules] Added 21 emulator rules tests in shrunk_rules_and_old_copies.test.js (including a 400-delete batch with host proof) and updated existing rules tests for the newly denied legacy writes while keeping H8 unchanged.
Fix 4.3 done: [The privacy page's collection list matches the rules with no exemption] Removed legacyRuleOnlyCollections from privacy_policy_truth_test.dart and dropped signaling from the Firestore collections list in PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md.
Fix 5.1 done: [Each device reads the old copies at most once] Added ILegacyCopiesMarkerStore and SharedPrefsLegacyCopiesMarkerStore wired in injection_container.dart and checked in runLegacyCopiesImportAndCleanup so each device reads old Firestore copies at most once, verified by legacy_copies_once_and_dm_delete_test.dart.
Fix 5.2 done: [The DM's device deletes the old copies with host proof] Added legacyRoomDocKeys in party_ledger_legacy_import.dart (allowlisted in no_firestore_active_players_bar_test.dart), added deleteLegacyRoomCopies in room_document_port.dart and firestore_room_document_adapter.dart (400-delete batches plus legacy room key removal with fresh host proof), and orchestrated DM-only cleanup after import in runLegacyCopiesImportAndCleanup.
Fix 6.1 done: [The docs say what Firestore holds now] Updated docs/ARCHITECTURE.md for shrunk rooms/{roomCode} keys, read-once and host-proof delete on loot and events, removed rolls and signaling rules, updated Open Player Writing, and documented UTC events and 5-minute future skew refusal.
Fix 6.2 done: [The privacy page says what Firestore holds now] Applied the exact section B wording updates to PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md and verified byte-identity and privacy truth tests.
Fix 6.3 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_5.tsv covering all 10 mutations (L1, R1, E1, U1, Z1, A1, P1, H1, C1, M1) and verified check_mutation_outputs self-tests pass.

## Mutation branches
mutation/net5-l1 17eaa976efa6b8eb9e370a35d497cf4c0aa24585
mutation/net5-r1 84095e6b3a67646056f1b190e2abe7c3d9e36cdf
mutation/net5-e1 299ecd15f4016914165af11fe1f33e8671ebc19c
mutation/net5-u1 d108ad7364e78c2eff1be4aa4a5a31271bc22568
mutation/net5-z1 6a5fc5b845015e9209ab284802a77b53239cdb73
mutation/net5-a1 eb41a4fdf86e0008be3e9251dd2ec44ede231728
mutation/net5-p1 5268d6e255146751494f8c04d98bee8ab4c310b5
mutation/net5-h1 29fb1fe373df10bdacebc3dec819276b6e6b009d
mutation/net5-c1 7344e1a955930eb03317df959aac976c98fd9c97
mutation/net5-m1 e120975c122e06f49db630fb071769eec4a1f002

## Red runs on main
c2dfb0030010fef02465c79b36cc7d7d6cf795b8 red run 48419693192
378bad58101df8887424a0d5372bc4a844cf2be2 red run 48421202897
716aa836aceb7b0165c7350daa55ad1a2e9b2bd8 red run 48422514787
ca51a85de016388922f4facf01a37a443cb99d29 red run 48433689384

## Resets
None

## Next
Network slice 5 is complete. Final report written to the outputs folder.

## Open issues and deviations
- Core and ruleset pubspec.yaml were updated in Step 1 (dev_dependencies test floor raised to ^1.34.0) because Fix 1.2's 14-day dependency look-ahead reported D6 on test 1.33.0 vs lockfile 1.34.0; lib/ and all git pins remain untouched.
- Local gh CLI does not expose an attempt field in gh run view --json, so run_attempt is recorded separately via gh api alongside the gh run view JSON.
Run 48419693192 cause: unused dayMs local variable in future_event_skew_law_test.dart, party_room_service.dart line count 3483 exceeded ceiling 3476, and direct HybridLogicalClock construction in legacy_vault_import.dart and party_ledger_legacy_import.dart failed Section J static audit; fixed by 378bad58101df8887424a0d5372bc4a844cf2be2
Run 48421202897 cause: notes-shas failed because the earlier red CI failure was not yet disclosed in notes/network_slice_5_progress.md; fixed by b9a0a6d253b251edbbf5eee694b611ab1bfed446
Run 48422514787 cause: notes-shas rejected bare run-id prose in the cause line for the previous red failure; fixed by dec845db0917c042c61ddd93679238f902d40832
Run 48433689384 cause: service_locator_bars_test flagged sl.isRegistered and ?? defaults in party_room_service.dart, di_graph_law_test needed ILegacyCopiesMarkerStore, and dynamic_ratchet_test flagged 6 new dynamic annotations; fixed by 40c5136daf8553bcae5def0b4569967c145f0597
- Added Node TAP subtest failure recognition to scripts/check_mutation_outputs.py with self-tests MO24-MO25 so Firestore rules mutations P1 and H1 validate cleanly under rule 5, and included the parent test name in the Node --test-name-pattern of tool/mutations/network_slice_5.tsv.
