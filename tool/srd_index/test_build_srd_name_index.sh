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
p2 = "Races\nDwarf\nHill Dwarf\nTiefling\n"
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
    "Vorpal Sword\nWeapon (any sword that deals slashing damage), legendary (requires attunement)\nDescription.\n"
)
# Monsters page 7
p7 = (
    "Monsters\nMonsters (A)\n\n"
    "Aboleth\nLarge aberration, lawful evil\nArmor Class 17\n\n"
    "Adult Red Dragon\nHuge dragon, chaotic evil\nArmor Class 19\n\n"
    "Goblin\nSmall humanoid (goblinoid), neutral evil\nArmor Class 15\n\n"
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
    "Vorpal Sword\nWeapon (Greatsword, Longsword, or Scimitar), Legendary (Requires Attunement)\nDescription.\n"
)
q6 = (
    "Monsters A-Z\n\n"
    "Aboleth\nLarge Aberration, Lawful Evil\nAC 17\n\n"
    "Adult Red Dragon\nHuge Dragon (Chromatic), Chaotic Evil\nAC 19\n\n"
    "Animals\n\n"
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

echo "OK: all SRD name index generator self-tests passed (SI1 - SI6)."
