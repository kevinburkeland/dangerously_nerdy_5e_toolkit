#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKER="$SCRIPT_DIR/check_mutation_outputs.py"
FILTER="${1:-}"

TMPDIR_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_ROOT"' EXIT

PASS_COUNT=0
FAIL_COUNT=0

# Build a throwaway 3-repo fixture (core, ruleset, app) with bare remotes
setup_env() {
  local dir="$1"
  mkdir -p "$dir/remotes" "$dir/repos" "$dir/outputs"
  for r in core ruleset app; do
    git init -q --bare "$dir/remotes/$r.git"
    git clone -q "$dir/remotes/$r.git" "$dir/repos/$r"
    git -C "$dir/repos/$r" config user.name "Test Author"
    git -C "$dir/repos/$r" config user.email "test@example.com"
    git -C "$dir/repos/$r" checkout -q -b main
    echo "init $r" > "$dir/repos/$r/README.md"
    git -C "$dir/repos/$r" add README.md
    git -C "$dir/repos/$r" commit -q -s -m "Initial $r"
    git -C "$dir/repos/$r" push -q -u origin main
  done
  cat << 'EOF' > "$dir/notes.md"
# Notes
## Open issues and deviations
None
EOF
}

make_mutation_branch() {
  local dir="$1"
  local repo="$2"
  local branch="$3"
  local mid="$4"
  local subj="${5:-MUTATION — do not merge: $mid}"
  local rpath="$dir/repos/$repo"
  git -C "$rpath" checkout -q -b "$branch" main
  echo "mut $mid" >> "$rpath/README.md"
  git -C "$rpath" add README.md
  git -C "$rpath" commit -q -s -m "$subj"
  git -C "$rpath" push -q origin "$branch"
  local sha
  sha="$(git -C "$rpath" rev-parse HEAD)"
  git -C "$rpath" checkout -q main
  echo "$sha"
}

write_table() {
  local path="$1"
  shift
  printf 'id\trepo\tbranch\tchange\trun\tnamed_check\texpected\n' > "$path"
  for row in "$@"; do
    printf '%s\n' "$row" >> "$path"
  done
}

write_valid_output() {
  local out_file="$1"
  local row="$2"
  local repo_dir="$3"
  local sha="$4"
  local analyze_text="$5"
  local run_text="$6"
  local status_text="$7"
  {
    echo "ROW:"
    printf '%s\n' "$row"
    echo "GIT SHOW:"
    git -C "$repo_dir" show "$sha"
    echo "ANALYZE:"
    printf '%s\n' "$analyze_text"
    echo "RUN:"
    printf '%s\n' "$run_text"
    echo "STATUS:"
    printf '%s\n' "$status_text"
  } > "$out_file"
}

run_case() {
  local id="$1"
  local dir="$2"
  local expect_rc="$3"
  local expect_pattern="$4"

  if [ -n "$FILTER" ] && [ "$FILTER" != "$id" ]; then
    return
  fi

  local out rc
  set +e
  out="$(python3 -I "$CHECKER" \
    --table "$dir/table.tsv" \
    --outputs "$dir/outputs" \
    --notes "$dir/notes.md" \
    --repo "core=$dir/repos/core" \
    --repo "ruleset=$dir/repos/ruleset" \
    --repo "app=$dir/repos/app" 2>&1)"
  rc=$?
  set -e

  if [ "$rc" -ne "$expect_rc" ]; then
    echo "FAIL $id: expected exit $expect_rc, got $rc"
    echo "  output: $out"
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi
  if [ -n "$expect_pattern" ] && ! printf '%s\n' "$out" | grep -Eq "$expect_pattern"; then
    echo "FAIL $id: output did not match /$expect_pattern/"
    echo "  output: $out"
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi
  echo "PASS $id"
  PASS_COUNT=$((PASS_COUNT + 1))
}

CLEAN_STATUS=$'On branch main\nYour branch is up to date with '\''origin/main'\''.\n\nnothing to commit, working tree clean'
GOOD_ANALYZE="No issues found! (ran in 1.2s)"
GOOD_RUN="00:00 +0 -1: my named test [E]"
ROW_T1=$'T1\tapp\tmutation/net1-t1\tsome change\tflutter test foo\tmy named test\tfails as expected'

# MO1: correct file passes
D1="$TMPDIR_ROOT/mo1"
setup_env "$D1"
SHA1="$(make_mutation_branch "$D1" app mutation/net1-t1 T1)"
write_table "$D1/table.tsv" "$ROW_T1"
write_valid_output "$D1/outputs/mutation_T1.txt" "$ROW_T1" "$D1/repos/app" "$SHA1" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO1" "$D1" 0 "Checked 1 mutation"

# MO2..MO12: one case per forbidden text in rule 4
FORBIDDEN_TEXTS=(
  "Failed to load"
  "Compilation failed"
  "lib/foo.dart:12:3: Error: bad type"
  "Traceback (most recent call last)"
  "Unhandled exception"
  "The method 'foo' isn't defined"
  "No tests ran."
  "No tests match regular expression"
  "bash: foo: command not found"
  "No such file or directory"
  "TimeoutException after 0:00:30"
)
for i in "${!FORBIDDEN_TEXTS[@]}"; do
  cid="MO$((i + 2))"
  if [ -n "$FILTER" ] && [ "$FILTER" != "$cid" ]; then
    continue
  fi
  d="$TMPDIR_ROOT/$cid"
  setup_env "$d"
  sha="$(make_mutation_branch "$d" app mutation/net1-t1 T1)"
  write_table "$d/table.tsv" "$ROW_T1"
  bad_run="${GOOD_RUN}"$'\n'"${FORBIDDEN_TEXTS[$i]}"
  write_valid_output "$d/outputs/mutation_T1.txt" "$ROW_T1" "$d/repos/app" "$sha" "$GOOD_ANALYZE" "$bad_run" "$CLEAN_STATUS"
  run_case "$cid" "$d" 1 "T1.*rule 4"
done

# MO13: named test missing from RUN:
D13="$TMPDIR_ROOT/mo13"
setup_env "$D13"
SHA13="$(make_mutation_branch "$D13" app mutation/net1-t1 T1)"
write_table "$D13/table.tsv" "$ROW_T1"
write_valid_output "$D13/outputs/mutation_T1.txt" "$ROW_T1" "$D13/repos/app" "$SHA13" "$GOOD_ANALYZE" "00:00 +0 -1: some other test [E]" "$CLEAN_STATUS"
run_case "MO13" "$D13" 1 "T1.*rule 5"

# MO14: named test present but passing
D14="$TMPDIR_ROOT/mo14"
setup_env "$D14"
SHA14="$(make_mutation_branch "$D14" app mutation/net1-t1 T1)"
write_table "$D14/table.tsv" "$ROW_T1"
write_valid_output "$D14/outputs/mutation_T1.txt" "$ROW_T1" "$D14/repos/app" "$SHA14" "$GOOD_ANALYZE" "00:00 +1: my named test" "$CLEAN_STATUS"
run_case "MO14" "$D14" 1 "T1.*rule 5"

# MO15: SHA from a different repo
D15="$TMPDIR_ROOT/mo15"
setup_env "$D15"
SHA15="$(make_mutation_branch "$D15" ruleset mutation/net1-t1 T1)"
write_table "$D15/table.tsv" "$ROW_T1"
write_valid_output "$D15/outputs/mutation_T1.txt" "$ROW_T1" "$D15/repos/ruleset" "$SHA15" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO15" "$D15" 1 "T1.*rule 2"

# MO16: ROW: line differs by one character
D16="$TMPDIR_ROOT/mo16"
setup_env "$D16"
SHA16="$(make_mutation_branch "$D16" app mutation/net1-t1 T1)"
write_table "$D16/table.tsv" "$ROW_T1"
BAD_ROW="${ROW_T1}!"
write_valid_output "$D16/outputs/mutation_T1.txt" "$BAD_ROW" "$D16/repos/app" "$SHA16" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO16" "$D16" 1 "T1.*rule 1"

# MO17: empty file
D17="$TMPDIR_ROOT/mo17"
setup_env "$D17"
SHA17="$(make_mutation_branch "$D17" app mutation/net1-t1 T1)"
write_table "$D17/table.tsv" "$ROW_T1"
: > "$D17/outputs/mutation_T1.txt"
run_case "MO17" "$D17" 1 "T1.*rule 1"

# MO18: analyzer errors
D18="$TMPDIR_ROOT/mo18"
setup_env "$D18"
SHA18="$(make_mutation_branch "$D18" app mutation/net1-t1 T1)"
write_table "$D18/table.tsv" "$ROW_T1"
write_valid_output "$D18/outputs/mutation_T1.txt" "$ROW_T1" "$D18/repos/app" "$SHA18" "2 issues found." "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO18" "$D18" 1 "T1.*rule 3"

# MO19: dirty STATUS:
D19="$TMPDIR_ROOT/mo19"
setup_env "$D19"
SHA19="$(make_mutation_branch "$D19" app mutation/net1-t1 T1)"
write_table "$D19/table.tsv" "$ROW_T1"
write_valid_output "$D19/outputs/mutation_T1.txt" "$ROW_T1" "$D19/repos/app" "$SHA19" "$GOOD_ANALYZE" "$GOOD_RUN" $'On branch main\nChanges not staged for commit:\n\tmodified: lib/a.dart'
run_case "MO19" "$D19" 1 "T1.*rule 6"

# MO20: extra mutation/net1-* branch with no table row
D20="$TMPDIR_ROOT/mo20"
setup_env "$D20"
SHA20="$(make_mutation_branch "$D20" app mutation/net1-t1 T1)"
make_mutation_branch "$D20" core mutation/net1-extra EXTRA > /dev/null
write_table "$D20/table.tsv" "$ROW_T1"
write_valid_output "$D20/outputs/mutation_T1.txt" "$ROW_T1" "$D20/repos/app" "$SHA20" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO20" "$D20" 1 "mutation/net1-extra.*rule 7"

# MO21: deviation with no branch passes
D21="$TMPDIR_ROOT/mo21"
setup_env "$D21"
write_table "$D21/table.tsv" "$ROW_T1"
cat << 'EOF' > "$D21/notes.md"
# Notes
## Open issues and deviations
Deviation: T1 — bar was never built in slice 20, no branch pushed.
EOF
run_case "MO21" "$D21" 0 "Checked 1 mutation"

# MO22: non-net1 slice prefix (mutation/net2-*) table passes
D22="$TMPDIR_ROOT/mo22"
setup_env "$D22"
SHA22="$(make_mutation_branch "$D22" app mutation/net2-t1 T1)"
ROW_NET2="${ROW_T1/mutation\/net1-t1/mutation\/net2-t1}"
write_table "$D22/table.tsv" "$ROW_NET2"
write_valid_output "$D22/outputs/mutation_T1.txt" "$ROW_NET2" "$D22/repos/app" "$SHA22" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO22" "$D22" 0 "Checked 1 mutation"

# MO23: extra mutation/net2-* branch with no table row fails rule 7
D23="$TMPDIR_ROOT/mo23"
setup_env "$D23"
SHA23="$(make_mutation_branch "$D23" app mutation/net2-t1 T1)"
make_mutation_branch "$D23" core mutation/net2-extra EXTRA > /dev/null
write_table "$D23/table.tsv" "$ROW_NET2"
write_valid_output "$D23/outputs/mutation_T1.txt" "$ROW_NET2" "$D23/repos/app" "$SHA23" "$GOOD_ANALYZE" "$GOOD_RUN" "$CLEAN_STATUS"
run_case "MO23" "$D23" 1 "mutation/net2-extra.*rule 7"

# MO24: Node TAP subtest failure ('not ok <n> - <named_check>') passes rule 5
D24="$TMPDIR_ROOT/mo24"
setup_env "$D24"
SHA24="$(make_mutation_branch "$D24" app mutation/net5-t1 T1)"
ROW_NET5="${ROW_T1/mutation\/net1-t1/mutation\/net5-t1}"
write_table "$D24/table.tsv" "$ROW_NET5"
write_valid_output "$D24/outputs/mutation_T1.txt" "$ROW_NET5" "$D24/repos/app" "$SHA24" "$GOOD_ANALYZE" "    not ok 12 - my named test" "$CLEAN_STATUS"
run_case "MO24" "$D24" 0 "Checked 1 mutation"

# MO25: Node TAP passing line ('ok <n> - <named_check>') fails rule 5
D25="$TMPDIR_ROOT/mo25"
setup_env "$D25"
SHA25="$(make_mutation_branch "$D25" app mutation/net5-t1 T1)"
write_table "$D25/table.tsv" "$ROW_NET5"
write_valid_output "$D25/outputs/mutation_T1.txt" "$ROW_NET5" "$D25/repos/app" "$SHA25" "$GOOD_ANALYZE" "    ok 12 - my named test" "$CLEAN_STATUS"
run_case "MO25" "$D25" 1 "does not show named check.*rule 5"

if [ "$FAIL_COUNT" -ne 0 ]; then
  echo "Mutation output checker self-tests FAILED: $PASS_COUNT passed, $FAIL_COUNT failed."
  exit 1
fi
echo "All mutation output checker self-tests passed (MO1 - MO25)."
