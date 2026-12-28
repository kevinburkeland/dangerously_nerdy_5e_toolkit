# Network slice 8 progress notes
Status: IN PROGRESS
Start heads: core 23896e0619f6bc3173a1c89378b0e86ab6b1d4b0, ruleset 43b1bfc1d52903fb72442ffdf2a1aed7f31bf072, app d07ffd051e725dc4ac2765c6b9b556743a6997d9
Last pushed heads (CI green): core 9c4181ed855eec0042a59a5de2d1e9bd52e24e03, ruleset 341a2b627eaf1f5f5529156c2b6cdc9217addaa6, app b6dab3e9c5c43518871af9a0bf86c3e4aee62dd9
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 750020439625bcf2c7556f26e8e09d66423e36f9
Fix ids: 1.1 1.2 1.3 1.4 1.5 1.6 2.1 2.2 2.3 3.1 3.2 3.3 3.4 3.5 4.1 4.2 4.3 4.4 4.5 5.1 5.2 5.3 5.4 5.5
Mutation ids: D1 T1 W1 H1 C1 S1 F1 V1 R1

## Fix titles
Fix 1.1: Retire net7
Fix 1.2: The dependency check names a new transitive package plainly
Fix 1.3: The npm exception rows are renewed or cleared
Fix 1.4: A look-ahead run of the dependency check
Fix 1.5: CI checks this slice's fixture commits from its start head
Fix 1.6: A red run after a slice closed belongs to the next slice
Fix 2.1: The wire map equals the local map minus the notes for every field
Fix 2.2: Signal and relay times come from network time
Fix 2.3: The mutation table for this slice is committed
Fix 3.1: One join secret type and one room id derivation
Fix 3.2: New rooms get a join secret and a derived id
Fix 3.3: The join secret is stored only on this device
Fix 3.4: The server creates new rooms only at derived ids
Fix 3.5: The join secret never leaves this device
Fix 4.1: One invite link format with one builder and one reader
Fix 4.2: Opening an invite link opens the right dialog and clears the address bar
Fix 4.3: The join fields accept an invite or an existing old code and nothing else
Fix 4.4: Copy invite link replaces copy room code for new rooms
Fix 4.5: The boot smoke test opens an invite link and nothing leaks
Fix 5.1: Room codes are shown on screen in one way only
Fix 5.2: Streamer mode hides room codes and passkeys behind a reveal
Fix 5.3: The site sends Referrer-Policy no-referrer
Fix 5.4: The privacy policy and docs say how invites work
Fix 5.5: Kevin's deploy and console list is written down

## Steps
- [x] Step 1 Retire, dependency check and fixture baseline: core 9c4181ed855eec0042a59a5de2d1e9bd52e24e03 run 52026037975, ruleset 341a2b627eaf1f5f5529156c2b6cdc9217addaa6 run 52026045527, app 16e6481c50ef8ee2554478598e441af7ac2b0178 run 52028557857
- [x] Step 2 Wire map law and network time: app 634a7af9526fc9d9864ec478035136ce462dfc28 run 52034468829
- [x] Step 3 Join secret and derived room id: app 17627ff84eedd65b031fac625e3ed65b2a9c4032 run 52039559898
- [x] Step 4 Invite links: app b6dab3e9c5c43518871af9a0bf86c3e4aee62dd9 run 52407104882
- [ ] Step 5 Streamer mode and docs
- [ ] Step 6 Mutations and report

## Fix checklist
Fix 1.1 done: [Retire net7] Verified zero net7 branches in core and ruleset, retired seven net7 branches in app via scripts/retire_mutation_branches.sh producing archive commit 16e6481c50ef8ee2554478598e441af7ac2b0178 run 52028557857 and seven archive tags, leaving zero remote mutation branches across all three repos.
Fix 1.2 done: [The dependency check names a new transitive package plainly] Added clear new-transitive-package error for current null in shared scripts/check_dependencies.py and self-tests in scripts/test_check_dependencies.sh across all three repos, upgraded pubspec.yaml and pubspec.lock (hive_ce_flutter 2.6.4, jni 1.3.0, jni_util 1.0.1, cli_util 0.6.2), and verified dispatched dependencies.yml 9e9b9fd647c341d4f66268765040f176323c4638 run 52027841613 green.
Fix 1.3 done: [The npm exception rows are renewed or cleared] Audited all five N4 rows in dependency_exceptions.tsv against firestore_rules_test/package.json; cleared @grpc/grpc-js, updated playwright (1.66.1), @opentelemetry/core (2.12.2), and tar (8.2.1), and renewed the four remaining N4 rows to 2027-01-25 while keeping firebase-tools at 15.40.0 for Java 21 compatibility.
Fix 1.4 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2027-01-09) across all three repos; updated Dart SDK to 3.14.4 and dart-lang/setup-dart to v1.9.0 in core and ruleset workflows (both pass) and updated Flutter to 3.50.4 in app pubspec.yaml (only firebase-tools 15.40.0 remains behind 16.0.1 due to Java 25 requirement).
Fix 1.5 done: [CI checks this slice's fixture commits from its start head] Updated Verify Fixture Commits in core .github/workflows/ci.yml, ruleset .github/workflows/ci.yml, and app .github/workflows/release.yml to --slice net8 with each repo's Network slice 8 start head.
Fix 1.6 done: [A red run after a slice closed belongs to the next slice] Added Rule A (closed slice cutoff at closing commit time) and Rule B (next slice discloses post-close runs on start heads with frozen set of existing notes files) to scripts/check_notes_shas.py and self-tests in scripts/test_check_notes_shas.sh leaving notes/network_slice_7_progress.md unchanged.
Fix 2.1 done: [The wire map equals the local map minus the notes for every field] Added 100-seed equivalence and key-coverage law plus stored-format and DM-backup fixture checks and both controls in test/infrastructure/dtos/campaign_sync_payload_equivalence_law_test.dart.
Fix 2.2 done: [Signal and relay times come from network time] Required int Function() nowMs on FirebaseSignalingAdapter and FirebaseFallbackAdapter wired to ClockSyncService.currentNetworkTimeMs in lib/infrastructure/di/injection_container.dart for all signal/relay writes and listener thresholds, added adapter clock tests and firestore_rules_test/test/network_slice_8_fast_clock.test.js.
Fix 2.3 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_8.tsv with all nine app mutation rows (D1, T1, W1, H1, C1, S1, F1, V1, R1) and verified scripts/test_check_mutation_outputs.sh passes.
Fix 3.1 done: [One join secret type and one room id derivation] Added lib/domain/utils/join_secret.dart with JoinSecret and isDerivedRoomId using HMAC-SHA256 key dn5e-room-id-v1, known-answer and 100-seed law tests in test/domain/utils/join_secret_test.dart, and regex parity bar in test/infrastructure/compliance/derived_room_id_rules_regex_test.dart.
Fix 3.2 done: [New rooms get a join secret and a derived id] Deleted CryptoUtils.generateRoomCode and DiceRoomService.generateRoomCode, updated PartyRoomService.createCampaign and JoinCreateRoomDialog to generate JoinSecret and derived room ids, added joinCampaignBySecret and DiceRoomService.joinRoomBySecret, and added test/infrastructure/party/join_secret_room_creation_test.dart.
Fix 3.3 done: [The join secret is stored only on this device] Added optional JoinSecret field to lib/domain/models/party/campaign_membership.dart and persisted dice_room_persisted_join_secret in lib/infrastructure/services/dice_room_service.dart while keeping legacy reads intact and extending test/infrastructure/persistence/personal_backup_round_trip_law_test.dart.
Fix 3.4 done: [The server creates new rooms only at derived ids] Tightened rooms create in firestore.rules to require derived ROOM-<26> ids, added firestore_rules_test/test/network_slice_8_room_ids.test.js, updated golden lobby fixtures via Fixture change commit 014258b5da84e6f14c28d8ed3d2e57f909448045 and fixture_change_allowlist.tsv, and seeded legacy create tests with rules disabled.
Fix 3.5 done: [The join secret never leaves this device] Added JOIN- redaction to LoggingService.sanitizeMessage in lib/infrastructure/services/logging_service.dart, updated test/infrastructure/services/logging_service_test.dart, and added 100-seed test/infrastructure/party/join_secret_never_leaves_device_law_test.dart with control.
Fix 4.1 done: [One invite link format with one builder and one reader] Added lib/domain/invite_link.dart with InviteLink.build and InviteLink.tryParse, 100-seed law with control in test/domain/invite_link_law_test.dart, and repo-text check in test/infrastructure/compliance/invite_link_source_bar_test.dart.
Fix 4.2 done: [Opening an invite link opens the right dialog and clears the address bar] Added lib/application/services/invite_url_port.dart, lib/application/services/startup_invite_handler.dart, and lib/infrastructure/adapters/browser_invite_url_adapter.dart, wired required InviteUrlPort in lib/main.dart (Option 1 before WidgetsFlutterBinding.ensureInitialized) and lib/presentation/common/landing_startup_invite.dart, and added test/application/services/startup_invite_handler_test.dart.
Fix 4.3 done: [The join fields accept an invite or an existing old code and nothing else] Updated lib/presentation/widgets/party/campaign_dialogs/join_campaign_dialog.dart and lib/presentation/widgets/dialogs/join_create_room_dialog.dart to parse invite links and secrets, verify typed old dice room codes against the server, and added test/presentation/widgets/party/invite_join_dialogs_test.dart.
Fix 4.4 done: [Copy invite link replaces copy room code for new rooms] Added lib/presentation/widgets/party/copy_room_invite.dart, updated room_banner_widget.dart, party_room_screen.dart, create_campaign_dialog.dart, join_create_room_dialog.dart, and share_dm_passkey_dialog.dart, and added test/presentation/widgets/party/copy_room_invite_test.dart.
Fix 4.5 done: [The boot smoke test opens an invite link and nothing leaks] Extended firestore_rules_test/boot_smoke.mjs with the invite smoke check verifying join dialog opening, cleared address bar, zero leaked requests or console logs, and both PASS lines in CI.

## Mutation branches
None

## Red runs on main
d07ffd051e725dc4ac2765c6b9b556743a6997d9 red run 50817689214
ad66fbf7becaa4351f9f696c768f839c332d3e2c red run 52026557985
28cf35961a8a7db2430c22738371de6a8783efb8 red run 52038003372
8243d8e76a650e811e86cd2be721720c29036ae0 red run 52042925170

## Resets
- Step 4: saved interrupted uncommitted Step 4 CI-fix edits to step_4_interrupted.diff, step_4_interrupted_status.txt, and step_4_interrupted_landing_startup_invite.dart in the outputs folder and reset app working tree to origin/main (8243d8e76a650e811e86cd2be721720c29036ae0) on resume.

## Next
Begin Step 5 by adding RoomCodeLabel and roomCodeText with the presentation source bar, adding Streamer mode and passkey masking, adding Referrer-Policy no-referrer, updating the privacy policy and docs, and writing the deploy guide.

## Open issues and deviations
- Step 1: The outputs folder did not exist at start and was created before writing workspace_check.txt.
- Step 1: Updated local Flutter checkout from 3.50.3 to 3.50.4 to match the Fix 1.4 14-day look-ahead update in pubspec.yaml.
- Step 1: Set renewed N4 review_by dates in dependency_exceptions.tsv to 2027-01-25 rather than 2027-02-01 because check_dependencies.py enforces a 30-day maximum window for N4 rules from 2026-12-26 (the prompt says "If the checker rejects a row, fix the row, not the checker.").
- Step 1: Kept firebase-tools at 15.40.0 rather than 16.0.1 because firebase-tools 16 requires Java 25+ while CI and the local machine run Java 21; today's dependency check passes (10 days old, within 14-day grace) while the 14-day look-ahead (2027-01-09) flags N1 for firebase-tools 15.40.0 until JDK 25 is installed locally and configured in release.yml.
- Step 1: Fix 1.6 Rule B matches a predecessor notes file by either its Last pushed heads or its closing commit SHA on HEAD because notes/network_slice_7_progress.md's Last pushed heads names 05d678847a21242be668c2e11cf3c454277454be while its closing commit is d07ffd051e725dc4ac2765c6b9b556743a6997d9.
Run 50817689214 cause: scheduled dependency check failed with schema error on new transitive package cli_util having current null; fixed by ad66fbf7becaa4351f9f696c768f839c332d3e2c
Run 52026557985 cause: updating firebase-tools to 16.0.1 failed Firestore Security Rules Tests because firebase-tools 16 requires Java 25 while CI and local host run Java 21; fixed by 9e9b9fd647c341d4f66268765040f176323c4638
Run 52038003372 cause: dynamic_ratchet_test exceeded kDynamicCeiling (946 vs 944) due to two Map<String, dynamic> parameters in joinCampaignBySecret and _joinCampaignInternal and unbound_collaborator_law_test saw DiceRoomService.joinRoom delegating _requireTransport to _joinRoomInternal; fixed by 41eb95de8d5bcbe37834ebfeb617ba63419fc64c
Run 52042925170 cause: landing_screen.dart grew past its 1568-line big-file ratchet, join_create_room_dialog.dart imported injection_container.dart and room_banner_widget.dart added a ?? CampaignRegistryService() default exceeding service_locator_bars_test ceilings, async copyRoomInvite delayed the confirmation snackbar, and three widget tests still asserted the old Room Code label; fixed by 1f0764214637eb172065758df8c8a8e7fb55c9ab
