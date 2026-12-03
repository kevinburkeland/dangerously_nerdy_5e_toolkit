#!/usr/bin/env python3
"""Verifies that a commit is a pure folder move: moved/modified .dart files
only change import/export/part/part-of URIs and nothing else.
"""

import argparse
import re
import subprocess
import sys

DIRECTIVE_RE = re.compile(
    r"^([ \t]*(?:import|export|part\s+of|part)\s+)(['\"])([^'\"]+)\2(.*)$",
    re.MULTILINE,
)

# Metadata/ratchet files that must update path strings when files move.
ALLOWED_METADATA_FILES = {
    ".agents/rules/codebase_map.md",
    "test/infrastructure/compliance/big_file_ratchet_test.dart",
    "test/infrastructure/compliance/layer_import_table_test.dart",
    "test/infrastructure/compliance/no_null_monster_fact_defaults_bar_test.dart",
    "test/infrastructure/compliance/removed_test_names.txt",
    "tool/folder_move_map.tsv",
}


def normalize_dart_uris(content: str) -> str:
    return DIRECTIVE_RE.sub(r"\1\2URI\2\4", content)


def git_show(repo: str, rev: str, path: str) -> str:
    res = subprocess.run(
        ["git", "-C", repo, "show", f"{rev}:{path}"],
        capture_output=True,
        text=True,
        check=True,
    )
    return res.stdout


def check_pure_move_commit(repo: str, rev: str = "HEAD") -> list[str]:
    problems: list[str] = []
    res = subprocess.run(
        [
            "git",
            "-C",
            repo,
            "diff-tree",
            "--no-commit-id",
            "-M",
            "-r",
            "--name-status",
            rev,
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    lines = [l for l in res.stdout.splitlines() if l.strip()]
    if not lines:
        return ["No file changes in commit"]

    for line in lines:
        parts = line.split("\t")
        status = parts[0]
        if status.startswith("R"):
            old_path, new_path = parts[1], parts[2]
            if not new_path.endswith(".dart"):
                continue
            old_src = git_show(repo, f"{rev}^", old_path)
            new_src = git_show(repo, rev, new_path)
            if normalize_dart_uris(old_src) != normalize_dart_uris(new_src):
                problems.append(
                    f"Non-URI content changed in moved file {old_path} -> {new_path}"
                )
        elif status == "M":
            path = parts[1]
            if path in ALLOWED_METADATA_FILES:
                continue
            if not path.endswith(".dart"):
                problems.append(f"Unexpected non-Dart modification in move commit: {path}")
                continue
            old_src = git_show(repo, f"{rev}^", path)
            new_src = git_show(repo, rev, path)
            if normalize_dart_uris(old_src) != normalize_dart_uris(new_src):
                problems.append(
                    f"Non-URI content changed in modified file {path}"
                )
        else:
            problems.append(f"Unexpected diff status {status} in pure move commit: {parts[1:]}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description="Check that a commit is a pure move.")
    parser.add_argument("--repo", default=".", help="Repo root")
    parser.add_argument("--rev", default="HEAD", help="Commit to inspect")
    args = parser.parse_args()
    problems = check_pure_move_commit(args.repo, args.rev)
    if problems:
        for p in problems:
            print(f"FAIL: {p}")
        return 1
    print(f"Pure move verified for {args.rev}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
