# Network slice 3 progress notes
Status: COMPLETE
Start heads: core 07a3d4db0bef763b059453d79ae3d8d69e66f4ce, ruleset 191c60595814eb320b199871d11bd0d598f8418b, app 4fc415acefedf42f1396e4c571eca15f3045a55e
Last pushed heads (CI green): core 38660fb4a33c09df4a37c7437f885fd82ab33586, ruleset 25ded4ad804050f36e928dae683875301d32dde6, app 3a07c8a7846333106d04fc613b62bf2a90463a2f
Pins now: ruleset -> core 38660fb4a33c09df4a37c7437f885fd82ab33586; app -> core 38660fb4a33c09df4a37c7437f885fd82ab33586, ruleset 25ded4ad804050f36e928dae683875301d32dde6
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 3.1 3.2 3.3 4.1 4.2 4.3 4.4 4.5 4.6 4.7 5.1 5.2 5.3 5.4 5.5
Mutation ids: O3 L1 P1 P2 P3 C1 W1 N1 T1

## Fix titles
Fix 1.1: Retire net2
Fix 1.2: A look-ahead run of the dependency check
Fix 1.3: CI checks this slice's fixture commits from its start head
Fix 2.1: The offer time is recorded when this device creates the connection
Fix 2.2: The WebRTC adapter's offer timeout is required
Fix 2.3: The legacy load law waits for pending writes before each snapshot
Fix 3.1: Party status is a synced field of the campaign in core
Fix 3.2: The ruleset and the app pin the new core
Fix 3.3: The app stores, merges and checks the clock of party status
Fix 4.1: A status entry is shown only if its raw fields pass a check
Fix 4.2: Character status is written to the synced campaign, not to Firestore
Fix 4.3: Party screens read status from the synced campaign and update when it changes
Fix 4.4: Removing a character from the roster removes its status
Fix 4.5: The room record no longer carries character status or sheets
Fix 4.6: A full sheet that is not on this device shows a note
Fix 4.7: No app code writes character status keys to Firestore
Fix 5.1: A two-device test for status, without Firestore
Fix 5.2: Real-browser tests for status over WebRTC, a late joiner and the relay
Fix 5.3: The docs say where character status travels now
Fix 5.4: The privacy page says character status is no longer stored in Firestore
Fix 5.5: The mutation table for this slice is committed

## Steps
- [x] Step 1 Retire, look-ahead and fixture check baseline: core a160c6b6256a5709c288af92e381f3246139c486 run 47716490620, ruleset 3f2335d8565932e976f1d69d709fdcf2db0c4919 run 47716508446, app 764321b3005b657e36ec46154b24a2d7413b4fc0 run 47716993718
- [x] Step 2 Stuck first offer and the legacy load law flake: app 47452f0a0241f6ab9cbee0fa5913fbe40a60b73e run 47730871436
- [x] Step 3 Party status in core and its storage: core 38660fb4a33c09df4a37c7437f885fd82ab33586 run 47731798333, ruleset 25ded4ad804050f36e928dae683875301d32dde6 run 47732077162, app 8574152f19b342d2055946a9cd2c1ec3016f01de run 47732798364
- [x] Step 4 Status moves off Firestore: app 3738c4d9a32b643c9b102996c1ea12f45d262ffc run 47738064380
- [x] Step 5 Cross-device tests, docs, privacy page and mutation table: app 3a07c8a7846333106d04fc613b62bf2a90463a2f run 47740483344
- [x] Step 6 Mutations and report (9 mutation branches pushed and verified; no main code changes)

## Fix checklist
Fix 1.1 done: [Retire net2] Verified zero net2 mutation branches in core and ruleset, and retired all net2 mutation branches in app with archive tags and mutations/MANIFEST.tsv via scripts/retire_mutation_branches.sh.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-20) across all three repos; updated target CI Dart SDK to 3.14.2 in core and ruleset workflows, updated pubspec.yaml (Flutter 3.50.2, file_picker ^13.5.0), pubspec.lock, firestore_rules_test/package.json (glob 14.0.8, tar 8.1.4), firestore_rules_test/package-lock.json, and dependency_exceptions.tsv in app.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated Verify Fixture Commits workflow steps in core, ruleset, and app (.github/workflows/release.yml) to --slice net3 from each repo's Network slice 3 start head.
Fix 2.1 done: [The offer time is recorded when this device creates the connection] Recorded _localOfferStartedAtMs when storing _peerConnections in lib/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart before createOffer/sendOffer can throw, with failed sendOffer and createOffer example tests in test/infrastructure/adapters/webrtc_mesh_adapter_test.dart.
Fix 2.2 done: [The WebRTC adapter's offer timeout is required] Made WebRtcMeshAdapter.offerTimeout a required named parameter with no default and passed TransportTimings.defaultOfferTimeout in test/infrastructure/adapters/webrtc_mesh_adapter_test.dart, test/infrastructure/adapters/webrtc_loopback_test.dart, and test/application/cascading_transport_router_test.dart.
Fix 2.3 done: [The legacy load law waits for pending writes before each snapshot] Added DebouncedStorageService.defaultDebounceDuration in lib/infrastructure/persistence/debounced_storage_service.dart, flushed pending writes in test/infrastructure/legacy/legacy_fixture_support.dart takeSnapshot, and added the LB1 debounce stability check in test/infrastructure/legacy/legacy_load_law_test.dart.
Fix 3.1 done: [Party status is a synced field of the campaign in core] Added partyStatus CrdtOrSet<String>, maxPartyStatusSlugLength (128), maxPartyStatusLength (262144), withPartyStatus/withoutPartyStatus/partyStatusOf, and HLC extraction in core lib/models/campaign_profile.dart and lib/models/aggregate_hlc_extractor.dart with unit and randomized join law tests.
Fix 3.2 done: [The ruleset and the app pin the new core] Re-pinned vtt_engine_core (38660fb4a33c09df4a37c7437f885fd82ab33586) in ruleset pubspec.yaml and both vtt_engine_core and vtt_ruleset_dnd5e (25ded4ad804050f36e928dae683875301d32dde6) in app pubspec.yaml.
Fix 3.3 done: [The app stores, merges and checks the clock of party status] Added partyStatus_crdt serialization in lib/infrastructure/dtos/campaign_profile_dto.dart, per-field fault-isolated merge in lib/application/services/room_state_reconciliation_service.dart, and futureTimestampViolations check in lib/infrastructure/persistence/dm_backup_service.dart with DTO, reconcile law, and backup tests.
Fix 4.1 done: [A status entry is shown only if its raw fields pass a check] Added lib/infrastructure/party/character_status_limits.dart and lib/infrastructure/party/character_status_codec.dart (encodeCharacterStatus and strict checkCharacterStatus) with 330-seed law and max-limits test in test/infrastructure/party/character_status_check_law_test.dart.
Fix 4.2 done: [Character status is written to the synced campaign, not to Firestore] Added lib/application/services/character_status_writer.dart (writeCharacterStatus) and updated lib/infrastructure/party/party_room_service.dart so updateCharacterTelemetry, linkCharacterToCampaign, and joinCampaign write status into CampaignProfile.partyStatus with zero Firestore status writes.
Fix 4.3 done: [Party screens read status from the synced campaign and update when it changes] Updated lib/infrastructure/party/party_room_service.dart to build validated partyTelemetry from CampaignProfile.partyStatus, log refused entries once per slug and value, and rebuild streamSession when the active profile for that room changes.
Fix 4.4 done: [Removing a character from the roster removes its status] Updated removeCharacterFromRoster and updateCharacterRoster in lib/infrastructure/party/party_room_service.dart to apply withoutPartyStatus in the same updateProfile transform.
Fix 4.5 done: [The room record no longer carries character status or sheets] Removed partyTelemetry and sharedCharacters from lib/domain/models/party/party_room_lobby.dart (ignoring them in fromMap), removed sharedCharacters from lib/domain/models/party/party_session_state.dart, updated lobby golden fixtures via fixture_change_allowlist.tsv, and lowered kDynamicCeiling to 982.
Fix 4.6 done: [A full sheet that is not on this device shows a note] Replaced sharedCharacters sheet fallbacks in lib/presentation/widgets/party_room/party_active_character_banner.dart and lib/presentation/widgets/party/campaign_dialogs/manage_party_roster_dialog.dart with the SnackBar note and added widget tests in test/presentation/widgets/party/remote_character_sheet_note_widget_test.dart.
Fix 4.7 done: [No app code writes character status keys to Firestore] Added repo-text source bar and self-check in test/infrastructure/compliance/no_firestore_character_status_keys_bar_test.dart with the three allowlisted legacy-read files.
Fix 5.1 done: [A two-device test for status, without Firestore] Added test/application/services/two_device_status_sync_test.dart verifying link, HP/condition update, and roster removal sync across two PartyRoomService replicas without Firebase.
Fix 5.2 done: [Real-browser tests for status over WebRTC, a late joiner and the relay] Added test/infrastructure/services/party_status_p2p_browser_test.dart (TS1-TS3) and registered it in the Chrome CI job in .github/workflows/release.yml.
Fix 5.3 done: [The docs say where character status travels now] Updated docs/ARCHITECTURE.md for rooms/{roomCode} legacy status fields, Open Player Writing, and synced CampaignProfile.partyStatus.
Fix 5.4 done: [The privacy page says character status is no longer stored in Firestore] Updated PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md (byte-identical) with the exact section B room record and character status wording.
Fix 5.5 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_3.tsv with all nine Network slice 3 mutations (O3, L1, P1, P2, P3, C1, W1, N1, T1).

## Mutation branches
mutation/net3-o3 084f6e585439d2bf78444febe4c82e7c30c19870
mutation/net3-l1 6d90d8113d9412c21febebf6efe37f201884bf4e
mutation/net3-p1 f5ae2987668a461a10391b3760db800be35f1711
mutation/net3-p2 30c6058a32ecf29ec09b4b39207845ca6e359212
mutation/net3-p3 09469f8e33dfbb69bb2e299e03c006eb4fcc7be5
mutation/net3-c1 7ef0d4e6a70ff733c7c15cb891f63809495badd5
mutation/net3-w1 61f8faa3cd598cac4c73d983fc1dbc12cf14c2a3
mutation/net3-n1 eef723f61ddb1c274faef14071f3cc52e37a07f1
mutation/net3-t1 170f723049f8116ab40efcbee6f95175e3d62f08

## Red runs on main
867f0f50941f03f27fe98adab6a19750bfd21496 red run 47737140326

## Resets
None

## Next
Network slice 3 is complete.

## Open issues and deviations
Run 47737140326 cause: party_room_service.dart shrank from 3604 to 3588 lines (tripping big_file_ratchet_test.dart) and new Step 4 files required refreshing .agents/rules/codebase_map.md (tripping docs_truth_test.dart DT4); fixed by d489d56f3aca3a7022a7af5fec0dd6d98b6c4fa5
- Step 1: Updated local Flutter checkout from 3.50.1 to 3.50.2 (Dart 3.14.2) to match the Fix 1.2 14-day look-ahead update in pubspec.yaml.
- Step 1: Local gh CLI does not accept attempt in gh run view/list --json, so saved CI run records omit the attempt field from --json.
