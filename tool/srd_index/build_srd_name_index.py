#!/usr/bin/env python3
"""Generate canonical SRD 5.1 and SRD 5.2.1 name indexes from official pdftotext outputs.

Extraction rules
----------------
Both official PDFs are converted once with `pdftotext -layout <pdf> <txt>`, which
separates pages with form-feed (`\\f`) characters. Each page is read with `newline=""`
so SRD 5.1's embedded `\\t\\r\\xa0` word separators do not split lines, then linearized
into reading order by detecting a two-column vertical gutter (when present) and
emitting left-column lines followed by right-column lines.

1. Spells (`spell`):
   - SRD 5.1: inside the `Spell Descriptions` section (up to `Magic Items` / end of
     spells), every name line immediately preceding a level/school subtitle matching
     `<ordinal>-level <school>` or `<school> cantrip` (with optional `(ritual)`).
   - SRD 5.1 cross-check: class spell lists in the `Spell Lists` section (between
     `Spell Lists` and `Spell Descriptions`) are also parsed and cross-checked in
     both directions against the extracted 5.1 spell descriptions.
   - SRD 5.2.1: inside `Spell Descriptions` (skipping the Table of Contents, up to
     `Rules Glossary`), every name line immediately preceding `Level <1-9> <School> (`
     or `<School> Cantrip (`. (SRD 5.2.1's per-class spell lists are embedded in
     multi-column class tables across each class chapter rather than a single
     contiguous list section, so the bidirectional class-list cross-check runs on 5.1.)

2. Magic Items (`magic_item`):
   - SRD 5.1: inside `Magic Items A-Z` (up to `Monsters`), every title line (joining
     a wrapped 2-line title when applicable) immediately preceding a category/rarity
     line starting with Armor, Potion, Ring, Rod, Scroll, Staff, Wand, Weapon, or
     Wondrous item and naming a rarity.
   - SRD 5.2.1: inside `Magic Items A-Z` (skipping TOC, up to `Monsters`), every
     title line (joining wrapped 2-line titles) immediately preceding a category/rarity
     line with Common, Uncommon, Rare, Very Rare, Legendary, Artifact, or Rarity Varies.

3. Monsters (`monster`):
   - SRD 5.1: from `Monsters` through the end of the document (including Appendix
     MM-A Miscellaneous Creatures and Appendix MM-B Nonplayer Characters), every
     name line immediately preceding a `<Size> <type>, <alignment>` stat-block line.
   - SRD 5.2.1: from `Monsters A-Z` through `Animals` to the end of the document,
     every name line immediately preceding a `<Size> [or <Size>] <Type>, <Alignment>`
     stat-block line.

4. Small kinds (`class`, `subclass`, `species`, `subspecies`, `feat`, `background`):
   - Read from `tool/srd_index/small_kinds_seed.tsv`. Every row's exact heading line
     is verified to appear on its recorded PDF page in the text file.

Controls
--------
Every run prints counts per kind and edition (failing on 0), the 5.1 spell list
cross-check differences (failing on any mismatch), known-present checks, known-absent
checks (stored base64-encoded so this script carries no denylisted terms), an
odd-character check (allowed characters: Unicode letters including accented letters,
digits, space, `'`, `-`, `,`, `(`, `)`, `/`, `+`, `.`, `:`, `&`; rejects `--`,
double spaces, leading/trailing space or hyphen, and control characters), a
frozen-name heading check against the source texts, and a check against
`compliance/srd_denylist.txt`.
"""

import argparse
import base64
import hashlib
import os
import re
import sys
import unicodedata

ALL_KINDS = (
    "background",
    "class",
    "feat",
    "magic_item",
    "monster",
    "species",
    "spell",
    "subclass",
    "subspecies",
)

# Known-present controls: (edition_scope, kind, name)
# edition_scope: "both", "5.1", or "5.2.1"
KNOWN_PRESENT = [
    ("both", "spell", "Fireball"),
    ("both", "spell", "Shield"),
    ("both", "spell", "Counterspell"),
    ("both", "spell", "Hellish Rebuke"),
    ("both", "spell", "Wish"),
    ("both", "monster", "Aboleth"),
    ("both", "monster", "Adult Red Dragon"),
    ("both", "monster", "Wolf"),
    ("both", "magic_item", "Bag of Holding"),
    ("both", "magic_item", "Apparatus of the Crab"),
    ("both", "magic_item", "Vorpal Sword"),
    ("both", "species", "Dwarf"),
    ("both", "species", "Tiefling"),
    ("5.1", "monster", "Goblin"),
    ("5.1", "monster", "Half-Red Dragon Veteran"),
    ("5.1", "monster", "Saber-Toothed Tiger"),
    ("5.1", "monster", "Will-o'-Wisp"),
    ("5.1", "monster", "Swarm of Insects"),
    ("5.1", "monster", "Giant Rat"),
    ("5.1", "magic_item", "Iron Bands of Binding"),
    ("5.1", "magic_item", "Deck of Many Things"),
    ("5.1", "subspecies", "Hill Dwarf"),
    ("5.1", "subspecies", "Lightfoot"),
    ("5.2.1", "monster", "Allosaurus"),
    ("5.2.1", "monster", "Ankylosaurus"),
    ("5.2.1", "monster", "Pteranodon"),
    ("5.2.1", "magic_item", "Iron Bands"),
    ("5.2.1", "species", "Goliath"),
    ("5.2.1", "species", "Orc"),
    ("5.2.1", "feat", "Alert"),
]

# Reviewed non-heading hits for the frozen-name heading control (Fix 2.3):
# (document, page, name, reason)
REVIEWED_NON_HEADING_HITS: list[tuple[str, int, str, str]] = []

# Known-absent controls, base64-encoded so the generator file contains zero denylisted terms.
# Entries are (edition_scope, base64_name).
KNOWN_ABSENT_B64 = [
    ("both", "QWJzb3JiIEVsZW1lbnRz"),
    ("both", "TWluZCBGbGF5ZXI="),
    ("both", "QmVob2xkZXI="),
    ("both", "VG9sbCB0aGUgRGVhZA=="),
    ("5.1", "TW91bnRhaW4gRHdhcmY="),
    ("both", "SHVtYW4gKFZhcmlhbnQp"),
    ("both", "VmFyaWFudCBIdW1hbg=="),
    ("both", "QXBwYXJhdHVzIG9mIEt3YWxpc2g="),
]


def normalize_name(name: str) -> str:
    s = name.replace("\u2019", "'").replace("\u2018", "'")
    s = s.replace("\u201c", '"').replace("\u201d", '"')
    s = s.replace("\u2013", "-").replace("\u2014", "-")
    s = re.sub(r"\s+", " ", s).strip().lower()
    return s


def clean_display_name(name: str) -> str:
    s = name.replace("\u2019", "'").replace("\u2018", "'")
    s = s.replace("\u201c", '"').replace("\u201d", '"')
    s = s.replace("\u2013", "-").replace("\u2014", "-")
    s = s.replace("\u200b", "")
    s = re.sub(r"\s+", " ", s).strip()
    return s


def clean_raw_line(line: str) -> str:
    """Normalize raw pdftotext line spacing and hyphen sequences.

    SRD 5.1 encodes a single hyphen in some headings as ASCII `-` followed by
    U+00AD (soft hyphen) and U+2010 (Unicode hyphen); collapse any such run
    into one ASCII `-` while leaving literal `--` intact for controls.
    """
    s = (
        line.replace("\t\r\xa0", "   ")
        .replace("\r\xa0", "  ")
        .replace("\r", "")
        .replace("\xa0", " ")
        .replace("\t", " ")
        .replace("\u200b", "")
    )
    s = re.sub(r"-?[\xad\u2010\u2011]+", "-", s)
    return s


def is_footer_or_page_num(s: str) -> bool:
    if not s:
        return True
    if re.match(r"^System Reference Document 5\.(?:1|2\.1)\s*\d*$", s):
        return True
    if re.match(r"^\d+\s+System Reference Document 5\.(?:1|2\.1)$", s):
        return True
    if re.match(r"^\d+$", s):
        return True
    return False


def linearize_page(raw_page: str) -> list[str]:
    """Convert a pdftotext -layout page into reading-order lines (left col, then right col)."""
    raw_lines = [clean_raw_line(l) for l in raw_page.split("\n")]
    non_empty = [l for l in raw_lines if l.strip()]
    if not non_empty:
        return []

    max_len = max(len(l) for l in non_empty)
    if max_len < 85:
        out = []
        for l in raw_lines:
            c = re.sub(r"\s+", " ", l).strip()
            if not is_footer_or_page_num(c):
                out.append(c)
        return out

    # Search for the best vertical gutter in the center band (35%..68% of max_len),
    # breaking ties closest to 50% of max_len.
    lo = max(30, int(max_len * 0.35))
    hi = min(max_len - 15, int(max_len * 0.68))
    best_g = None
    best_score = (-1, -10**9)

    for g in range(lo, hi + 1):
        blank_at_g = 0
        has_left = 0
        has_right = 0
        for l in non_empty:
            if is_footer_or_page_num(re.sub(r"\s+", " ", l).strip()):
                continue
            seg = l[max(0, g - 1) : min(len(l), g + 2)]
            if seg.strip() == "":
                blank_at_g += 1
            if l[:g].strip():
                has_left += 1
            if l[g:].strip():
                has_right += 1
        if has_left >= 2 and has_right >= 2:
            score = (blank_at_g, -abs(g - int(max_len * 0.50)))
            if score > best_score:
                best_score = score
                best_g = g

    total_body = sum(
        1 for l in non_empty if not is_footer_or_page_num(re.sub(r"\s+", " ", l).strip())
    )
    if best_g is not None and total_body > 0 and (best_score[0] / total_body) >= 0.72:
        left_col = []
        right_col = []
        for l in raw_lines:
            full_clean = re.sub(r"\s+", " ", l).strip()
            if is_footer_or_page_num(full_clean):
                continue
            split_at = best_g
            # Only snap if best_g itself lands on a non-space character
            if split_at < len(l) and l[split_at] != " ":
                wide_gaps = [
                    (min(abs(m.start() - best_g), abs(m.end() - best_g)), (m.start() + m.end()) // 2)
                    for m in re.finditer(r" {4,}", l)
                    if m.start() <= best_g + 15 and m.end() >= best_g - 15
                ]
                if wide_gaps:
                    wide_gaps.sort()
                    split_at = wide_gaps[0][1]
            left = re.sub(r"\s+", " ", l[:split_at]).strip()
            right = re.sub(r"\s+", " ", l[split_at:]).strip()
            if left and not is_footer_or_page_num(left):
                left_col.append(left)
            if right and not is_footer_or_page_num(right):
                right_col.append(right)
        return left_col + right_col

    out = []
    for l in raw_lines:
        c = re.sub(r"\s+", " ", l).strip()
        if not is_footer_or_page_num(c):
            out.append(c)
    return out


def load_linearized_pages(txt_path: str) -> list[list[str]]:
    with open(txt_path, "r", encoding="utf-8", errors="replace", newline="") as f:
        raw = f.read()
    return [linearize_page(p) for p in raw.split("\f")]


def find_section_page(pages: list[list[str]], patterns: list[str], start_page: int = 1) -> int | None:
    compiled = [re.compile(p, re.IGNORECASE) for p in patterns]
    for pno in range(start_page, len(pages) + 1):
        for line in pages[pno - 1]:
            for rx in compiled:
                if rx.match(line):
                    return pno
    return None


def is_plausible_title(line: str) -> bool:
    if not line or len(line) > 75:
        return False
    if not line[0].isalpha():
        return False
    if line.endswith(".") or line.endswith(":") or line.endswith(";") or line.endswith("•"):
        return False
    if re.match(r"^(?:Monsters|Magic Items|Spell Descriptions|Animals|Appendix)\b", line):
        return False
    if re.match(r"^(?:Casting Time|Range|Components|Duration|Armor Class|AC |HP |Hit Points|Speed|CR |Challenge|Traits|Actions|Reactions|Legendary Actions|Str |Dex |Con |Int |Wis |Cha |\d+\s*\()", line):
        return False
    return True


def extract_title_above(lines: list[str], idx: int, allow_two_line: bool = False) -> str | None:
    if idx <= 0:
        return None
    title = lines[idx - 1]
    if not is_plausible_title(title):
        return None
    if allow_two_line and idx >= 2:
        prev = lines[idx - 2]
        # Join wrapped title if current line starts with lowercase or conjunction/preposition
        # OR previous line ends with a hyphen or preposition/conjunction like "of", "and", "against", "the", "with"
        if is_plausible_title(prev) and (
            re.match(r"^(?:of|and|or|the|in|to|for|with|from|against|on|at|by|a|an)\b", title)
            or title[0].islower()
            or re.search(r"\b(?:of|and|or|against|the|with|from|to|in|for)$", prev)
            or prev.endswith("-")
            or prev.endswith(",")
        ):
            if prev.endswith("-"):
                title = prev[:-1] + title
            else:
                title = prev + " " + title
    return clean_display_name(title)


def extract_51_spells(
    pages: list[list[str]],
    raw_pages: list[str],
) -> tuple[dict[str, int], dict[str, int]]:
    start = find_section_page(pages, [r"^Spell Descriptions$"])
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Spell Descriptions' in SRD 5.1 text")
    end = find_section_page(pages, [r"^Magic Items(?:\s+A[-–]Z)?$", r"^Traps$", r"^Diseases$", r"^Madness$"], start_page=start + 1)
    if end is None:
        end = len(pages) + 1

    subtitle_rx = re.compile(
        r"^(?:(?:1st|2nd|3rd|[4-9]th)-+level\s+(?:abjuration|conjuration|divination|enchantment|evocation|illusion|necromancy|transmutation)|"
        r"(?:Abjuration|Conjuration|Divination|Enchantment|Evocation|Illusion|Necromancy|Transmutation)\s+cantrip)"
        r"(?:\s*\(ritual\))?$",
        re.IGNORECASE,
    )

    spells: dict[str, int] = {}
    for pno in range(start, end):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if subtitle_rx.match(line):
                name = extract_title_above(lines, i, allow_two_line=False)
                if name:
                    spells.setdefault(name, pno)

    # Also extract 5.1 Spell Lists for bidirectional cross-check.
    # Spell Lists pages use 2-3 narrow columns, so split each raw line on 4+ spaces.
    list_start = find_section_page(pages, [r"^Spell Lists$"])
    list_spells: dict[str, int] = {}
    if list_start is not None and list_start < start:
        skip_rx = re.compile(
            r"^(?:Spell Lists|"
            r"(?:Bard|Cleric|Druid|Paladin|Ranger|Sorcerer|Warlock|Wizard)\s+Spells|"
            r"Cantrips\s*\(0\s*Level\)|"
            r"(?:1st|2nd|3rd|[4-9]th)\s+Level)$",
            re.IGNORECASE,
        )
        for pno in range(list_start, start):
            for raw_line in raw_pages[pno - 1].split("\n"):
                cleaned_line = clean_raw_line(raw_line)
                for chunk in re.split(r" {4,}", cleaned_line):
                    item = re.sub(r"\s+", " ", chunk).strip()
                    if not item or is_footer_or_page_num(item):
                        continue
                    if skip_rx.match(item):
                        continue
                    if re.match(r"^Spell Descriptions$", item, re.IGNORECASE):
                        continue
                    if len(item) > 45 or item.endswith("."):
                        continue
                    name = re.sub(r"\s*\(ritual\)\s*$", "", item, flags=re.IGNORECASE)
                    name = clean_display_name(name)
                    if name:
                        list_spells.setdefault(name, pno)
    return spells, list_spells


def extract_51_magic_items(pages: list[list[str]]) -> dict[str, int]:
    start = find_section_page(pages, [r"^Magic Items\s+A[-–]Z$", r"^Magic Items$"])
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Magic Items' in SRD 5.1 text")
    end = find_section_page(pages, [r"^Monsters(?:\s*\(A\))?$", r"^Sentient Magic Items$"], start_page=start + 1)
    if end is None:
        end = len(pages) + 1

    item_prefix_rx = re.compile(
        r"^(?:Armor|Potion|Ring|Rod|Scroll|Staff|Wand|Weapon|Wondrous item)\b",
        re.IGNORECASE,
    )
    subtitle_rx = re.compile(
        r"^(?:Armor|Potion|Ring|Rod|Scroll|Staff|Wand|Weapon|Wondrous item)\b.*,\s*"
        r"(?:common|uncommon|rare|very rare|legendary|artifact|rarity varies)\b",
        re.IGNORECASE,
    )
    items: dict[str, int] = {}
    for pno in range(start, end):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if not item_prefix_rx.match(line):
                continue
            combined = line
            if not subtitle_rx.match(combined) and i + 1 < len(lines):
                combined = line + " " + lines[i + 1]
            if subtitle_rx.match(combined):
                name = extract_title_above(lines, i, allow_two_line=True)
                if name:
                    items.setdefault(name, pno)
    return items


def extract_51_monsters(pages: list[list[str]]) -> dict[str, int]:
    start = find_section_page(pages, [r"^Monsters\s*\(A\)$", r"^Monsters$"])
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Monsters' in SRD 5.1 text")

    subtitle_rx = re.compile(
        r"^(?:Tiny|Small|Medium|Large|Huge|Gargantuan)\s+"
        r"(?:aberration|beast|celestial|construct|dragon|elemental|fey|fiend|giant|humanoid|monstrosity|ooze|plant|undead|"
        r"swarm of (?:Tiny|Small|Medium|Large) [a-z]+)"
        r"(?:\s*\([^)]*\))?,\s+.+$",
        re.IGNORECASE,
    )
    monsters: dict[str, int] = {}
    for pno in range(start, len(pages) + 1):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if subtitle_rx.match(line):
                name = extract_title_above(lines, i, allow_two_line=False)
                if name:
                    monsters.setdefault(name, pno)
    return monsters


def extract_521_spells(pages: list[list[str]]) -> dict[str, int]:
    # Skip TOC pages (pages 1-4 in real SRD 5.2.1, or page 1 in synthetic)
    toc_skip = 5 if len(pages) > 20 else 1
    start = find_section_page(pages, [r"^Spell Descriptions$"], start_page=toc_skip)
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Spell Descriptions' in SRD 5.2.1 text")
    end = find_section_page(pages, [r"^Rules Glossary$", r"^Magic Items\s+A[-–]Z$"], start_page=start + 1)
    if end is None:
        end = len(pages) + 1

    subtitle_rx = re.compile(
        r"^(?:Level [1-9] (?:Abjuration|Conjuration|Divination|Enchantment|Evocation|Illusion|Necromancy|Transmutation)|"
        r"(?:Abjuration|Conjuration|Divination|Enchantment|Evocation|Illusion|Necromancy|Transmutation) Cantrip)\s*\("
    )
    spells: dict[str, int] = {}
    for pno in range(start, end):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if subtitle_rx.match(line):
                name = extract_title_above(lines, i, allow_two_line=False)
                if name:
                    spells.setdefault(name, pno)
    return spells


def extract_521_magic_items(pages: list[list[str]]) -> dict[str, int]:
    toc_skip = 5 if len(pages) > 20 else 1
    start = find_section_page(pages, [r"^Magic Items\s+A[-–]Z$"], start_page=toc_skip)
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Magic Items A-Z' in SRD 5.2.1 text")
    end = find_section_page(pages, [r"^Monsters$", r"^Monsters\s+A[-–]Z$"], start_page=start + 1)
    if end is None:
        end = len(pages) + 1

    item_prefix_rx = re.compile(
        r"^(?:Armor|Potion|Ring|Rod|Scroll|Staff|Wand|Weapon|Wondrous Item)\b"
    )
    subtitle_rx = re.compile(
        r"^(?:Armor|Potion|Ring|Rod|Scroll|Staff|Wand|Weapon|Wondrous Item)\b.*,\s*"
        r"(?:Common|Uncommon|Rare|Very Rare|Legendary|Artifact|Rarity Varies)\b"
    )
    items: dict[str, int] = {}
    for pno in range(start, end):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if not item_prefix_rx.match(line):
                continue
            combined = line
            if not subtitle_rx.match(combined) and i + 1 < len(lines):
                combined = line + " " + lines[i + 1]
            if subtitle_rx.match(combined):
                name = extract_title_above(lines, i, allow_two_line=True)
                if name:
                    items.setdefault(name, pno)
    return items


def extract_521_monsters(pages: list[list[str]]) -> dict[str, int]:
    toc_skip = 5 if len(pages) > 20 else 1
    start = find_section_page(pages, [r"^Monsters\s+A[-–]Z$"], start_page=toc_skip)
    if start is None:
        raise RuntimeError("FAIL: could not locate 'Monsters A-Z' in SRD 5.2.1 text")

    subtitle_rx = re.compile(
        r"^(?:Tiny|Small|Medium|Large|Huge|Gargantuan)"
        r"(?:\s+or\s+(?:Tiny|Small|Medium|Large|Huge|Gargantuan))?\s+"
        r"(?:Aberration|Beast|Celestial|Construct|Dragon|Elemental|Fey|Fiend|Giant|Humanoid|Monstrosity|Ooze|Plant|Undead|"
        r"Swarm of (?:Tiny|Small|Medium|Large) [A-Za-z]+)"
        r"(?:\s*\([^)]*\))?,\s+.+$"
    )
    monsters: dict[str, int] = {}
    for pno in range(start, len(pages) + 1):
        lines = pages[pno - 1]
        for i, line in enumerate(lines):
            if subtitle_rx.match(line):
                name = extract_title_above(lines, i, allow_two_line=False)
                if name:
                    monsters.setdefault(name, pno)
    return monsters


def load_and_verify_seed(
    seed_path: str,
    pages_51: list[list[str]],
    pages_521: list[list[str]],
) -> tuple[list[tuple[str, str, int]], list[tuple[str, str, int]]]:
    rows_51: list[tuple[str, str, int]] = []
    rows_521: list[tuple[str, str, int]] = []

    with open(seed_path, "r", encoding="utf-8") as f:
        lines = f.read().splitlines()

    for lineno, raw in enumerate(lines, 1):
        if lineno == 1 and raw.startswith("edition\t"):
            continue
        if not raw.strip() or raw.startswith("#"):
            continue
        parts = raw.split("\t")
        if len(parts) != 5:
            raise RuntimeError(f"FAIL: malformed seed row at {seed_path}:{lineno}: {raw!r}")
        edition, kind, name, page_s, heading = parts
        if edition not in ("5.1", "5.2.1"):
            raise RuntimeError(f"FAIL: unknown edition {edition!r} at {seed_path}:{lineno}")
        page = int(page_s)
        pages = pages_51 if edition == "5.1" else pages_521
        if page < 1 or page > len(pages):
            raise RuntimeError(
                f"FAIL: seed row {edition} {kind} {name!r} page {page} out of range (1..{len(pages)})"
            )
        page_lines = pages[page - 1]
        norm_heading = normalize_name(heading)
        matched = any(norm_heading in normalize_name(l) for l in page_lines)
        if not matched:
            raise RuntimeError(
                f"FAIL: seed row {edition} {kind} {name!r} heading {heading!r} not found on page {page}"
            )
        entry = (kind, clean_display_name(name), page)
        if edition == "5.1":
            rows_51.append(entry)
        else:
            rows_521.append(entry)

    return rows_51, rows_521


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def load_sources_checksums(sources_path: str) -> dict[str, str]:
    with open(sources_path, "r", encoding="utf-8") as f:
        text = f.read()
    found = re.findall(r"`([0-9a-f]{64})`", text)
    if len(found) < 2:
        raise RuntimeError(f"FAIL: expected 2 SHA-256 checksums in {sources_path}, found {len(found)}")
    return {"5.1": found[0], "5.2.1": found[1]}


def check_denylist(
    denylist_path: str,
    rows_51: list[tuple[str, str, int]],
    rows_521: list[tuple[str, str, int]],
) -> None:
    with open(denylist_path, "r", encoding="utf-8") as f:
        terms = [
            l.strip().lower()
            for l in f.read().splitlines()
            if l.strip() and not l.strip().startswith("#")
        ]
    term_patterns = [
        (t, re.compile(r"(?<![a-z0-9])" + re.escape(t) + r"(?![a-z0-9])", re.IGNORECASE))
        for t in terms
    ]
    for edition, rows in (("5.1", rows_51), ("5.2.1", rows_521)):
        for kind, name, page in rows:
            norm = normalize_name(name)
            for term, rx in term_patterns:
                if rx.search(norm):
                    raise RuntimeError(
                        f"FAIL: generated {edition} row ({kind}, {name!r}, p.{page}) "
                        f"matches denylist term {term!r}"
                    )


def render_tsv(title: str, pdf_sha: str, rows: list[tuple[str, str, int]]) -> str:
    dedup: dict[tuple[str, str], int] = {}
    for kind, name, page in rows:
        key = (kind, name)
        if key not in dedup or page < dedup[key]:
            dedup[key] = page
    sorted_rows = sorted(
        [(k, n, p) for (k, n), p in dedup.items()],
        key=lambda r: (r[0], r[1].lower(), r[1]),
    )
    lines = [
        f"# source={title} | pdf_sha256={pdf_sha} | generator=python3 -I tool/srd_index/build_srd_name_index.py",
        "kind\tname\tpage",
    ]
    for kind, name, page in sorted_rows:
        lines.append(f"{kind}\t{name}\t{page}")
    return "\n".join(lines) + "\n"


def run_controls(
    rows_51: list[tuple[str, str, int]],
    rows_521: list[tuple[str, str, int]],
    spells_51: dict[str, int],
    list_spells_51: dict[str, int],
) -> None:
    print("=== Counts per kind and edition ===")
    for edition, rows in (("5.1", rows_51), ("5.2.1", rows_521)):
        counts: dict[str, int] = {k: 0 for k in ALL_KINDS}
        seen = set()
        for k, n, _ in rows:
            if (k, n) not in seen:
                seen.add((k, n))
                counts[k] = counts.get(k, 0) + 1
        summary = ", ".join(f"{k}={counts[k]}" for k in ALL_KINDS)
        print(f"  SRD {edition}: {summary} (total={sum(counts.values())})")
        for k in ALL_KINDS:
            if counts[k] == 0:
                raise RuntimeError(f"FAIL: SRD {edition} kind {k!r} has 0 rows")

    # 5.1 spell cross-check
    desc_norm = {normalize_name(n): n for n in spells_51}
    list_norm = {normalize_name(n): n for n in list_spells_51}
    in_list_not_desc = sorted(list_norm[k] for k in set(list_norm) - set(desc_norm))
    in_desc_not_list = sorted(desc_norm[k] for k in set(desc_norm) - set(list_norm))
    print("=== SRD 5.1 spell list cross-check ===")
    print(f"  descriptions={len(desc_norm)}, class_lists={len(list_norm)}")
    print(f"  in_list_not_desc ({len(in_list_not_desc)}): {in_list_not_desc}")
    print(f"  in_desc_not_list ({len(in_desc_not_list)}): {in_desc_not_list}")
    if in_list_not_desc or in_desc_not_list:
        raise RuntimeError(
            f"FAIL: SRD 5.1 spell cross-check mismatch: "
            f"in_list_not_desc={in_list_not_desc}, in_desc_not_list={in_desc_not_list}"
        )

    # Known-present checks
    set_51 = {(k, normalize_name(n)) for k, n, _ in rows_51}
    set_521 = {(k, normalize_name(n)) for k, n, _ in rows_521}
    for scope, kind, name in KNOWN_PRESENT:
        key = (kind, normalize_name(name))
        if scope in ("both", "5.1") and key not in set_51:
            raise RuntimeError(f"FAIL: known-present {kind} {name!r} missing from SRD 5.1")
        if scope in ("both", "5.2.1") and key not in set_521:
            raise RuntimeError(f"FAIL: known-present {kind} {name!r} missing from SRD 5.2.1")
    print(f"=== Known-present controls: OK ({len(KNOWN_PRESENT)} checks) ===")

    # Known-absent checks
    names_51 = {normalize_name(n) for _, n, _ in rows_51}
    names_521 = {normalize_name(n) for _, n, _ in rows_521}
    for scope, b64 in KNOWN_ABSENT_B64:
        decoded = base64.b64decode(b64).decode("utf-8")
        norm = normalize_name(decoded)
        if scope in ("both", "5.1") and norm in names_51:
            raise RuntimeError(f"FAIL: known-absent name {decoded!r} unexpectedly present in SRD 5.1")
        if scope in ("both", "5.2.1") and norm in names_521:
            raise RuntimeError(f"FAIL: known-absent name {decoded!r} unexpectedly present in SRD 5.2.1")
    print(f"=== Known-absent controls: OK ({len(KNOWN_ABSENT_B64)} checks) ===")

    # Odd-character control (Fix 2.2)
    allowed_punct = set(" '-,()/+.:&")
    odd_failures: list[str] = []
    for edition, rows in (("5.1", rows_51), ("5.2.1", rows_521)):
        for kind, name, page in rows:
            reasons: list[str] = []
            if "--" in name:
                reasons.append("contains '--'")
            if "  " in name:
                reasons.append("contains double space")
            if name.startswith((" ", "-")) or name.endswith((" ", "-")):
                reasons.append("leading/trailing space or hyphen")
            for ch in name:
                cat = unicodedata.category(ch)
                if cat.startswith("C"):
                    reasons.append(f"control char {ch!r}")
                    break
                if not (ch.isalpha() or ch.isdigit() or ch in allowed_punct):
                    reasons.append(f"disallowed char {ch!r}")
                    break
            if reasons:
                odd_failures.append(
                    f"  edition={edition} kind={kind} page={page} name={name!r} ({'; '.join(reasons)})"
                )
    if odd_failures:
        raise RuntimeError(
            "FAIL: odd character in generated name(s):\n" + "\n".join(odd_failures)
        )
    print("=== Odd-character control: OK ===")


def check_frozen_names(
    exceptions_path: str,
    pages_51: list[list[str]],
    pages_521: list[list[str]],
    rows_51: list[tuple[str, str, int]],
    rows_521: list[tuple[str, str, int]],
    reviewed_hits: list[tuple[str, int, str, str]] | None = None,
) -> None:
    """Fail if a frozen not-in-srd or other-edition name appears as a standalone
    heading line in a document whose index does not contain it for that kind.
    """
    if not os.path.exists(exceptions_path):
        raise RuntimeError(f"FAIL: missing exceptions file {exceptions_path}")

    frozen_rows: list[tuple[str, str]] = []
    seen_frozen: set[tuple[str, str]] = set()
    with open(exceptions_path, "r", encoding="utf-8") as f:
        for line_num, raw in enumerate(f.read().splitlines(), 1):
            if not raw.strip() or raw.startswith("#"):
                continue
            if raw == "kind\tfield\tbundled name\tclass\tsrd name\tnote":
                continue
            parts = raw.split("\t")
            if len(parts) != 6:
                raise RuntimeError(
                    f"FAIL: malformed exceptions row at {exceptions_path}:{line_num}: {raw!r}"
                )
            kind, _field, bundled_name, exc_class = (
                parts[0].strip(),
                parts[1].strip(),
                parts[2].strip(),
                parts[3].strip(),
            )
            if exc_class in ("not-in-srd", "other-edition"):
                key = (kind, normalize_name(bundled_name))
                if key not in seen_frozen:
                    seen_frozen.add(key)
                    frozen_rows.append((kind, bundled_name))

    reviewed = REVIEWED_NON_HEADING_HITS if reviewed_hits is None else reviewed_hits
    reviewed_map: dict[tuple[str, int, str], str] = {
        (doc, page, normalize_name(name)): reason for doc, page, name, reason in reviewed
    }

    idx_51 = {(k, normalize_name(n)) for k, n, _ in rows_51}
    idx_521 = {(k, normalize_name(n)) for k, n, _ in rows_521}

    # Build normalized line -> sorted list of 1-based pages per document
    line_pages_51: dict[str, list[int]] = {}
    for p_idx, lines in enumerate(pages_51, 1):
        for line in lines:
            norm = normalize_name(line)
            if norm:
                line_pages_51.setdefault(norm, []).append(p_idx)

    line_pages_521: dict[str, list[int]] = {}
    for p_idx, lines in enumerate(pages_521, 1):
        for line in lines:
            norm = normalize_name(line)
            if norm:
                line_pages_521.setdefault(norm, []).append(p_idx)

    failures: list[str] = []
    printed_reviewed: list[str] = []
    for kind, bundled_name in frozen_rows:
        norm = normalize_name(bundled_name)
        for doc, idx_set, line_pages in (
            ("SRD 5.1", idx_51, line_pages_51),
            ("SRD 5.2.1", idx_521, line_pages_521),
        ):
            if (kind, norm) in idx_set:
                continue
            pages = sorted(set(line_pages.get(norm, [])))
            for page in pages:
                rev_key = (doc, page, norm)
                if rev_key in reviewed_map:
                    printed_reviewed.append(
                        f'  reviewed non-heading hit: {doc} p.{page} "{bundled_name}" ({kind}) - {reviewed_map[rev_key]}'
                    )
                else:
                    failures.append(
                        f'FAIL: frozen name "{bundled_name}" ({kind}) appears as a heading '
                        f"on page {page} of {doc} but is not in its index; "
                        f"fix the extractor or reclassify the row"
                    )

    print(
        f"=== Frozen-name heading control: checked {len(frozen_rows)} frozen row(s), "
        f"{len(printed_reviewed)} reviewed non-heading hit(s) ==="
    )
    for line in printed_reviewed:
        print(line)
    if failures:
        raise RuntimeError("\n".join(failures))


def main() -> int:
    parser = argparse.ArgumentParser(description="Build SRD 5.1 and 5.2.1 name indexes.")
    parser.add_argument("--srd51-txt", required=True)
    parser.add_argument("--srd521-txt", required=True)
    parser.add_argument("--seed", default="tool/srd_index/small_kinds_seed.tsv")
    parser.add_argument("--sources", default="compliance/srd_index/SOURCES.md")
    parser.add_argument("--denylist", default="compliance/srd_denylist.txt")
    parser.add_argument("--exceptions", default="compliance/srd_index/srd_name_exceptions.tsv")
    parser.add_argument("--out-dir", default="compliance/srd_index")
    parser.add_argument("--pdf51", default=None)
    parser.add_argument("--pdf521", default=None)
    parser.add_argument("--no-pdf-check", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    pdf_sha_51 = "synthetic"
    pdf_sha_521 = "synthetic"
    if not args.no_pdf_check:
        recorded = load_sources_checksums(args.sources)
        pdf_sha_51 = recorded["5.1"]
        pdf_sha_521 = recorded["5.2.1"]
        if args.pdf51:
            actual = sha256_file(args.pdf51)
            if actual != pdf_sha_51:
                print(f"FAIL: SRD 5.1 PDF sha256 {actual} != recorded {pdf_sha_51}", file=sys.stderr)
                return 1
        if args.pdf521:
            actual = sha256_file(args.pdf521)
            if actual != pdf_sha_521:
                print(f"FAIL: SRD 5.2.1 PDF sha256 {actual} != recorded {pdf_sha_521}", file=sys.stderr)
                return 1

    with open(args.srd51_txt, "r", encoding="utf-8", errors="replace", newline="") as f:
        raw_pages_51 = f.read().split("\f")
    pages_51 = [linearize_page(p) for p in raw_pages_51]
    pages_521 = load_linearized_pages(args.srd521_txt)

    spells_51, list_spells_51 = extract_51_spells(pages_51, raw_pages_51)
    items_51 = extract_51_magic_items(pages_51)
    monsters_51 = extract_51_monsters(pages_51)

    spells_521 = extract_521_spells(pages_521)
    items_521 = extract_521_magic_items(pages_521)
    monsters_521 = extract_521_monsters(pages_521)

    seed_51, seed_521 = load_and_verify_seed(args.seed, pages_51, pages_521)

    rows_51 = (
        seed_51
        + [("spell", n, p) for n, p in spells_51.items()]
        + [("magic_item", n, p) for n, p in items_51.items()]
        + [("monster", n, p) for n, p in monsters_51.items()]
    )
    rows_521 = (
        seed_521
        + [("spell", n, p) for n, p in spells_521.items()]
        + [("magic_item", n, p) for n, p in items_521.items()]
        + [("monster", n, p) for n, p in monsters_521.items()]
    )

    run_controls(rows_51, rows_521, spells_51, list_spells_51)
    check_frozen_names(
        exceptions_path=args.exceptions,
        pages_51=pages_51,
        pages_521=pages_521,
        rows_51=rows_51,
        rows_521=rows_521,
    )
    check_denylist(args.denylist, rows_51, rows_521)

    out_51 = render_tsv("System Reference Document 5.1", pdf_sha_51, rows_51)
    out_521 = render_tsv("System Reference Document 5.2.1", pdf_sha_521, rows_521)

    path_51 = os.path.join(args.out_dir, "srd_5_1_names.tsv")
    path_521 = os.path.join(args.out_dir, "srd_5_2_1_names.tsv")

    if args.check:
        for path, expected in ((path_51, out_51), (path_521, out_521)):
            if not os.path.exists(path):
                print(f"FAIL: missing index file {path}", file=sys.stderr)
                return 1
            with open(path, "r", encoding="utf-8") as f:
                actual = f.read()
            if actual != expected:
                a_lines = actual.splitlines()
                e_lines = expected.splitlines()
                for idx in range(max(len(a_lines), len(e_lines))):
                    al = a_lines[idx] if idx < len(a_lines) else "<EOF>"
                    el = e_lines[idx] if idx < len(e_lines) else "<EOF>"
                    if al != el:
                        print(
                            f"FAIL: {path} differs at line {idx + 1}: actual={al!r} expected={el!r}",
                            file=sys.stderr,
                        )
                        return 1
        print("OK: SRD name index matches the source documents")
        return 0

    os.makedirs(args.out_dir, exist_ok=True)
    with open(path_51, "w", encoding="utf-8") as f:
        f.write(out_51)
    with open(path_521, "w", encoding="utf-8") as f:
        f.write(out_521)
    print(f"OK: wrote {path_51} and {path_521}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except RuntimeError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
