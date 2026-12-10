#!/usr/bin/env python3
"""Verify mutation output files against the slice mutation table and git branches."""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys

SECTION_HEADERS = ("ROW:", "GIT SHOW:", "ANALYZE:", "RUN:", "STATUS:")

FORBIDDEN_RUN_STRINGS = (
    "Failed to load",
    "Compilation failed",
    "Traceback (most recent call last)",
    "Unhandled exception",
    "isn't defined",
    "No tests ran",
    "No tests match",
    "command not found",
    "No such file or directory",
    "TimeoutException",
)
DART_ERROR_RE = re.compile(r"\.dart:\d+:\d+: Error:")
COMMIT_SHA_RE = re.compile(r"^commit ([0-9a-f]{40})\b", re.MULTILINE)


def run_git(repo_dir: str, args: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", repo_dir, *args],
        capture_output=True,
        text=True,
        check=False,
    )


def parse_table(table_path: str) -> list[tuple[str, dict[str, str]]]:
    if not os.path.isfile(table_path):
        raise RuntimeError(f"Table file not found: {table_path}")
    lines = open(table_path, encoding="utf-8").read().splitlines()
    if not lines:
        raise RuntimeError(f"Table file is empty: {table_path}")
    header = lines[0].split("\t")
    expected_header = ["id", "repo", "branch", "change", "run", "named_check", "expected"]
    if header != expected_header:
        raise RuntimeError(
            f"Unexpected header in {table_path}: {header} (expected {expected_header})"
        )
    rows: list[tuple[str, dict[str, str]]] = []
    for idx, raw in enumerate(lines[1:], start=2):
        if not raw.strip():
            continue
        cols = raw.split("\t")
        if len(cols) != 7:
            raise RuntimeError(
                f"Malformed table row at {table_path}:{idx}: {len(cols)} cols (expected 7)"
            )
        rows.append((raw, dict(zip(expected_header, cols))))
    return rows


def parse_deviations(notes_path: str) -> set[str]:
    deviations: set[str] = set()
    if not notes_path or not os.path.isfile(notes_path):
        return deviations
    in_open = False
    for line in open(notes_path, encoding="utf-8").read().splitlines():
        if line.startswith("## "):
            in_open = line.strip() == "## Open issues and deviations"
            continue
        if in_open:
            m = re.match(r"^\s*(?:-\s*)?Deviation:\s*([A-Za-z0-9_]+)\b", line)
            if m:
                deviations.add(m.group(1))
    return deviations


def parse_sections(content: str) -> tuple[dict[str, str] | None, str | None]:
    lines = content.splitlines()
    positions: list[tuple[int, str]] = []
    header_set = set(SECTION_HEADERS)
    for i, line in enumerate(lines):
        if line in header_set:
            positions.append((i, line))
    found_headers = tuple(h for _, h in positions)
    if found_headers != SECTION_HEADERS:
        return None, (
            f"sections missing or out of order: found {list(found_headers)}, "
            f"expected {list(SECTION_HEADERS)}"
        )
    sections: dict[str, str] = {}
    for idx, (start_line, hdr) in enumerate(positions):
        end_line = positions[idx + 1][0] if idx + 1 < len(positions) else len(lines)
        sections[hdr] = "\n".join(lines[start_line + 1 : end_line])
    return sections, None


def commit_exists_in_repo(repo_dir: str, sha: str) -> bool:
    res = run_git(repo_dir, ["cat-file", "-e", f"{sha}^{{commit}}"])
    return res.returncode == 0


def check_named_failure(run_text: str, named_check: str) -> bool:
    for line in run_text.splitlines():
        if named_check in line and "[E]" in line:
            return True
        if re.search(rf"\bFAIL\s+{re.escape(named_check)}\b", line):
            return True
        if line.startswith("FAIL:") and named_check in line:
            return True
        if re.search(rf"^\s*not ok\s+\d+\s+-\s+{re.escape(named_check)}\b", line):
            return True
    return False


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Check mutation output files.")
    parser.add_argument("--table", required=True)
    parser.add_argument("--outputs", required=True)
    parser.add_argument("--repo", action="append", required=True, help="name=path")
    parser.add_argument("--notes", default="notes/network_slice_1_progress.md")
    args = parser.parse_args(argv[1:])

    repos: dict[str, str] = {}
    for spec in args.repo:
        if "=" not in spec:
            print(f"FAIL: invalid --repo '{spec}', expected name=path", file=sys.stderr)
            return 2
        name, path = spec.split("=", 1)
        repos[name] = path

    for required_repo in ("core", "ruleset", "app"):
        if required_repo not in repos:
            print(f"FAIL: missing --repo {required_repo}=<path>", file=sys.stderr)
            return 2

    try:
        rows = parse_table(args.table)
    except RuntimeError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    deviations = parse_deviations(args.notes)
    errors: list[str] = []

    # Derive slice branch patterns from table (e.g. mutation/net2-*); fallback to mutation/*
    slice_patterns: list[str] = []
    seen_patterns: set[str] = set()
    for _raw_row, row in rows:
        m_pref = re.match(r"^(mutation/[a-z0-9]+-)", row["branch"])
        pat = f"{m_pref.group(1)}*" if m_pref else "mutation/*"
        if pat not in seen_patterns:
            seen_patterns.add(pat)
            slice_patterns.append(pat)
    if not slice_patterns:
        slice_patterns = ["mutation/*"]

    # Fetch origin in all three repos and collect remote mutation branches for this slice
    remote_branches: dict[str, dict[str, str]] = {}
    for rname, rpath in repos.items():
        fetch = run_git(rpath, ["fetch", "origin", "--prune"])
        if fetch.returncode != 0:
            errors.append(
                f"{rname}: git fetch origin failed: {fetch.stderr.strip()} (rule 2)"
            )
            remote_branches[rname] = {}
            continue
        ls = run_git(rpath, ["ls-remote", "--heads", "origin", *slice_patterns])
        if ls.returncode != 0:
            errors.append(
                f"{rname}: git ls-remote failed: {ls.stderr.strip()} (rule 2)"
            )
            remote_branches[rname] = {}
            continue
        bmap: dict[str, str] = {}
        for line in ls.stdout.splitlines():
            if not line.strip():
                continue
            sha, ref = line.split("\t", 1)
            branch_name = ref.removeprefix("refs/heads/")
            bmap[branch_name] = sha
        remote_branches[rname] = bmap

    table_branches: set[tuple[str, str]] = set()
    for _raw_row, row in rows:
        table_branches.add((row["repo"], row["branch"]))

    # Rule 7 (part 1): extra mutation/net1-* branch with no table row
    for rname, bmap in remote_branches.items():
        for bname in sorted(bmap.keys()):
            if (rname, bname) not in table_branches:
                errors.append(
                    f"{rname}/{bname}: mutation branch exists with no table row (rule 7)"
                )

    for raw_row, row in rows:
        mid = row["id"]
        rname = row["repo"]
        branch = row["branch"]
        named_check = row["named_check"]
        out_path = os.path.join(args.outputs, f"mutation_{mid}.txt")

        has_branch = branch in remote_branches.get(rname, {})

        # Rule 7 (part 2): deviation with no branch and no file
        if mid in deviations and not os.path.exists(out_path):
            if has_branch:
                errors.append(
                    f"{mid}: listed as Deviation in notes but branch {rname}/{branch} exists (rule 7)"
                )
            continue

        # Rule 1: file missing, empty, sections, ROW match
        if not os.path.isfile(out_path):
            errors.append(f"{mid}: output file missing: {out_path} (rule 1)")
            continue
        content = open(out_path, encoding="utf-8", errors="replace").read()
        if not content.strip():
            errors.append(f"{mid}: output file is empty: {out_path} (rule 1)")
            continue
        sections, sec_err = parse_sections(content)
        if sec_err is not None or sections is None:
            errors.append(f"{mid}: {sec_err} (rule 1)")
            continue

        row_lines = sections["ROW:"].splitlines()
        if not row_lines or row_lines[0] != raw_row:
            errors.append(
                f"{mid}: ROW: line does not match table row byte-for-byte (rule 1)"
            )

        # Rule 2: GIT SHOW commit SHA, branch tip, repo match, subject
        git_show = sections["GIT SHOW:"]
        m_sha = COMMIT_SHA_RE.search(git_show)
        if not m_sha:
            errors.append(f"{mid}: GIT SHOW: missing 'commit <40-char sha>' (rule 2)")
        else:
            sha = m_sha.group(1)
            expected_tip = remote_branches.get(rname, {}).get(branch)
            if expected_tip != sha:
                in_other = [
                    other
                    for other, opath in repos.items()
                    if other != rname and commit_exists_in_repo(opath, sha)
                ]
                if in_other:
                    errors.append(
                        f"{mid}: commit {sha} exists in {in_other} instead of {rname}/{branch} (rule 2)"
                    )
                else:
                    errors.append(
                        f"{mid}: commit {sha} is not tip of origin/{branch} in {rname} (tip={expected_tip}) (rule 2)"
                    )
            else:
                subj_res = run_git(repos[rname], ["show", "-s", "--format=%s", sha])
                expected_subj = f"MUTATION — do not merge: {mid}"
                if subj_res.returncode != 0 or subj_res.stdout.strip() != expected_subj:
                    errors.append(
                        f"{mid}: commit subject '{subj_res.stdout.strip()}' != '{expected_subj}' (rule 2)"
                    )

        # Rule 3: ANALYZE
        analyze_text = sections["ANALYZE:"]
        analyze_ok = ("No issues found!" in analyze_text) or any(
            ln.strip() == "syntax ok" for ln in analyze_text.splitlines()
        )
        if not analyze_ok:
            errors.append(
                f"{mid}: ANALYZE: missing 'No issues found!' or 'syntax ok' (rule 3)"
            )

        # Rule 4: forbidden strings in RUN:
        run_text = sections["RUN:"]
        for bad in FORBIDDEN_RUN_STRINGS:
            if bad in run_text:
                errors.append(
                    f"{mid}: RUN: contains forbidden text '{bad}' (rule 4)"
                )
        if DART_ERROR_RE.search(run_text):
            errors.append(
                f"{mid}: RUN: contains Dart compile error matching \\.dart:\\d+:\\d+: Error: (rule 4)"
            )

        # Rule 5: named_check present and failing
        if not check_named_failure(run_text, named_check):
            errors.append(
                f"{mid}: RUN: does not show named check '{named_check}' failing (rule 5)"
            )

        # Rule 6: clean STATUS:
        status_text = sections["STATUS:"]
        if "nothing to commit, working tree clean" not in status_text:
            errors.append(
                f"{mid}: STATUS: does not show clean working tree (rule 6)"
            )

    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1

    print(f"Checked {len(rows)} mutation(s); all outputs valid.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
