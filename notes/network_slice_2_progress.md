# Network slice 2 progress notes
Status: IN PROGRESS
Start heads: core b410cdf3c846beffbe5a30d2879aa0501ea8c44b, ruleset 89bd99ffde4f6f31687a117e90f469cd141c63d7, app ff040eec98d03282906adc06ddcfbc9c6a847742
Last pushed heads (CI green): core 55e93950a3bee3127c4fe0b7e77c15c6efb12f93, ruleset 34a05621d32c8749cfb996ee9ad456f071011e69, app 7591408c7891b7b52473eae53eb5ed1221970412
Pins now: ruleset -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66; app -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66, ruleset 044a6989977f3a626ad4de5bc9c0c9dd453c16c8
Fix ids: 1.1 1.2 2.1 2.2 2.3 3.1 3.2 3.3 4.1 4.2 4.3 4.4 5.1 5.2 5.3 5.4 6.1 6.2 6.3 6.4
Mutation ids: O1 O2 X1 X2 A1 A2 A3 H1 H2 H3

## Fix titles
Fix 1.1: Retire net1
Fix 1.2: A look-ahead run of the dependency check
Fix 2.1: Allowlist rows and fixture change subjects name their slice
Fix 2.2: An allowlist row can be used by one commit only
Fix 2.3: CI checks this slice's commits from its start head
Fix 3.1: An unanswered offer is dropped after a named timeout
Fix 3.2: The WebRTC adapter's clock is required
Fix 3.3: A real-browser test for a pair whose signaling was lost without a rejoin
Fix 4.1: A remote roll is accepted only if its raw fields pass a check
Fix 4.2: A remote roll for another room, from the future or too old is refused
Fix 4.3: Dice rolls no longer read or write the Firestore rolls collection
Fix 4.4: The dice service reads time through a clock it is given
Fix 5.1: A roll history message in core
Fix 5.2: The ruleset and the app pin the new core
Fix 5.3: Each device sends its recent rolls when a new peer becomes reachable
Fix 5.4: A received roll history is checked roll by roll and shown once
Fix 6.1: Real-browser tests for rolls over WebRTC, a late joiner and the relay
Fix 6.2: The docs say where dice rolls travel now
Fix 6.3: The privacy page says dice rolls are no longer stored in Firestore
Fix 6.4: The mutation table for this slice is committed

## Steps
- [x] Step 1 Retire and look-ahead: core 4ab3e7ad37e1920b57daaf754a8116e3651d9fae run 47441598489, ruleset f92d228748f801b71dc11b5a3f945fe059ec6cfc run 47441602582, app 7aa5fb5c690e81d3e1c83695c22ea64f5379649b run 47442274231
- [x] Step 2 Fixture allowlist rows name their slice: core 55e93950a3bee3127c4fe0b7e77c15c6efb12f93 run 47444328979, ruleset 34a05621d32c8749cfb996ee9ad456f071011e69 run 47444332678, app 576fec459273977c7764808b823a1e163a05dda0 run 47444340316
- [x] Step 3 Stale offers and the WebRTC clock: app 34d9bf65ef4f78dfff5878065d33a56063203a58 run 47446363641
- [x] Step 4 Dice rolls leave Firestore: app 7591408c7891b7b52473eae53eb5ed1221970412 run 47450374344
- [ ] Step 5 Roll history for late joiners
- [ ] Step 6 Real-browser tests, docs, privacy page and mutation table
- [ ] Step 7 Mutations and report

## Fix checklist
Fix 1.1 done: [Retire net1] Retired all net1 mutation branches across core (0), ruleset (4), and app (20) with archive tags and CHANGELOG.md updates.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-18), upgraded local pub resolutions in core and ruleset (shelf_packages_handler 3.0.3, shelf_static 1.2.1), and upgraded pubspec.lock in app (url_launcher_windows 3.1.7, xml 7.2.0).
Fix 2.1 done: [Allowlist rows and fixture change subjects name their slice] Updated scripts/check_fixture_commits.py and scripts/test_check_fixture_commits.sh (FC1-FC17) across all three repos for 4-column slice rows, slice-scoped subjects, and --slice enforcement, and migrated fixture_change_allowlist.tsv.
Fix 2.2 done: [An allowlist row can be used by one commit only] Added rule 8 single-use allowlist row tracking in scripts/check_fixture_commits.py with FC13 self-test across all three repos.
Fix 2.3 done: [CI checks this slice's commits from its start head] Updated Verify Fixture Commits workflow steps in core, ruleset, and app to --slice net2 from each repo's Network slice 2 start head.
Fix 3.1 done: [An unanswered offer is dropped after a named timeout] Added TransportTimings.offerTimeout (15s) and FirebaseSignalingAdapter.defaultSlidingTtlMs (60000ms), dropped unanswered local offers after offerTimeout in lib/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart, and added timings and example tests.
Fix 3.2 done: [The WebRTC adapter's clock is required] Made WebRtcMeshAdapter.nowMs required with no DateTime.now fallback, injected it via lib/infrastructure/di/injection_container.dart, and updated all test constructions.
Fix 3.3 done: [A real-browser test for a pair whose signaling was lost without a rejoin] Added node blocking to test/test_doubles/loopback_signaling.dart and browser test TB5 to test/infrastructure/adapters/transport_fallback_browser_test.dart.
Fix 4.1 done: [A remote roll is accepted only if its raw fields pass a check] Added lib/application/rules/dice/dice_roll_limits.dart and lib/application/rules/dice/remote_roll_validator.dart, wired into RoomSyncPayloadMapper with 330-seed law in test/application/rules/dice/remote_roll_validator_law_test.dart.
Fix 4.2 done: [A remote roll for another room, from the future or too old is refused] Added roomCode, maxRollFutureSkew, and rollHistoryWindow checks with dead-letter reporting in lib/application/services/room_sync_orchestrator.dart and example tests.
Fix 4.3 done: [Dice rolls no longer read or write the Firestore rolls collection] Removed Firestore rolls write and snapshot listener from lib/infrastructure/services/dice_room_service.dart, lowered kDynamicCeiling to 1004, and added P2P/cache tests.
Fix 4.4 done: [The dice service reads time through a clock it is given] Made nowMs required on DiceRoomService.bind and DiceRoomService.configure, injected it in lib/infrastructure/di/injection_container.dart, and removed all DateTime.now() calls from dice_room_service.dart.

## Mutation branches
None

## Red runs on main
b2bcd2aa64757812b8ed8b10c3e1c07a43a10db5 red run 47448310984
be80f70aceb970f7e1458a3dccf8de9edf9795ac red run 47449277199

## Resets
None

## Next
Finish Step 5 in the app repo by re-pinning core and ruleset, implementing dice_roll_history serialization, parsing, Trigger A/B/C history sends with relay size cap, and batch roll ingestion.

## Open issues and deviations
Run 47448310984 cause: removing Firestore Map<String, dynamic> from dice_room_service.dart lowered kDynamicCeiling from 1006 to 1004, and adding lib/application/rules/dice required updating docs/ARCHITECTURE.md and .agents/rules/codebase_map.md; fixed by be80f70aceb970f7e1458a3dccf8de9edf9795ac
Run 47449277199 cause: Notes SHA Verification failed because the prior Step 4 red run was not yet disclosed in notes/network_slice_2_progress.md; fixed by 4dcda290be8653a789a60a3ec8d0e1dcffbca0ab
