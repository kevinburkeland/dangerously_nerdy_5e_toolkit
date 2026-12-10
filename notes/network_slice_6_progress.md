# Network slice 6 progress notes
Status: COMPLETE
Start heads: core 99e08b3b0df1805d0ba3f1552213fd7322780967, ruleset 88a814d779b3aa76a9f428afeab35733d9656ebc, app 103d59f34c1d6adb24c93a2d6af2e369e4b0a77e
Last pushed heads (CI green): core d2cae4c2bdd6d73bba5c9a9c4c6afc73db2dfb67, ruleset 03b2c19c7b1899f3b66d84a88b2d0376e637914d, app eed3009696fa623c6a528a13cd88b9bd9da7a050
Pins now: ruleset -> core ae3aed4124edddbfce22e5d2d642b57451444535; app -> core ae3aed4124edddbfce22e5d2d642b57451444535, ruleset 977ed8b428445204b31374d949fa3ba8720fd56b
Fix ids: 1.1 1.2 1.3 2.1 2.2 2.3 3.1 3.2 3.3 3.4
Mutation ids: B1 G1 Q1 T1

## Fix titles
Fix 1.1: Main installs a console log sink before anything logs
Fix 1.2: A boot smoke test opens the real built app in a browser
Fix 1.3: CI runs the boot smoke test on every full-scope push
Fix 2.1: Retire net5
Fix 2.2: A look-ahead run of the dependency check
Fix 2.3: CI checks this slice's fixture commits from its start head
Fix 3.1: A room whose document is gone stops retrying the old-copies delete
Fix 3.2: The old ledger import writes nothing when nothing changed
Fix 3.3: The old-copies import reads now from the service's time source
Fix 3.4: The mutation table for this slice is committed

## Steps
- [x] Step 1 The live site starts again and a boot smoke test proves it: app d772b970f97eaa75d3e87dfb124247528a5b6377 run 48447577858
- [x] Step 2 Retire, look-ahead and fixture check baseline: core d2cae4c2bdd6d73bba5c9a9c4c6afc73db2dfb67 run 48450167574, ruleset 03b2c19c7b1899f3b66d84a88b2d0376e637914d run 48450188669, app a1ec814fb786f796f019117f73414237ebfecc2d run 48451090032
- [x] Step 3 Old-copies cleanup leftovers from Network slice 5: app f94de8845d13e72a9bc16ec816e04f5cbc4915b4 run 48456764878
- [x] Step 4 Mutations and report: app eed3009696fa623c6a528a13cd88b9bd9da7a050 run 48459147105

## Fix checklist
Fix 1.1 done: [Main installs a console log sink before anything logs] applied the start-up fix patch adding lib/infrastructure/logging/console_log_sink.dart, test/infrastructure/logging/console_log_sink_test.dart, LoggingService.installSink(const ConsoleLogSink()) at the top of main() in lib/main.dart, and CHANGELOG.md; documented lib/infrastructure/logging in docs/ARCHITECTURE.md and refreshed .agents/rules/codebase_map.md
Fix 1.2 done: [A boot smoke test opens the real built app in a browser] added firestore_rules_test/boot_smoke.mjs and scripts/run_boot_smoke_test.sh with Playwright in firestore_rules_test/package.json and firestore_rules_test/package-lock.json
Fix 1.3 done: [CI runs the boot smoke test on every full-scope push] wired Node setup, npm ci, Playwright Chromium install, scripts/run_boot_smoke_test.sh, and failure artifact upload into build-web in .github/workflows/release.yml
Fix 2.1 done: [Retire net5] retired all 10 net5 mutation branches in the app via scripts/retire_mutation_branches.sh (core and ruleset had 0) and verified 0 remaining mutation branches in all three repos
Fix 2.2 done: [A look-ahead run of the dependency check] ran 14-day look-ahead (--today 2026-12-24) in all three repos; core and ruleset passed; updated firebase-tools to ^15.39.0 in firestore_rules_test/package.json and firestore_rules_test/package-lock.json so app look-ahead passes
Fix 2.3 done: [CI checks this slice's fixture commits from its start head] updated the fixture commit check step in .github/workflows/release.yml and in core and ruleset workflows to --slice net6 from each repo's start head and updated CHANGELOG.md in all three repos
Fix 3.1 done: [A room whose document is gone stops retrying the old-copies delete] added lookupRoomDocument and RoomDocumentLookupResult on IRoomDocumentPort in lib/application/services/room_document_port.dart and lib/infrastructure/adapters/storage/firestore_room_document_adapter.dart, updated runLegacyCopiesImportAndCleanup in lib/application/services/legacy_vault_import.dart to mark done and log info without deleting when confirmed gone, and added tests in test/infrastructure/party/legacy_copies_net6_leftovers_test.dart
Fix 3.2 done: [The old ledger import writes nothing when nothing changed] added PartyLedgerLegacyImport.applyLegacyLedgerIfChanged in lib/infrastructure/migration/party_ledger_legacy_import.dart, wired it into lib/infrastructure/party/party_room_service.dart, and added pass-2/pass-3 no-write and control tests in test/infrastructure/party/legacy_copies_net6_leftovers_test.dart
Fix 3.3 done: [The old-copies import reads now from the service's time source] added nowMsProvider to PartyRoomService in lib/infrastructure/party/party_room_service.dart, wired ClockSyncService.currentNetworkTimeMs in lib/infrastructure/di/injection_container.dart, passed nowMsProvider in tests calling the factory or legacy import, lowered party_room_service.dart ratchet in test/infrastructure/compliance/big_file_ratchet_test.dart, and added future-event and clock-not-ticked tests in test/infrastructure/party/legacy_copies_net6_leftovers_test.dart
Fix 3.4 done: [The mutation table for this slice is committed] committed tool/mutations/network_slice_6.tsv with B1, G1, Q1, and T1 rows

## Mutation branches
mutation/net6-b1 8dddcb32fc2b4d8428b0c500e93f9a3f37e7bdfc
mutation/net6-g1 c8c78614893f6f6fd330883bab2d8e54a4ef9750
mutation/net6-q1 ef6426c02a596128cb695f8c62cb87147b5d296c
mutation/net6-t1 4f0e8c8bf96df9ac2df9b9343699df345f4598e0

## Red runs on main
fb04987248ec12b159ea7a505180f175227cf1cd red run 48446342790
94b5b5f71659f83653a4698d4552344ad60d9184 red run 48453730866
7f446536ece13bd107a1eeff9e9bde5562072fb3 red run 48454699184
8d79fbce1747500f9a234fbc66af614d97ae7d4d red run 48455894356
3a84543912cc6e7e1c122edbd291ad647e4e02c1 red run 48460333060 attempt 1

## Resets
None

## Next
None; Network slice 6 is complete.

## Open issues and deviations
Run 48446342790 cause: docs_truth_test.dart failed because the Fix 1.1 patch added lib/infrastructure/logging without listing it in docs/ARCHITECTURE.md or refreshing .agents/rules/codebase_map.md; fixed by d772b970f97eaa75d3e87dfb124247528a5b6377
Run 48453730866 cause: legacy_copies_import_guard_test.dart needed nowMsProvider after Fix 3.3 and dynamic_ratchet_test.dart exceeded 981 by 3 from Map<String, dynamic> in Fix 3.1/3.2; fixed by 7f446536ece13bd107a1eeff9e9bde5562072fb3
Run 48454699184 cause: notes-shas failed because the prior Step 3 red run was not yet disclosed in notes/network_slice_6_progress.md; fixed by cb689d4fc6060103e09b6adda727cb0b361c924e
Run 48455894356 cause: notes-shas failed because the prior cause line contained a bare run id without its head SHA; fixed by 61d9e6f463955e9eb962e814a5a26c9980501089
Run 48460333060 attempt 1 cause: runner hung while cloning sibling repos at the end of Network slice 6, before Review fix slice 1; fixed by 3a84543912cc6e7e1c122edbd291ad647e4e02c1
- Fix 1.2 deviation: boot_smoke.mjs allows requests under www.gstatic.com/firebasejs/ (static Firebase JS modules) because blocking them caused start-up to hang on dynamic import of firebase-app.js; all other non-local hosts remain aborted.
- Note on docs/ARCHITECTURE.md: ARCHITECTURE.md does not describe CI jobs, so no CI sentence was added there; only the lib/infrastructure/logging folder row required by docs_truth_test.dart was added.
- Mutation deviations: B1 also removed the unused console_log_sink.dart import in lib/main.dart so flutter analyze reports No issues found!; T1 renamed unused private field _nowMsProvider to nowMsProvider so flutter analyze reports No issues found!.
- Step 4 boot_smoke.mjs update: filtered Chromium's deliberate net::ERR_FAILED route-abort console noise from boot_smoke.mjs stdout (while keeping all messages in console.log) so mutation_B1.txt does not trigger check_mutation_outputs.py rule 4 on 'Failed to load'.
