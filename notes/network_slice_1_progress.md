# Network slice 1 progress notes
Status: COMPLETE
Start heads: core 68c0f5c77e5eb47990296d7f99b2f7b70ec58e60, ruleset a8888fcf8b7100a29d24aa4d8b62ee8be670fab2, app 0d97a16c387c59ab484d2dcb07a36a679ea92232
Last pushed heads (CI green): core b410cdf3c846beffbe5a30d2879aa0501ea8c44b, ruleset 89bd99ffde4f6f31687a117e90f469cd141c63d7, app 8c43594a3cd437738a51ce05256ad017bc8c8ca5
Pins now: ruleset -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66; app -> core ec9f155cbdce8315b0d84213842ddf8a22e46a66, ruleset 044a6989977f3a626ad4de5bc9c0c9dd453c16c8
Fix ids: 1.1 1.2 2.1 2.2 2.3 3.1 3.2 3.3 4.1 4.2 4.3 5.1 5.2 6.1 6.2 6.3 6.4 6.5 6.6 6.7 7.1 7.2 7.3 7.4 8.1 8.2
Mutation ids: RK1 RS1 RC1 RA1 RM1 RD2 RB1 RL1 RL2 RE1 RN1 RN2 RN3 A1 A2 L1 X1 X2 W1 W2 W3 W4 W5 W6 W7 W8

## Fix titles
Fix 1.1: Retire cs20
Fix 1.2: A look-ahead run of the dependency check
Fix 2.1: A fixture commit check in all three repos
Fix 2.2: Stored user-data inputs go back to their original bytes
Fix 2.3: The slice 20 expected-file changes get a per-field check
Fix 3.1: An unknown ability score is never read as a number
Fix 3.2: The arena refuses a monster with an unknown ability score
Fix 3.3: The source bar bans any literal after ?? on a fact
Fix 4.1: Character languages and speed are required constructor values
Fix 4.2: A seeded law for reading characters
Fix 4.3: The level-up goldens, the lobby payload and the trait guard go back to their recorded bytes
Fix 5.1: A mutation output checker
Fix 5.2: The mutation table for this slice is committed
Fix 6.1: The router keeps WebRTC running while the room is open
Fix 6.2: Being alone is not a network failure
Fix 6.3: The relay carries traffic only for known peers without a direct channel
Fix 6.4: Every device listens to the relay while the room is open
Fix 6.5: The relay heartbeat is every 15 seconds and only while writing
Fix 6.6: A known peer without a channel is retried with backoff
Fix 6.7: A router law with fakes whose viability follows their own state
Fix 7.1: Handshake messages for one peer are handled in order
Fix 7.2: Early ICE candidates are queued, not dropped
Fix 7.3: Starting the WebRTC adapter twice leaves one listener and sends one join
Fix 7.4: The WebRTC adapter sends only on open channels and reports its peers
Fix 8.1: Real-browser tests for alone, recovery, a mixed room and a restart
Fix 8.2: The docs say how the transport works now

## Steps
- [x] Step 1 Retire and look-ahead: core e97629cadd53244dd45e26dc6e6b086a8725c7b1 run 47220186396, ruleset 0696f50a566a13aa77a3fffd3d52bce8aacec234 run 47220190114, app de57827e7d927e412ebc24d647618f1489a16f75 run 47220767450
- [x] Step 2 Fixture commit check and restored inputs: core b410cdf3c846beffbe5a30d2879aa0501ea8c44b run 47223249678, ruleset e0da6b2265588ca318a279c41d9af8b141b71639 run 47223259033, app 67e95b1c63fb12ca1e15b05af8a4ef957b056452 run 47225951269
- [x] Step 3 Unknown ability scores in the arena: app e80699253def355df55b91ae04b85f1d8a13b657 run 47228749249
- [x] Step 4 Required languages and speed: ruleset 044a6989977f3a626ad4de5bc9c0c9dd453c16c8 run 47230071296, app 7d968cf3b2f16b46c104f0aff24f56c696bd7d3a run 47231318264
- [x] Step 5 Mutation output checker: app 21e34e7e253141a28a00632c88d3925f4b4c2a4f run 47233614499
- [x] Step 6 The router: app 3b41c4adf58a3206e090e643f55d6332a286bdd9 run 47244928884
- [x] Step 7 The WebRTC adapter: app 21b60e1f8da7ffd724f27c9823c6bf807e128d7a run 47421288574
- [x] Step 8 Real-browser tests and docs: app 94d3378cb964eb1f606055b6ce148319013555d7 run 47424159156
- [x] Step 9 Mutations and report: ruleset 89bd99ffde4f6f31687a117e90f469cd141c63d7 run 47426967156, app 8c43594a3cd437738a51ce05256ad017bc8c8ca5 run 47428881049, 24 net1 mutation branches verified (ruleset 4, app 20; RM1 and RA1 recorded as deviations), exit check and dependencies.yml green across all 3 repos

## Fix checklist
Fix 1.1 done: [Retire cs20] Retired cs20 mutation branches in ruleset and app, verified zero remaining mutation branches across all three repos, and updated CHANGELOG.md in all three repos.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day dependency look-ahead across all three repos; core and ruleset passed cleanly, and app updated pubspec.lock (petitparser), firestore_rules_test/package.json and firestore_rules_test/package-lock.json (firebase-tools, tar), dependency_exceptions.tsv, .github/workflows/dependencies.yml, and .github/workflows/release.yml (setup-node).
Fix 2.1 done: [A fixture commit check in all three repos] Added byte-identical scripts/check_fixture_commits.py and scripts/test_check_fixture_commits.sh (FC1-FC12), fixture_change_allowlist.tsv, and CI workflow verification steps in all three repos.
Fix 2.2 done: [Stored user-data inputs go back to their original bytes] Restored all five stored-format input files from 310438e6f9ae002522c5167dbab66eeaecbafe9d and rebuilt test/fixtures/stored_formats/expected_loaded_monsters.json from current loader output after Kevin approved Option 1, under an allowlisted Fixture change (Fix 2.2) commit.
Fix 2.3 done: [The slice 20 expected-file changes get a per-field check] Ran per-field diff comparing test/fixtures/stored_formats/expected_loaded_monsters.json against 310438e6f9ae002522c5167dbab66eeaecbafe9d; initial head had out-of-scope F-16 changes from slice 20 regeneration, and after rebuilding from the restored 310438e inputs only in-scope slice 20 ability score, speed, senses, languages, and derived saving throw changes remain.
Fix 3.1 done: [An unknown ability score is never read as a number] Made getAbilityScore, getAbilityModifier, getAbilitySavingThrowBonus, and getSavingThrowBonus nullable in lib/domain/models/arena/arena_combatant.dart and updated all arena resolver callers so unknown scores never invent numbers or trigger drain death.
Fix 3.2 done: [The arena refuses a monster with an unknown ability score] Extended validateArenaCombatantsChallengeRatings in lib/application/rules/arena/arena_challenge_rating_validator.dart to refuse any unknown ability score naming the monster and every missing score, backed by test/application/rules/arena_unknown_ability_scores_test.dart and a screen test in test/presentation/screens/arena_simulator_screen_test.dart.
Fix 3.3 done: [The source bar bans any literal after ?? on a fact] Extended test/infrastructure/compliance/no_null_monster_fact_defaults_bar_test.dart to ban any numeric, string, or collection literal after ?? on facts and arena ability getters with new controls and live bar verification.
Fix 4.1 done: [Character languages and speed are required constructor values] Made languages and baseSpeedFeet required in ruleset Character and CharacterCreationRequest, re-pinned vtt_ruleset_dnd5e in pubspec.yaml, and updated all lib/ and test/ callers across both repos.
Fix 4.2 done: [A seeded law for reading characters] Added 200-seed Character.fromMap law with fixed cases and faulty-reader control in ruleset test/models/character_from_map_law_test.dart.
Fix 4.3 done: [The level-up goldens, the lobby payload and the trait guard go back to their recorded bytes] Restored test/fixtures/level_up_goldens/level_up_goldens.json and test/fixtures/firestore_payloads/lobby_hosted.json from 310438e6f9ae002522c5167dbab66eeaecbafe9d in an allowlisted Fixture change (Fix 4.3) commit; left test/fixtures/character_rules/skill_trait_resolver.json at HEAD bytes per Kevin's approved deviation.
Fix 5.1 done: [A mutation output checker] Added scripts/check_mutation_outputs.py, scripts/test_check_mutation_outputs.sh (MO1-MO21), and the CI self-test step in .github/workflows/release.yml.
Fix 5.2 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_1.tsv with all 26 slice mutation rows.
Fix 6.1 done: [The router keeps WebRTC running while the room is open] Rewrote CascadingTransportRouter with MeshTransportPort and TransportTimings so WebRTC stays initialized and is never disconnected while the room is open.
Fix 6.2 done: [Being alone is not a network failure] Removed the peer-count viability failure trigger so an alone device stays in webRtc state with zero relay writes.
Fix 6.3 done: [The relay carries traffic only for known peers without a direct channel] Added known-peer tracking from peerLastHeard and relay traffic, turning relay writing on only after unreachableGrace for known peers not in openPeers and off once every known peer is reachable.
Fix 6.4 done: [Every device listens to the relay while the room is open] Kept the cloud relay listener subscribed for the entire room lifetime so direct-only and relay-writing devices never split the room.
Fix 6.5 done: [The relay heartbeat is every 15 seconds and only while writing] Configured relayHeartbeatInterval to 15 seconds in TransportTimings.production and gated heartbeat writes on relay writing being active.
Fix 6.6 done: [A known peer without a channel is retried with backoff] Added lower-node-id backoff reconnect requests via MeshTransportPort.connectToPeer using TransportTimings.reconnectBackoff.
Fix 6.7 done: [A router law with fakes whose viability follows their own state] Added 200-seed 110-event router law in test/application/cascading_transport_router_law_test.dart and updated test/application/cascading_transport_router_test.dart and orchestrator tests.
Fix 7.1 done: [Handshake messages for one peer are handled in order] Serialized incoming WebRTC signaling per peer via a Future chain in WebRtcMeshAdapter while keeping different peers concurrent.
Fix 7.2 done: [Early ICE candidates are queued, not dropped] Queued early ICE candidates per peer (capped at maxPendingIceCandidatesPerPeer = 50) until remote description is set in _handleOffer and _handleAnswer, draining on setRemoteDescription and clearing/deleting on prunePeer.
Fix 7.3 done: [Starting the WebRTC adapter twice leaves one listener and sends one join] Cancelled any prior signaling subscription in WebRtcMeshAdapter.initializeRoom, removed duplicate broadcastJoin calls from FirebaseSignalingAdapter.initialize and LoopbackSignaling.initialize, and subscribed before broadcasting join.
Fix 7.4 done: [The WebRTC adapter sends only on open channels and reports its peers] Restricted broadcastPayload to open data channels without throwing when none are open, retained peerLastHeard across prunePeer, recorded peerLastHeard on handshake signals, made connectToPeer idempotent, and lowered kDynamicCeiling to 1006.
Fix 8.1 done: [Real-browser tests for alone, recovery, a mixed room and a restart] Added test/test_doubles/in_memory_relay_hub.dart and test/infrastructure/adapters/transport_fallback_browser_test.dart (TB0-TB4), fixed peerJoin stale half-open PC recovery caught by TB2, and added the file to the Chrome CI step in .github/workflows/release.yml.
Fix 8.2 done: [The docs say how the transport works now] Updated docs/ARCHITECTURE.md to document WebRTC-primary transport, TransportTimings.production constants, conditional relay writing, lower-id backoff reconnects, and WebRtcMeshAdapter signaling/ICE/restart guarantees.

## Mutation branches
mutation/net1-rk1 e1b82625fb1809022cf48a719bf329e0686f046a
mutation/net1-rs1 0ec7044479571ecbcdce34dfc1bbbe68d6745aee
mutation/net1-rc1 4b23df454d9fa34e5e8e0ac2906007e7918d2658
mutation/net1-rd2 73f24db1cdac910b8497eb85d5d296c86586ecab
mutation/net1-rb1 3a5a74b51bccc7a36f9163b15584c514e41c28c0
mutation/net1-rl1 9074e44c1e4200f1cab5635b43b38f146726eab1
mutation/net1-rl2 b505a12ec013b3b743f189ee217d40e6449d1230
mutation/net1-re1 df9884d2a99350988353c4e8e722598f5d3cb20f
mutation/net1-rn1 18a3785a91ccf1f59d5a3656ed2610f447870ae3
mutation/net1-rn2 f4e668a99d12a7138d0ea31fa573f203269dec4e
mutation/net1-rn3 6ebbcfebae94a5256d25dcd427d4d8ce2b4c90e2
mutation/net1-a1 2e8286d9ddff4ff4bb2385338f1fa53b054dd988
mutation/net1-a2 210ed49b185694a08af70d67825c5b129f15c1d4
mutation/net1-l1 9fd0e43d343d5426f6cdb2f5739c8c6bcd499f90
mutation/net1-x1 4f9bfae8b1e12d3edc04fdedcb7a30353e831430
mutation/net1-x2 051b3de111192c99b9dec43a0744b43537a8f8e9
mutation/net1-w1 0ebbe1de5f5a0b9fea7b490d3891fbe9f09ce14a
mutation/net1-w2 a52a36381d6d30f863c9e4fd34909747c3c15f67
mutation/net1-w3 fc5a7f28ef6ac9839e4f820d65e3a5b62f97e582
mutation/net1-w4 b350b7cfb54ce946a2199a965a074b44361fdfb9
mutation/net1-w5 137f60c90bcc0ff2a9a6f0d836ad777181bbcc5b
mutation/net1-w6 3e65d79b969fd5a5050be0d68b45c2b6f75182d3
mutation/net1-w7 f8a8ca9e04f4dc008ba398cad97de3427d552307
mutation/net1-w8 00bc70b7889192dbb619daf16fca537274d3f1fe

## Red runs on main
6664c69688ddb2a747baed9bba737be991f446dd red run 47236079340
e2e0ad024217cb0655f977b5fb81b4fe4228c0ce cancelled run 47239542395
e2e0ad024217cb0655f977b5fb81b4fe4228c0ce red run 47240129193
a7210f97d48541c871cc54c19057167ac4a4755a red run 47243703649
dbb842e9e4b9d1bb7fcead0a423887fd5f32708a red run 47420111618

## Resets
None

## Next
None — Network slice 1 complete.

## Open issues and deviations
Fix 2.2 and Fix 2.3 deviation (approved by Kevin 2026-12-03): Restoring the four backup/export stored-format inputs from 310438e6f9ae002522c5167dbab66eeaecbafe9d initially failed against the slice 20 regenerated expected file, and the Fix 2.3 per-field diff found out-of-scope F-16 changes in the exported and backed-up section. Stopped and reported; Kevin approved Option 1: "Keep all 5 stored-format inputs at their 310438e bytes. Do not run generate_step4_monster_fixtures.dart in a way that writes any input file. Rebuild expected_loaded_monsters.json from what the current loader produces for the restored inputs. Don't edit it by hand. Rerun the Fix 2.3 per-field script, comparing the new expected file with 310438e." Added the approved allowlist row for test/fixtures/stored_formats/expected_loaded_monsters.json in its own commit before the Fix 2.2 fixture-change commit, and verified zero out-of-scope differences remain.
Fix 4.3 deviation (approved by Kevin 2026-12-03): Comparing test/fixtures/character_rules/skill_trait_resolver.json at a616ab6 against HEAD showed only one difference, unknown_and_empty.traits_unknown.baseSpeedFeet changing from 30 to null. Slice 20 changed this guard on purpose because an unknown species has an unknown speed, and the prompt's expected bytes were wrong. Kevin approved Option 1: "If the check is clean, the Fixture change (Fix 4.3) commit restores only level_up_goldens.json and lobby_hosted.json. Leave skill_trait_resolver.json at its HEAD bytes. Leave the Fix 4.3 allowlist row for it in place, and don't delete it, because existing rows are never removed. Record it as unused." The Fix 4.3 allowlist row for test/fixtures/character_rules/skill_trait_resolver.json remains in fixture_change_allowlist.tsv as unused.
Backlog: the generator writes input files and expected files together, so it should be split so that inputs can only be written on purpose.
Run 47236079340 cause: Step 6 Trigger C orchestrator guard test mutated mockWebRtc instead of the orchestrator transportPort and waited 1.2s for a 2s telemetry poll; fixed by e2e0ad024217cb0655f977b5fb81b4fe4228c0ce
Run 47239542395 cause: workflow_dispatch on e2e0ad024217cb0655f977b5fb81b4fe4228c0ce was cancelled by the delayed GitHub push webhook on the same commit; fixed by a4819f77189c867b2404be4585565e5e9c9b275d
Run 47240129193 cause: Notes SHA Verification failed on e2e0ad024217cb0655f977b5fb81b4fe4228c0ce because the earlier guard failures were not yet disclosed in progress notes; fixed by a4819f77189c867b2404be4585565e5e9c9b275d
Run 47243703649 cause: DT4 in docs_truth_test.dart failed because .agents/rules/codebase_map.md was not regenerated after adding MeshTransportPort and TransportTimings; fixed by 6e1cbf2e03fd6e34c6bbc5e78c9184ddff66ef2d
Run 47420111618 cause: DR1 in dynamic_ratchet_test.dart required lowering kDynamicCeiling from 1007 to 1006 after removing List<dynamic> in WebRtcMeshAdapter.broadcastPayload; fixed by 2dc4ddbb4033c1cbf887a2eddd007b0b48f829da
Deviation: RM1 — slice 20 never built a one-module bar test in vtt-ruleset-dnd5e; no branch pushed
Deviation: RA1 — slice 20 seeded generator checked meta.cantripSlugs.contains('eldritch-blast') instead of 'spell_eldritch_blast', so all 12 Eldritch Blast cases in test/fixtures/character_rules/character_actions.json are odd indices (agonizingBlast=false) and none exercise Agonizing Blast; fixture is frozen without an allowlist row; no branch pushed
