# Network slice 7 progress notes
Status: COMPLETE
Start heads: core 497d4282adc1f767aad9d0f21db810362a1ddc98, ruleset 7fe337a9338f5df80f3078c9c489d00771fb5729, app f814fa16bf8bd3f0743f00b37f808efaf09c411b
Last pushed heads (CI green): core 23896e0619f6bc3173a1c89378b0e86ab6b1d4b0, ruleset 43b1bfc1d52903fb72442ffdf2a1aed7f31bf072, app 05d678847a21242be668c2e11cf3c454277454be
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 2.4 3.1 3.2 3.3 3.4 3.5 4.1 4.2 4.3 4.4 4.5 4.6
Mutation ids: L1 O1 N1 K1 R1 E1 P1

## Fix titles
Fix 1.1: Retire rfix2
Fix 1.2: A look-ahead run of the dependency check
Fix 1.3: CI checks this slice's fixture commits from its start head
Fix 2.1: No log call depends on whether a sink is installed
Fix 2.2: The wipe's blob store and restart port are required
Fix 2.3: The Delete dialog says it deletes only your data on this device
Fix 2.4: The mutation table for this slice is committed
Fix 3.1: Every use of the campaign record is listed with its audience
Fix 3.2: The sync wire has its own type with no notes
Fix 3.3: Notes that arrive from another device are ignored
Fix 3.4: A law shows no DM note ever reaches the wire
Fix 3.5: The notes box and the docs say the notes stay on this device
Fix 4.1: Relay messages need a room, known keys and a short life
Fix 4.2: Signals need a room, known keys and a short life
Fix 4.3: A hosted room's lobby changes need the host proof
Fix 4.4: The relay and signal listeners are bounded
Fix 4.5: The privacy policy and trust model say what the server keeps
Fix 4.6: Kevin's deploy and console list is written down

## Steps
- [x] Step 1 Retire, look-ahead and fixture baseline: core 23896e0619f6bc3173a1c89378b0e86ab6b1d4b0 run 49640471489, ruleset 43b1bfc1d52903fb72442ffdf2a1aed7f31bf072 run 49640475420, app e47bd432593dc7b289256c004d043ce8518e344b run 49642857602
- [x] Step 2 No silent logging and the Delete dialog: app 7e85ab85931cf76823d2f8602145cb0ffd5c7343 run 49649160529
- [x] Step 3 The DM notes stay on the DM device: app 35937df5c36d39beec7a6bf8a4c7c43a0d204958 run 49945757121
- [x] Step 4 The server refuses junk: app ed365a3c813aeb7e92e45593e9faf1091770b0c0 run 49949672292
- [x] Step 5 Mutations and report: app 05d678847a21242be668c2e11cf3c454277454be run 49952713208

## Fix checklist
Fix 1.1 done: [Retire rfix2] Verified zero rfix2 branches in core and ruleset, retired six rfix2 branches in app via retire_mutation_branches.sh producing archive commit 43179b4f29eb3978e5f12b90268714b00f934e72 run 49640608742 and six archive tags, leaving zero remote mutation branches across all three repos.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-29) across all three repos; updated target CI Dart SDK from 3.14.2 to 3.14.3 in core and ruleset workflows, and updated Flutter (3.50.3), subosito/flutter-action (v2.24.0), pub dependencies (pubspec.yaml and pubspec.lock), firestore_rules_test npm dependencies (package.json, package-lock.json), and dependency_exceptions.tsv in app so all three pass look-ahead.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated Verify Fixture Commits in core .github/workflows/ci.yml, ruleset .github/workflows/ci.yml, and app .github/workflows/release.yml to --slice net7 with each repo's Network slice 7 start head.
Fix 2.1 done: [No log call depends on whether a sink is installed] Added no_silent_logging_bar_test.dart, removed all 5 installedSink guards in app_backup_service.dart and character_roster_store.dart, made logSink required and non-nullable in party_loot_writer.dart, character_status_writer.dart, and legacy_vault_import.dart, added ForwardingLoggingServiceSink in logging_service.dart for party_room_service.dart's 7 call sites, and updated test call sites.
Fix 2.2 done: [The wipe's blob store and restart port are required] Made blobStore required on AppBackupService.clearAllAppData, deleted AppBackupService.configure and its nullable getters, made blobStore and appRestartPort required on SettingsScreen, wired production via resolveAppWipePorts in injection_container.dart and buildProductionSettingsScreen in settings_screen.dart, and added the production-wiring wipe/restart test.
Fix 2.3 done: [The Delete dialog says it deletes only your data on this device] Updated SettingsScreen button, dialog title, three-paragraph body, and confirm button to the exact Fix 2.3 texts, updated settings_delete_and_backup_dialog_test.dart with exact-text and repo-text checks, and left the homebrew bulk deleter button unchanged.
Fix 2.4 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_7.tsv with all 7 app mutation rows (L1, O1, N1, K1, R1, E1, P1) and verified test_check_mutation_outputs.sh passes.
Fix 3.1 done: [Every use of the campaign record is listed with its audience] Audited all CampaignProfileDto call sites (local storage, local snapshots, DM backup, sync wire) and all 19 fields of core CampaignProfile at the pinned SHA.
Fix 3.2 done: [The sync wire has its own type with no notes] Added CampaignSyncPayloadDto without notes fields in campaign_sync_payload_dto.dart and switched RoomSyncPayloadMapper.serializeFullProfileSync to use it, lowering kDynamicCeiling to 944 and INFERENCE_CEILING to 102.
Fix 3.3 done: [Notes that arrive from another device are ignored] Updated RoomSyncPayloadMapper.parsePayload to decode via CampaignSyncPayloadDto.fromMap (stripping notesMarkdown/notesRegister to an empty zero-timestamp register so local notes always win reconciliation while preserving join equivalence), fixed Trigger D reply comparison in room_sync_orchestrator.dart, and updated sync tests that expected notes to sync.
Fix 3.4 done: [A law shows no DM note ever reaches the wire] Added 100-seed dm_notes_never_on_wire_law_test.dart with local-DTO and plain-merge controls, verified failing first and passing after the fix.
Fix 3.5 done: [The notes box and the docs say the notes stay on this device] Updated DmScratchpadAndPurseCard label and helper text with dm_scratchpad_and_purse_card_test.dart, updated dm_dashboard_test.dart, and updated docs/FEATURES.md and docs/ARCHITECTURE.md.
Fix 4.1 done: [Relay messages need a room, known keys and a short life] Tightened relay_messages create in firestore.rules to require exists(roomPath), strict 5-key allowlist, 10-minute future-time cap, and 2-hour expireAt cap, verified by network_slice_7_junk_and_expiry.test.js and firestore_transport_limits_bar_test.dart.
Fix 4.2 done: [Signals need a room, known keys and a short life] Tightened signals create in firestore.rules to require exists(roomPath), strict 9-key allowlist, candidate sub-key validation, 10-minute future-time cap, and required 15-minute expireAt cap while keeping signal delete open, added expireAt (+10 min) to SignalingMessage and signaling_message.json under the fixture protocol, and updated write_sites_and_golden.test.js.
Fix 4.3 done: [A hosted room's lobby changes need the host proof] Audited all room document writes and reads, restricted unproven updates on hosted rooms in firestore.rules to lastUpdated, expiresAt, isStateless, and version (+1 only), added hosted-room lobby key law in network_slice_7_junk_and_expiry.test.js, and updated legacy_shapes_and_privilege.test.js step (g) for hosted rooms.
Fix 4.4 done: [The relay and signal listeners are bounded] Added buildRelayMessagesQuery and buildSignalMailboxQuery with timestamp >= threshold, orderBy(timestamp), and limitToLast(100) in firebase_fallback_adapter.dart and firebase_signaling_adapter.dart, verified by recording-fake test and 150-message emulator query test.
Fix 4.5 done: [The privacy policy and trust model say what the server keeps] Added the 10-minute signal expiry sentence to PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md (byte-identical), extended privacy_policy_truth_test.dart, and updated the Open Player Writing trust model bullet in docs/ARCHITECTURE.md.
Fix 4.6 done: [Kevin's deploy and console list is written down] Committed docs/DEPLOY_NETWORK_SLICE_7.md with the ordered Hosting-first, rules-second, TTL-policy, and App Check/budget-alert checklist.

## Mutation branches
mutation/net7-l1 26b67e8105eb828e2c3e222214b0d72e74bc4676
mutation/net7-o1 3ccd14fc75c4b15b58ef3bed95d8ea5efec9ea12
mutation/net7-n1 ff53880a047575a9f16811d2ae9ddc7bce569989
mutation/net7-k1 90b5acc9fa7532a00468c6060627442d328567fc
mutation/net7-r1 9f996756b4d999651c13719db0d549da429c7b98
mutation/net7-e1 7547ed4f9f0f0f758b42be9b88b2587d85add61e
mutation/net7-p1 9462a36409f984a6cae4a4d4942886e149f917b0

## Red runs on main
343336162a5bf9312075c2c88146833619afd43e red run 49647495324
e13719119eaab337bb07900a267478838c466768 red run 49944174527

## Resets
None

## Next
None; Network slice 7 is complete.

## Open issues and deviations
- Step 1: Updated local Flutter checkout from 3.50.2 to 3.50.3 (Dart 3.14.3) to match the Fix 1.2 14-day look-ahead update in pubspec.yaml.
- Step 1: Inspection for Step 2 showed grep for installedSink in lib/ returns 12 sites besides logging_service.dart (5 guards and 7 pass-throughs in party_room_service.dart), whereas the prompt said "prints 9 lines besides the getter in logging_service.dart" ("5 guards", "4 pass-throughs"). All 12 will be removed in Step 2.
Run 49647495324 cause: big_file_ratchet_test.dart failed because adding buildProductionSettingsScreen grew landing_screen.dart from 1568 to 1578 lines; fixed by 4c9f70355b12c3a3228e119e1850e2db4417fcc3
Run 49944174527 cause: removing local.notesRegister.merge in RoomStateReconciliationService broke reconcileProfileSafely == CampaignProfile.join tests, CampaignSyncPayloadDto triggered Pass 7.1 Source Bar 1 on memberPurses, dm_dashboard_test looked for the old notes label, and sync_liveness_test and map_slice_1_1_active_map_test expected notes to sync over the wire; fixed by 1951df2ede9cb47a6cfdb42248cc1e8cf71c50b6
