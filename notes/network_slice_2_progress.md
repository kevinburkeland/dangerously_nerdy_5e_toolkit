# Network slice 2 progress notes
Status: COMPLETE
Start heads: core b410cdf3c846beffbe5a30d2879aa0501ea8c44b, ruleset 89bd99ffde4f6f31687a117e90f469cd141c63d7, app ff040eec98d03282906adc06ddcfbc9c6a847742
Last pushed heads (CI green): core 07a3d4db0bef763b059453d79ae3d8d69e66f4ce, ruleset 191c60595814eb320b199871d11bd0d598f8418b, app 2ab37a3745e61097f5b06c2f9667c7ff14c5397d
Pins now: ruleset -> core 07a3d4db0bef763b059453d79ae3d8d69e66f4ce; app -> core 07a3d4db0bef763b059453d79ae3d8d69e66f4ce, ruleset 191c60595814eb320b199871d11bd0d598f8418b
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
- [x] Step 5 Roll history for late joiners: core 07a3d4db0bef763b059453d79ae3d8d69e66f4ce run 47449509249, ruleset 191c60595814eb320b199871d11bd0d598f8418b run 47449842133, app a78d3e4791db92eaabd315663f13c5d52ebb4613 run 47702124223
- [x] Step 6 Real-browser tests, docs, privacy page and mutation table: app 1e14efa31e23b41609d9e2f24ee096f8ff4e125c run 47704652264
- [x] Step 7 Mutations and report: app 2ab37a3745e61097f5b06c2f9667c7ff14c5397d run 47707015734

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
Fix 5.1 done: [A roll history message in core] Added DiceRollHistorySyncMessage (with unmodifiable rolls copy and refusedCount) and IRoomSyncPayloadPort.serializeDiceRollHistory in core lib/ports/i_room_sync_payload_port.dart with unit tests and coverage floor update.
Fix 5.2 done: [The ruleset and the app pin the new core] Re-pinned vtt_engine_core (07a3d4db0bef763b059453d79ae3d8d69e66f4ce) in ruleset and both vtt_engine_core and vtt_ruleset_dnd5e (191c60595814eb320b199871d11bd0d598f8418b) in app pubspec.yaml.
Fix 5.3 done: [Each device sends its recent rolls when a new peer becomes reachable] Added IRemoteRollIngestor.recentRolls, RoomSyncPayloadMapper.serializeDiceRollHistory, and Trigger A/B/C roll history broadcast in lib/application/services/room_sync_orchestrator.dart capped to maxRelayPayloadLength with tests (a)-(f).
Fix 5.4 done: [A received roll history is checked roll by roll and shown once] Added per-item checkRemoteRoll parsing in RoomSyncPayloadMapper, context checks in RoomSyncOrchestrator, and single-emission batch DiceRoomService.ingestRemoteRolls with 200-seed law and unit tests.
Fix 6.1 done: [Real-browser tests for rolls over WebRTC, a late joiner and the relay] Added test/infrastructure/services/dice_p2p_browser_test.dart (TD0-TD2) and registered it in the Chrome CI job in .github/workflows/release.yml.
Fix 6.2 done: [The docs say where dice rolls travel now] Updated docs/ARCHITECTURE.md and README.md to document P2P/relay dice roll transport, arrival checks, history sync, and legacy rolls path.
Fix 6.3 done: [The privacy page says dice rolls are no longer stored in Firestore] Updated PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md (byte-identical) with exact section B and collections changes, and updated test/infrastructure/compliance/privacy_policy_truth_test.dart for legacy rolls rule.
Fix 6.4 done: [The mutation table for this slice is committed] Added tool/mutations/network_slice_2.tsv covering O1, O2, X1, X2, A1, A2, A3, H1, H2, and H3.

## Mutation branches
mutation/net2-o1 1667749c445f518ad1bdf51af93407fbae4b0bc4
mutation/net2-o2 d8627729988ec85178e04164dcdccdf6ff49f551
mutation/net2-x1 5ff3a8ac9897bc4f6f5fa766e87e8556648fd33a
mutation/net2-x2 8315829e11d81aef4852586a63fece4fd8f8a324
mutation/net2-a1 0b01400f0153747f7d21cccdf46f4f4f32e7642b
mutation/net2-a2 877415ccdac9a735bcceaae71fb6321afa9d5794
mutation/net2-a3 d3a6c5093285a9bb0665f6e051cdfeaaa70fca37
mutation/net2-h1 29c00bbfdf32c8cddf3fb5aaad53efb3a9250f2b
mutation/net2-h2 993373dde824a45736215e1306cef1c7096f013a
mutation/net2-h3 cedd58c0ae4abe4b0a1751fac2172ef37477ca3a

## Red runs on main
b2bcd2aa64757812b8ed8b10c3e1c07a43a10db5 red run 47448310984
be80f70aceb970f7e1458a3dccf8de9edf9795ac red run 47449277199
a78d3e4791db92eaabd315663f13c5d52ebb4613 red run 47702124223 attempt 1
b94695a1e826dac59ad994076d6578d84d7ed5b9 red run 47703911773
1e14efa31e23b41609d9e2f24ee096f8ff4e125c red run 47704652264 attempt 1

## Resets
None

## Next
Network slice 2 is complete.

## Open issues and deviations
Run 47448310984 cause: removing Firestore Map<String, dynamic> from dice_room_service.dart lowered kDynamicCeiling from 1006 to 1004, and adding lib/application/rules/dice required updating docs/ARCHITECTURE.md and .agents/rules/codebase_map.md; fixed by be80f70aceb970f7e1458a3dccf8de9edf9795ac
Run 47449277199 cause: Notes SHA Verification failed because the prior Step 4 red run was not yet disclosed in notes/network_slice_2_progress.md; fixed by 4dcda290be8653a789a60a3ec8d0e1dcffbca0ab
Run 47702124223 attempt 1 cause: transient async timing flake in EntityFluffService SharedPreferences write during legacy_load_law_test.dart LB1 E6 under runner load (unrelated to Step 5); fixed by a78d3e4791db92eaabd315663f13c5d52ebb4613
Run 47703911773 cause: privacy_policy_truth_test.dart compared PRIVACY_POLICY.md (which dropped rolls per Fix 6.3) against firestore.rules (which keeps the rolls rule until Network slice 5); fixed by 81b27fe7efb492c27922fb9336f5a4a90656cf58
Run 47704652264 attempt 1 cause: transient async timing flake in EntityFluffService SharedPreferences write during legacy_load_law_test.dart LB1 E9 under runner load (unrelated to Step 6); fixed by 1e14efa31e23b41609d9e2f24ee096f8ff4e125c
- Step 6: Updated test/infrastructure/compliance/privacy_policy_truth_test.dart to exclude legacy rolls collection until Network slice 5 removes its Firestore rule, reconciling Fix 6.3 ("The collections line drops rolls") with the rule keeping firestore.rules unchanged.
- Step 7: Fixed scripts/check_mutation_outputs.py on main (with self-tests MO22-MO23 in scripts/test_check_mutation_outputs.sh) because it previously hardcoded mutation/net1-* instead of deriving the slice branch pattern from the mutation table.
- Pre-existing defect observed: EntityFluffService async SharedPreferences writes occasionally race with legacy_load_law_test.dart LB1 Boot 2 snapshots under CI runner load (seen on E6 and E9, unrelated to Network slice 2).
