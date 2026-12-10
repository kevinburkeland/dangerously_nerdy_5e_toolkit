# Network slice 6 progress notes
Status: IN PROGRESS
Start heads: core 99e08b3b0df1805d0ba3f1552213fd7322780967, ruleset 88a814d779b3aa76a9f428afeab35733d9656ebc, app 103d59f34c1d6adb24c93a2d6af2e369e4b0a77e
Last pushed heads (CI green): core 99e08b3b0df1805d0ba3f1552213fd7322780967, ruleset 88a814d779b3aa76a9f428afeab35733d9656ebc, app d772b970f97eaa75d3e87dfb124247528a5b6377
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
- [ ] Step 2 Retire, look-ahead and fixture check baseline
- [ ] Step 3 Old-copies cleanup leftovers from Network slice 5
- [ ] Step 4 Mutations and report

## Fix checklist
Fix 1.1 done: [Main installs a console log sink before anything logs] applied the start-up fix patch adding lib/infrastructure/logging/console_log_sink.dart, test/infrastructure/logging/console_log_sink_test.dart, LoggingService.installSink(const ConsoleLogSink()) at the top of main() in lib/main.dart, and CHANGELOG.md; documented lib/infrastructure/logging in docs/ARCHITECTURE.md and refreshed .agents/rules/codebase_map.md
Fix 1.2 done: [A boot smoke test opens the real built app in a browser] added firestore_rules_test/boot_smoke.mjs and scripts/run_boot_smoke_test.sh with Playwright in firestore_rules_test/package.json and firestore_rules_test/package-lock.json
Fix 1.3 done: [CI runs the boot smoke test on every full-scope push] wired Node setup, npm ci, Playwright Chromium install, scripts/run_boot_smoke_test.sh, and failure artifact upload into build-web in .github/workflows/release.yml

## Mutation branches
None

## Red runs on main
fb04987248ec12b159ea7a505180f175227cf1cd red run 48446342790

## Resets
None

## Next
Run Step 2 baselines in all three repos, retire net5 mutation branches, run the dependency look-ahead check, and update the fixture commit check baseline to this slice's start heads.

## Open issues and deviations
Run 48446342790 cause: docs_truth_test.dart failed because the Fix 1.1 patch added lib/infrastructure/logging without listing it in docs/ARCHITECTURE.md or refreshing .agents/rules/codebase_map.md; fixed by d772b970f97eaa75d3e87dfb124247528a5b6377
- Fix 1.2 deviation: boot_smoke.mjs allows requests under www.gstatic.com/firebasejs/ (static Firebase JS modules) because blocking them caused start-up to hang on dynamic import of firebase-app.js; all other non-local hosts remain aborted.
- Note on docs/ARCHITECTURE.md: ARCHITECTURE.md does not describe CI jobs, so no CI sentence was added there; only the lib/infrastructure/logging folder row required by docs_truth_test.dart was added.
