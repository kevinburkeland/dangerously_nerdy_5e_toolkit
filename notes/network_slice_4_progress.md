# Network slice 4 progress notes
Status: COMPLETE
Start heads: core 38660fb4a33c09df4a37c7437f885fd82ab33586, ruleset 25ded4ad804050f36e928dae683875301d32dde6, app 0caa555ad89e1ad95d01ffb7a5773ca80e2d0608
Last pushed heads (CI green): core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b, app 44c1324cb29f8b0b6324406ff32e6d96881d6f24
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 3.1 3.2 3.3 3.4 4.1 4.2 4.3 5.1 5.2 5.3 5.4 5.5 5.6 5.7 5.8 6.1 6.2 6.3 6.4 6.5
Mutation ids: E1 D1 K1 K2 V1 W1 G1 I1 F1 B1

## Fix titles
Fix 1.1: Retire net3
Fix 1.2: A look-ahead run of the dependency check
Fix 1.3: CI checks this slice's fixture commits from its start head
Fix 2.1: The status encoder never produces a status its own check refuses
Fix 2.2: The status writer checks before it writes, and the builder limits the name
Fix 2.3: Incoming party status is held to core's limits
Fix 3.1: Vault items are a synced field of the campaign, and the event log is bounded, in core
Fix 3.2: The ruleset and the app pin the new core
Fix 3.3: The app stores, merges and checks the clock of vault items, and holds incoming items and events to core's limits
Fix 3.4: Every app writer of the event log keeps its order and its limit
Fix 4.1: Party actions log their events in the synced campaign, not in Firestore
Fix 4.2: The history tab reads the synced campaign and updates when it changes
Fix 4.3: A character sheet change is logged once per campaign
Fix 5.1: A vault item is shown only if its raw fields pass a check
Fix 5.2: Vault changes are written to the synced campaign with their event, not to Firestore
Fix 5.3: The vault keeps at most 200 items
Fix 5.4: The vault and trash tabs read the synced campaign and update when it changes
Fix 5.5: A lost claim race is noticed and the losing character drops the item
Fix 5.6: An old room's Firestore vault and history are imported once
Fix 5.7: The unreachable offline conflict path is removed
Fix 5.8: No app code writes loot or events to Firestore
Fix 6.1: A two-device test for the vault and the history, without Firestore
Fix 6.2: Real-browser tests for the vault and history over WebRTC, a late joiner and both caps
Fix 6.3: The docs say where the vault and history travel now
Fix 6.4: The privacy page says the vault and history are no longer stored in Firestore
Fix 6.5: The mutation table for this slice is committed

## Steps
- [x] Step 1 Retire, look-ahead and fixture check baseline: core d73ffd1f2822b7db726e14b0ded444e7e4060f52 run 47921002445, ruleset f778f674e3cbd5c0873b722288bd885073dc59ae run 47921007431, app 932c7693b85808ce9e44a7ae1b4cbd1177394c17 run 47921012531
- [x] Step 2 Status edges from Network slice 3: app d8c8f0b1392abd80b7be6ec7d61e30e429990b9a run 47931407687
- [x] Step 3 Vault field and bounded event log in core and storage: core ae3aed4124edddbfce22e5d2d642b57451444535 run 47934129380, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b run 47934568066, app de01dd58f4e90fc41a213aa418defb5163e3f6fb run 47937266060
- [x] Step 4 The event log moves off Firestore: app 111a79f84d918106b9b24ad0ab63bb2837f1691a run 47947929224
- [x] Step 5 The vault moves off Firestore: app dd2be1cee56b0ff3771c9eabcbd17e935c9fbe21 run 48397241055
- [x] Step 6 Cross-device tests, docs, privacy page and mutation table: app 44c1324cb29f8b0b6324406ff32e6d96881d6f24 run 48401625783
- [x] Step 7 Mutations and report (10 mutation branches pushed and verified; no main code changes)

## Fix checklist
Fix 1.1 done: [Retire net3] Retired 1 net3 mutation branch in core (archive commit 99e1335a0b95424c03508605e0d00cf14767ce6a) and 8 in app (archive commit b77aa9cab17f8802cefa060c030985232aa069b0), with 0 in ruleset; zero remote mutation branches remain.
Fix 1.2 done: [A look-ahead run of the dependency check] Ran 14-day look-ahead (2026-12-21) across all three repos; upgraded cupertino_ui to 1.1.8 in pubspec.lock and npm override tar to 8.1.5 in firestore_rules_test/package.json, firestore_rules_test/package-lock.json, and dependency_exceptions.tsv so all three pass.
Fix 1.3 done: [CI checks this slice's fixture commits from its start head] Updated the Verify Fixture Commits step to --slice net4 and each repo's Network slice 4 start head in .github/workflows/ci.yml (core, ruleset) and .github/workflows/release.yml (app).
Fix 2.1 done: [The status encoder never produces a status its own check refuses] Shaped string, list, and map fields in encodeCharacterStatus (lib/infrastructure/party/character_status_codec.dart) and added 330-seed VM and Chrome laws in test/infrastructure/party/character_status_encoder_law_test.dart (wired into .github/workflows/release.yml).
Fix 2.2 done: [The status writer checks before it writes, and the builder limits the name] Validated status payloads before writing in writeCharacterStatus (lib/application/services/character_status_writer.dart, lib/infrastructure/party/party_room_service.dart), added maxLength to character name fields in basics_step.dart and dm_encounter_dialogs.dart, and added writer and widget tests.
Fix 2.3 done: [Incoming party status is held to core's limits] Enforced CampaignProfile.maxPartyStatusSlugLength and maxPartyStatusLength for items and tombstones in CampaignProfileDto.fromMap and toDomain (lib/infrastructure/dtos/campaign_profile_dto.dart) with at-limit and over-limit tests in test/infrastructure/dtos/campaign_profile_dto_test.dart.
Fix 3.1 done: [Vault items are a synced field of the campaign, and the event log is bounded, in core] Added partyLoot CrdtOrSet<String>, withPartyLootItem/withoutPartyLootItem/partyLootItemOf, loot and event field limits, bounded joinChangeLog and withEvent (newest 200), and partyLoot HLC extraction in vtt-engine-core with unit tests and 330-seed laws.
Fix 3.2 done: [The ruleset and the app pin the new core] Re-pinned vtt_engine_core to ae3aed4124edddbfce22e5d2d642b57451444535 in ruleset and app pubspec.yaml and vtt_ruleset_dnd5e to 977ed8b428445204b31374d949fa3ba8720fd56b in app pubspec.yaml.
Fix 3.3 done: [The app stores, merges and checks the clock of vault items, and holds incoming items and events to core's limits] Added partyLoot_crdt serialization and strict partyLoot/changeLog limit validation in CampaignProfileDto, per-field partyLoot merge in RoomStateReconciliationService, and partyLoot future-clock check in DmBackupService with DTO, reconcile-law, and backup tests.
Fix 3.4 done: [Every app writer of the event log keeps its order and its limit] Switched CampaignProfileService.logCampaignEvent, DmDashboardController.removeCharacterFromParty, and PartyLedgerLegacyImport to CampaignProfile.withEvent with canonical order test in test/infrastructure/persistence/campaign_event_log_order_test.dart.
Fix 4.1 done: [Party actions log their events in the synced campaign, not in Firestore] Replaced Firestore event writes and _localEvents in PartyRoomService.logEvent with CampaignProfile.withEvent (sharing the updateProfile transform in depositCoins, withdrawCoins, and linkCharacterToCampaign) and added tests in test/infrastructure/party/party_events_sync_test.dart.
Fix 4.2 done: [The history tab reads the synced campaign and updates when it changes] Replaced Firestore streamEvents in PartyRoomService with active-profile synced changeLog streaming via party_event_helpers.dart (newest 100, synchronous initial emit) with guard and sync tests.
Fix 4.3 done: [A character sheet change is logged once per campaign] Removed duplicate PartyRoomService().logEvent loop from CharacterSheetController._logCampaignChangeIfLinked and set matched profile roomCode in CampaignProfileService.logCampaignEvent with single-event test in test/infrastructure/party/party_events_sync_test.dart.
Fix 5.1 done: [A vault item is shown only if its raw fields pass a check] Added party_loot_limits.dart and party_loot_codec.dart (encodeLootItem and strict checkLootItem), maxLength on add_loot_item_dialog.dart, and 330-seed VM and Chrome laws in test/infrastructure/party/party_loot_check_law_test.dart (wired into .github/workflows/release.yml).
Fix 5.2 done: [Vault changes are written to the synced campaign with their event, not to Firestore] Added pure application party_loot_writer.dart, migrated PartyRoomService vault mutations to single-transform CampaignProfile.partyLoot + changeLog writes, removed Firestore loot writes, _localLoot, loot outbox actions, and rehydrateCampaign loot republish, with tests in test/infrastructure/party/party_vault_sync_test.dart.
Fix 5.3 done: [The vault keeps at most 200 items] Enforced maxPartyLootItems in writeLootChange by purging oldest archived item with itemPurge event or returning vaultFull, wired exact SnackBar messages in add_loot_item_dialog.dart and treasure_hoard_view.dart, with cap and dialog widget tests.
Fix 5.4 done: [The vault and trash tabs read the synced campaign and update when it changes] Replaced Firestore streamLoot in PartyRoomService with active-profile synced partyLoot streaming, checkLootItem filtering, and per-item-and-raw refusal log dedup with guard and sync tests.
Fix 5.5 done: [A lost claim race is noticed and the losing character drops the item] Tracked local written claims in PartyRoomService and added _checkLostClaimRaces on profile updates to emit ClaimConflictEvent, remove losing loot instance, and sync winner locally, with test in test/infrastructure/party/party_vault_sync_test.dart.
Fix 5.6 done: [An old room's Firestore vault and history are imported once] Added getLegacyLootDocuments and getLegacyEventDocuments to IRoomDocumentPort and FirestoreRoomDocumentAdapter, added pure legacy_vault_import.dart, and wired one-time per-room import in PartyRoomService.streamSession with fake-port tests.
Fix 5.7 done: [The unreachable offline conflict path is removed] Removed flagItemConflict, resolveConflict methods, LootConflictResolutionDialog, card conflict branch, and PartyLootItem hasConflict/conflictPayload fields, updated party_loot_item.json via fixture_change_allowlist.tsv and Fixture change commit, and recorded 4 removed conflict tests in test/removed_test_names.txt.
Fix 5.8 done: [No app code writes loot or events to Firestore] Added source bar test/infrastructure/compliance/no_firestore_loot_or_events_bar_test.dart forbidding collection('loot') and collection('events') under lib/ outside firestore_room_document_adapter.dart, with self-check.
Fix 6.1 done: [A two-device test for the vault and the history, without Firestore] Added VM test test/application/services/two_device_vault_sync_test.dart verifying two-device add, claim, and archive sync with streamLoot and streamEvents and no Firebase.
Fix 6.2 done: [Real-browser tests for the vault and history over WebRTC, a late joiner and both caps] Added Chrome browser test test/infrastructure/services/party_vault_p2p_browser_test.dart (TL1-TL3, 200 items and 200 events in 125,070 bytes with 0 relay writes), added unchanged pre-check in lib/application/services/party_loot_writer.dart, and wired the file into .github/workflows/release.yml.
Fix 6.3 done: [The docs say where the vault and history travel now] Updated docs/ARCHITECTURE.md for legacy rooms/{roomCode}/loot and rooms/{roomCode}/events paths and synced CampaignProfile.partyLoot and changeLog replication.
Fix 6.4 done: [The privacy page says the vault and history are no longer stored in Firestore] Applied exact Section B wording updates to PRIVACY_POLICY.md and web/legal/PRIVACY_POLICY.md (byte-identical) with privacy, legal, docs, and markdown link tests passing.
Fix 6.5 done: [The mutation table for this slice is committed] Committed tool/mutations/network_slice_4.tsv covering E1, D1, K1, K2, V1, W1, G1, I1, F1, and B1 with check_mutation_outputs.py self-tests passing.

## Mutation branches
mutation/net4-e1 7c90447dd2f8ec5e96d9f8167c341f71df223ecf
mutation/net4-d1 613dfc3d465270bf65bdda9af12bc2f7a03d7270
mutation/net4-k1 24f9df31edfb57ba80e0c7250441c5fe2e0ae623
mutation/net4-k2 eb11f3302adaf82c048011014035d9cb78a80084
mutation/net4-v1 c91ac821c81250dd40514d82952e31ade4045968
mutation/net4-w1 e24371ca6de482933b1093d39cdf593d1095d56c
mutation/net4-g1 49af2309e1d553cf2f916fb3eed57d88cf74a9d7
mutation/net4-i1 8558ee6cbb66d9ff892158a487f81f36cd9fe871
mutation/net4-f1 cf7b3b656f2e3da494c4fa54d4f29fd8cd4c4c51
mutation/net4-b1 4d70280f598b87f46001b6d619e3b557637a621c

## Red runs on main
eb062e9437bbec8dc1f8323498fb1d3a98e524cd red run 47929868695
4e91b75114abbfca0882636fe32d295812988334 red run 47933464968
e7b3b5a38e1e9185031a863fbea835dad235fab0 red run 47935906325
c551af72f9afe9257a86cd4f03ce4b0abdc34c10 red run 47941945890
54352c8c52e09cec598c0350d63ac3b8134eb7a5 red run 47954455783
a52b731da3daabffcaa35ec7f3375654a26115a9 red run 48395269823

## Resets
None

## Next
None — Network slice 4 is complete.

## Open issues and deviations
- Fix 1.2 look-ahead (2026-12-21) flagged cupertino_ui (1.1.7 -> 1.1.8) and npm override tar (8.1.4 -> 8.1.5) in the app repo; both were updated in Step 1.
- The local gh CLI version does not expose the attempt JSON field on gh run list or gh run view; CI run records omit that field from the --json flag.
Run 47929868695 cause: big_file_ratchet_test failed because party_room_service.dart grew from 3588 to 3590 lines and docs_truth_test DT4 failed because codebase_map.md was stale after adding CharacterStatusRefusal/CharacterStatusValidator typedefs; fixed by ac188d7d85e9354a58a84767b053d880987e600c
Run 47933464968 cause: core check_coverage_floor.py failed because rounded floors 96.7, 93.0, and 73.5 slightly exceeded exact ratios 293/303, 53/57, and 2800/3810; fixed by ae3aed4124edddbfce22e5d2d642b57451444535
Run 47935906325 cause: notes-shas failed because the earlier core red run on 4e91b75114abbfca0882636fe32d295812988334 was not yet disclosed in progress notes; fixed by 4aea0aa22dbb2f10046fee8379439952b84a5c32
Run 47941945890 cause: unused opaque_id.dart import in party_room_service.dart broke analyze and big_file_ratchet_test, linkCharacterToCampaign called updateProfile twice before merging its event, and async streamEvents microtask caused PartyRoomScreen pumpAndSettle timeout; fixed by da03ba70bdaca7d31f87dabc5a99765ef9fb8fd1
Run 47954455783 cause: Shard 2 party_room_screen_test.dart Displays vault loot items with Claim and Attunement actions called addLootItem without creating a campaign profile first; fixed by 400fb41507cd049c17af973cad1289f49e33a379
Run 48395269823 cause: dependency check flagged newly released synchronized 3.6.1+2 (behind from 3.6.1+1); fixed by 7d03d03a5ddcd1734b6e0b6bbbd766b94849751e
