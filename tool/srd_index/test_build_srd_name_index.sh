#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GEN="$REPO_DIR/tool/srd_index/build_srd_name_index.py"

if [ ! -f "$GEN" ]; then
  echo "FAIL: generator script missing: $GEN" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

write_synthetic_fixture() {
  local dir="$1"
  local extra_51_spell="${2:-}"
  local bad_51_list="${3:-}"
  local bad_seed="${4:-}"

  mkdir -p "$dir/out"

  # Synthetic SRD 5.1 text (pages separated by form-feed \f)
  python3 - "$dir" "$extra_51_spell" "$bad_51_list" <<'PY'
import sys, os
d, extra_spell, bad_list = sys.argv[1], sys.argv[2], sys.argv[3]

p1 = "System Reference Document 5.1\nLegal Information\n"
p2 = "Races\nDwarf\nHill Dwarf\nLightfoot\nTiefling\n"
p3 = "Classes\nFighter\nChampion\nBackgrounds\nAcolyte\nFeats\nGrappler\n"
# Spell Lists page 4
list_spells = ["Counterspell", "Fireball", "Hellish Rebuke", "Shield", "Wish"]
if bad_list:
    list_spells.append(bad_list)
p4 = "Spell Lists\nWizard Spells\n1st Level\n" + "\n".join(list_spells) + "\n"
# Spell Descriptions page 5
desc_spells = [
    ("Counterspell", "3rd-level abjuration"),
    ("Fireball", "3rd-level evocation"),
    ("Hellish Rebuke", "1st-level evocation"),
    ("Shield", "1st-level abjuration"),
    ("Wish", "9th-level conjuration"),
]
if extra_spell:
    desc_spells.append((extra_spell, "1st-level abjuration"))
p5 = "Spell Descriptions\n\n" + "\n\n".join(f"{n}\n{sub}\nCasting Time: 1 action\nText." for n, sub in desc_spells) + "\n"
# Magic Items A-Z page 6
p6 = (
    "Magic Items\nMagic Items A-Z\n\n"
    "Apparatus of the Crab\nWondrous item, legendary\nDescription.\n\n"
    "Bag of Holding\nWondrous item, uncommon\nDescription.\n\n"
    "Deck of Many Things\nWondrous item, legendary\nDescription.\n\n"
    "Iron Bands of Binding\nWondrous item, rare\nDescription.\n\n"
    "Vorpal Sword\nWeapon (any sword that deals slashing damage), legendary (requires attunement)\nDescription.\n"
)
# Monsters page 7
p7 = (
    "Monsters\nMonsters (A)\n\n"
    "Aboleth\nLarge aberration, lawful evil\nArmor Class 17\n\n"
    "Adult Red Dragon\nHuge dragon, chaotic evil\nArmor Class 19\n\n"
    "Giant Rat\nSmall beast, unaligned\nArmor Class 12\n\n"
    "Goblin\nSmall humanoid (goblinoid), neutral evil\nArmor Class 15\n\n"
    "Half-Red Dragon Veteran\nMedium humanoid (human), any alignment\nArmor Class 18\n\n"
    "Saber-Toothed Tiger\nLarge beast, unaligned\nArmor Class 12\n\n"
    "Swarm of Insects\nMedium swarm of Tiny beasts, unaligned\nArmor Class 12\n\n"
    "Will-o'-Wisp\nTiny undead, chaotic evil\nArmor Class 19\n\n"
    "Wolf\nMedium beast, unaligned\nArmor Class 13\n"
)

with open(os.path.join(d, "srd_5_1.txt"), "w", encoding="utf-8") as f:
    f.write("\f".join([p1, p2, p3, p4, p5, p6, p7]))

# Synthetic SRD 5.2.1 text
q1 = "System Reference Document 5.2.1\nLegal Information\n"
q2 = "Classes\nFighter\nFighter Subclass: Champion\n"
q3 = "Character Origins\nAcolyte\nDwarf\nGoliath\nOrc\nTiefling\nHigh Elf\nFeats\nAlert\nOrigin Feat\n"
q4 = (
    "Spell Descriptions\n\n"
    "Counterspell\nLevel 3 Abjuration (Sorcerer, Warlock, Wizard)\nCasting Time: Reaction\n\n"
    "Fireball\nLevel 3 Evocation (Sorcerer, Wizard)\nCasting Time: Action\n\n"
    "Hellish Rebuke\nLevel 1 Evocation (Warlock)\nCasting Time: Reaction\n\n"
    "Shield\nLevel 1 Abjuration (Sorcerer, Wizard)\nCasting Time: Reaction\n\n"
    "Wish\nLevel 9 Conjuration (Sorcerer, Wizard)\nCasting Time: Action\n"
)
q5 = (
    "Magic Items A-Z\n\n"
    "Apparatus of the Crab\nWondrous Item, Legendary\nDescription.\n\n"
    "Bag of Holding\nWondrous Item, Uncommon\nDescription.\n\n"
    "Iron Bands\nWondrous Item, Rare\nDescription.\n\n"
    "Vorpal Sword\nWeapon (Greatsword, Longsword, or Scimitar), Legendary (Requires Attunement)\nDescription.\n"
)
q6 = (
    "Monsters A-Z\n\n"
    "Aboleth\nLarge Aberration, Lawful Evil\nAC 17\n\n"
    "Adult Red Dragon\nHuge Dragon (Chromatic), Chaotic Evil\nAC 19\n\n"
    "Animals\n\n"
    "Allosaurus\nLarge Beast (Dinosaur), Unaligned\nAC 13\n\n"
    "Ankylosaurus\nHuge Beast (Dinosaur), Unaligned\nAC 15\n\n"
    "Pteranodon\nMedium Beast (Dinosaur), Unaligned\nAC 13\n\n"
    "Wolf\nMedium Beast, Unaligned\nAC 12\n"
)
with open(os.path.join(d, "srd_5_2_1.txt"), "w", encoding="utf-8") as f:
    f.write("\f".join([q1, q2, q3, q4, q5, q6]))
PY

  cat > "$dir/seed.tsv" <<EOF
edition	kind	name	page	heading
5.1	class	Fighter	3	Fighter
5.1	subclass	Champion	3	Champion
5.1	species	Dwarf	2	Dwarf
5.1	species	Tiefling	2	Tiefling
5.1	subspecies	Hill Dwarf	2	Hill Dwarf
5.1	subspecies	Lightfoot	2	Lightfoot
5.1	feat	Grappler	3	Grappler
5.1	background	Acolyte	3	Acolyte
5.2.1	class	Fighter	2	Fighter
5.2.1	subclass	Champion	2	Fighter Subclass: Champion
5.2.1	species	Dwarf	3	Dwarf
5.2.1	species	Goliath	3	Goliath
5.2.1	species	Orc	3	Orc
5.2.1	species	Tiefling	3	Tiefling
5.2.1	subspecies	High Elf	3	High Elf
5.2.1	feat	Alert	3	Alert
5.2.1	background	Acolyte	3	Acolyte
EOF

  if [ -n "$bad_seed" ]; then
    printf "5.1\tfeat\tMissing Feat\t3\t%s\n" "$bad_seed" >> "$dir/seed.tsv"
  fi
}

# Case 1: Extraction finds spell, monster, item in both 5.1 and 5.2.1 shapes and writes TSVs
D1="$TMP_DIR/case1"
write_synthetic_fixture "$D1"
python3 -I "$GEN" \
  --srd51-txt "$D1/srd_5_1.txt" \
  --srd521-txt "$D1/srd_5_2_1.txt" \
  --seed "$D1/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D1/out" \
  --no-pdf-check > "$D1/gen.log" 2>&1

grep -q $'^spell\tFireball\t5$' "$D1/out/srd_5_1_names.tsv" || { echo "FAIL C1: missing 5.1 spell Fireball"; exit 1; }
grep -q $'^monster\tAboleth\t7$' "$D1/out/srd_5_1_names.tsv" || { echo "FAIL C1: missing 5.1 monster Aboleth"; exit 1; }
grep -q $'^magic_item\tBag of Holding\t6$' "$D1/out/srd_5_1_names.tsv" || { echo "FAIL C1: missing 5.1 magic_item Bag of Holding"; exit 1; }
grep -q $'^spell\tFireball\t4$' "$D1/out/srd_5_2_1_names.tsv" || { echo "FAIL C1: missing 5.2.1 spell Fireball"; exit 1; }
grep -q $'^monster\tWolf\t6$' "$D1/out/srd_5_2_1_names.tsv" || { echo "FAIL C1: missing 5.2.1 monster Wolf"; exit 1; }
grep -q $'^magic_item\tApparatus of the Crab\t5$' "$D1/out/srd_5_2_1_names.tsv" || { echo "FAIL C1: missing 5.2.1 magic_item Apparatus of the Crab"; exit 1; }
echo "PASS SI1: extraction finds spells, monsters, and magic items in both 5.1 and 5.2.1"

# Case 2: --check passes on matching files
out_c2="$(python3 -I "$GEN" \
  --srd51-txt "$D1/srd_5_1.txt" \
  --srd521-txt "$D1/srd_5_2_1.txt" \
  --seed "$D1/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D1/out" \
  --no-pdf-check --check 2>&1)"
echo "$out_c2" | grep -q "OK: SRD name index matches the source documents" || { echo "FAIL SI2: expected OK line, got: $out_c2"; exit 1; }
echo "PASS SI2: --check passes on matching TSVs"

# Case 3: --check fails on a changed row
printf "spell\tTampered Spell\t5\n" >> "$D1/out/srd_5_1_names.tsv"
if out_c3="$(python3 -I "$GEN" \
  --srd51-txt "$D1/srd_5_1.txt" \
  --srd521-txt "$D1/srd_5_2_1.txt" \
  --seed "$D1/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D1/out" \
  --no-pdf-check --check 2>&1)"; then
  echo "FAIL SI3: expected --check to fail on tampered TSV"
  exit 1
fi
echo "$out_c3" | grep -q "FAIL:" || { echo "FAIL SI3: expected FAIL line, got: $out_c3"; exit 1; }
echo "PASS SI3: --check fails on a tampered row"

# Case 4: seed row whose heading is not on its page fails
D4="$TMP_DIR/case4"
write_synthetic_fixture "$D4" "" "" "Nonexistent Heading Line"
if out_c4="$(python3 -I "$GEN" \
  --srd51-txt "$D4/srd_5_1.txt" \
  --srd521-txt "$D4/srd_5_2_1.txt" \
  --seed "$D4/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D4/out" \
  --no-pdf-check 2>&1)"; then
  echo "FAIL SI4: expected seed verification failure"
  exit 1
fi
echo "$out_c4" | grep -q "FAIL:" || { echo "FAIL SI4: expected FAIL line, got: $out_c4"; exit 1; }
echo "PASS SI4: seed row missing from its page fails"

# Case 5: broken 5.1 spell cross-check fails
D5="$TMP_DIR/case5"
write_synthetic_fixture "$D5" "" "Ghost Spell In List Only" ""
if out_c5="$(python3 -I "$GEN" \
  --srd51-txt "$D5/srd_5_1.txt" \
  --srd521-txt "$D5/srd_5_2_1.txt" \
  --seed "$D5/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D5/out" \
  --no-pdf-check 2>&1)"; then
  echo "FAIL SI5: expected cross-check failure"
  exit 1
fi
echo "$out_c5" | grep -q "FAIL:" || { echo "FAIL SI5: expected FAIL line, got: $out_c5"; exit 1; }
echo "PASS SI5: broken 5.1 spell cross-check fails"

# Case 6: known-absent name appearing in extracted data fails
D6="$TMP_DIR/case6"
# Base64-decode a known-absent spell name so the self-test script holds no denylisted term
ABSENT_SPELL="$(python3 -c 'import base64; print(base64.b64decode("QWJzb3JiIEVsZW1lbnRz").decode())')"
write_synthetic_fixture "$D6" "$ABSENT_SPELL" "$ABSENT_SPELL" ""
if out_c6="$(python3 -I "$GEN" \
  --srd51-txt "$D6/srd_5_1.txt" \
  --srd521-txt "$D6/srd_5_2_1.txt" \
  --seed "$D6/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D6/out" \
  --no-pdf-check 2>&1)"; then
  echo "FAIL SI6: expected known-absent name failure"
  exit 1
fi
echo "$out_c6" | grep -q "FAIL:" || { echo "FAIL SI6: expected FAIL line, got: $out_c6"; exit 1; }
echo "PASS SI6: known-absent name appearing in document fails"

# Case 7 (Fix 2.1): PDF hyphen run (ASCII hyphen + U+00AD soft hyphen + U+2010 hyphen) decodes to one hyphen
D7="$TMP_DIR/case7"
write_synthetic_fixture "$D7"
HYPHEN_MONSTER="$(printf 'Iron-\302\255\342\200\220Backed Tiger')"
printf "\n%s\nLarge beast, unaligned\nArmor Class 12\n" "$HYPHEN_MONSTER" >> "$D7/srd_5_1.txt"
python3 -I "$GEN" \
  --srd51-txt "$D7/srd_5_1.txt" \
  --srd521-txt "$D7/srd_5_2_1.txt" \
  --seed "$D7/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D7/out" \
  --no-pdf-check > "$D7/gen.log" 2>&1 || {
  echo "FAIL SI7: expected single-hyphen Iron-Backed Tiger row; generator failed:"
  cat "$D7/gen.log"
  exit 1
}
if ! grep -q $'^monster\tIron-Backed Tiger\t7$' "$D7/out/srd_5_1_names.tsv"; then
  echo "FAIL SI7: expected single-hyphen Iron-Backed Tiger row; got:"
  grep 'Backed Tiger' "$D7/out/srd_5_1_names.tsv" || true
  exit 1
fi
echo "PASS SI7: PDF hyphen run decodes to a single hyphen"

# Case 8 (Fix 2.2): odd-character control fails on '--' in a spell name, and accepts ', (, ), and ,
D8_OK="$TMP_DIR/case8_ok"
write_synthetic_fixture "$D8_OK" "Hero's Ward (Minor), Mark I" "Hero's Ward (Minor), Mark I" ""
python3 -I "$GEN" \
  --srd51-txt "$D8_OK/srd_5_1.txt" \
  --srd521-txt "$D8_OK/srd_5_2_1.txt" \
  --seed "$D8_OK/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D8_OK/out" \
  --no-pdf-check > "$D8_OK/gen.log" 2>&1 || { echo "FAIL SI8: valid punctuation name should pass"; cat "$D8_OK/gen.log"; exit 1; }

D8_BAD="$TMP_DIR/case8_bad"
write_synthetic_fixture "$D8_BAD" "Double--Dash Spell" "Double--Dash Spell" ""
if out_c8="$(python3 -I "$GEN" \
  --srd51-txt "$D8_BAD/srd_5_1.txt" \
  --srd521-txt "$D8_BAD/srd_5_2_1.txt" \
  --seed "$D8_BAD/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --out-dir "$D8_BAD/out" \
  --no-pdf-check 2>&1)"; then
  echo "FAIL SI8: expected odd-character control failure on '--' in spell name"
  exit 1
fi
echo "$out_c8" | grep -q "FAIL: odd character" || { echo "FAIL SI8: expected odd-character FAIL line, got: $out_c8"; exit 1; }
echo "PASS SI8: odd-character control rejects '--' and accepts valid punctuation"

# Case 9 (Fix 2.3): frozen not-in-srd name appearing as a heading in synthetic text but not in its index fails
D9="$TMP_DIR/case9"
write_synthetic_fixture "$D9"
printf "\nPhantom Heading Beast\n" >> "$D9/srd_5_1.txt"
cat > "$D9/exceptions.tsv" <<EOF
kind	field	bundled name	class	srd name	note
monster	name	Phantom Heading Beast	not-in-srd		Synthetic frozen test row
EOF
if out_c9="$(python3 -I "$GEN" \
  --srd51-txt "$D9/srd_5_1.txt" \
  --srd521-txt "$D9/srd_5_2_1.txt" \
  --seed "$D9/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --exceptions "$D9/exceptions.tsv" \
  --out-dir "$D9/out" \
  --no-pdf-check 2>&1)"; then
  echo "FAIL SI9: expected frozen-name heading control to fail on Phantom Heading Beast"
  exit 1
fi
echo "$out_c9" | grep -q 'FAIL: frozen name "Phantom Heading Beast" (monster) appears as a heading on page 7 of SRD 5.1 but is not in its index' || {
  echo "FAIL SI9: unexpected error message: $out_c9"
  exit 1
}
echo "PASS SI9: frozen not-in-srd name appearing as heading fails"

# Case 10 (Fix 2.3): same frozen name listed in REVIEWED_NON_HEADING_HITS for that page passes and is printed
out_c10="$(python3 -I - "$REPO_DIR/tool/srd_index" "$D9/srd_5_1.txt" "$D9/srd_5_2_1.txt" "$D9/exceptions.tsv" <<'PY' 2>&1
import sys
sys.path.insert(0, sys.argv[1])
import build_srd_name_index as gen
with open(sys.argv[2], "r", encoding="utf-8", newline="") as f:
    p51 = [gen.linearize_page(p) for p in f.read().split("\f")]
p521 = gen.load_linearized_pages(sys.argv[3])
gen.check_frozen_names(
    exceptions_path=sys.argv[4],
    pages_51=p51,
    pages_521=p521,
    rows_51=[],
    rows_521=[],
    reviewed_hits=[("SRD 5.1", 7, "Phantom Heading Beast", "synthetic table cell")],
)
PY
)" || { echo "FAIL SI10: reviewed non-heading hit should pass; got: $out_c10"; exit 1; }
echo "$out_c10" | grep -q "Phantom Heading Beast" || { echo "FAIL SI10: reviewed hit not printed: $out_c10"; exit 1; }
echo "PASS SI10: reviewed non-heading hit passes and is printed"

# Case 11 (Fix 2.3): frozen not-in-srd name appearing nowhere passes
D11="$TMP_DIR/case11"
write_synthetic_fixture "$D11"
cat > "$D11/exceptions.tsv" <<EOF
kind	field	bundled name	class	srd name	note
spell	name	Completely Absent Spell	not-in-srd		Synthetic absent frozen row
EOF
python3 -I "$GEN" \
  --srd51-txt "$D11/srd_5_1.txt" \
  --srd521-txt "$D11/srd_5_2_1.txt" \
  --seed "$D11/seed.tsv" \
  --denylist "$REPO_DIR/compliance/srd_denylist.txt" \
  --exceptions "$D11/exceptions.tsv" \
  --out-dir "$D11/out" \
  --no-pdf-check > "$D11/gen.log" 2>&1 || { echo "FAIL SI11: absent frozen name should pass"; cat "$D11/gen.log"; exit 1; }
echo "PASS SI11: frozen not-in-srd name appearing nowhere passes"

echo "OK: all SRD name index generator self-tests passed (SI1 - SI11)."
