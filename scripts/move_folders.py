#!/usr/bin/env python3
"""Moves Dart folder groups according to tool/folder_move_map.tsv and rewrites
all Dart import/export/part/part-of URIs across lib/, test/, and tool/.
"""

import argparse
import os
import posixpath
import re
import subprocess
import sys

DIRECTIVE_RE = re.compile(
    r"^([ \t]*(?:import|export|part\s+of|part)\s+)(['\"])([^'\"]+)\2(.*)$",
    re.MULTILINE,
)


def read_pubspec_name(repo_root: str) -> str:
    pubspec = os.path.join(repo_root, "pubspec.yaml")
    with open(pubspec, "r", encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^name:\s*([A-Za-z0-9_]+)\s*$", line)
            if m:
                return m.group(1)
    raise RuntimeError(f"Could not find package name in {pubspec}")


def load_move_map(map_path: str) -> list[tuple[str, str]]:
    mappings: list[tuple[str, str]] = []
    with open(map_path, "r", encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 2:
                raise ValueError(f"Invalid TSV row in {map_path}: {raw!r}")
            raw_old = parts[0].strip().strip("/")
            raw_new = parts[1].strip().strip("/")
            old_p = raw_old if raw_old.endswith(".dart") else raw_old + "/"
            new_p = raw_new if raw_new.endswith(".dart") else raw_new + "/"
            mappings.append((old_p, new_p))
    return mappings


def list_dart_files(repo_root: str) -> list[str]:
    result = []
    for top in ("lib", "test", "tool"):
        top_dir = os.path.join(repo_root, top)
        if not os.path.isdir(top_dir):
            continue
        for root, _, files in os.walk(top_dir):
            for name in sorted(files):
                if name.endswith(".dart"):
                    abs_p = os.path.join(root, name)
                    rel_p = os.path.relpath(abs_p, repo_root).replace(os.sep, "/")
                    result.append(rel_p)
    return sorted(result)


def rewrite_uri(
    uri: str,
    old_file_dir: str,
    new_file_dir: str,
    file_moves: dict[str, str],
    pkg_name: str,
) -> str:
    if uri.startswith("dart:"):
        return uri
    pkg_prefix = f"package:{pkg_name}/"
    if uri.startswith(pkg_prefix):
        sub = uri[len(pkg_prefix) :]
        old_lib_path = f"lib/{sub}"
        if old_lib_path in file_moves:
            new_lib_path = file_moves[old_lib_path]
            if new_lib_path.startswith("lib/"):
                return pkg_prefix + new_lib_path[4:]
        return uri
    if uri.startswith("package:"):
        return uri
    # Relative URI
    resolved_old = posixpath.normpath(posixpath.join(old_file_dir, uri))
    target_new = file_moves.get(resolved_old, resolved_old)
    if resolved_old == target_new and old_file_dir == new_file_dir:
        return uri
    return posixpath.relpath(target_new, start=new_file_dir)


def rewrite_dart_content(
    content: str,
    old_file_path: str,
    new_file_path: str,
    file_moves: dict[str, str],
    pkg_name: str,
) -> str:
    old_dir = posixpath.dirname(old_file_path)
    new_dir = posixpath.dirname(new_file_path)

    def _replace(m: re.Match[str]) -> str:
        prefix, quote, uri, suffix = m.group(1), m.group(2), m.group(3), m.group(4)
        new_uri = rewrite_uri(uri, old_dir, new_dir, file_moves, pkg_name)
        return f"{prefix}{quote}{new_uri}{quote}{suffix}"

    return DIRECTIVE_RE.sub(_replace, content)


def apply_moves(
    repo_root: str,
    map_path: str,
    groups: list[str],
    use_git_mv: bool = True,
) -> dict[str, str]:
    pkg_name = read_pubspec_name(repo_root)
    all_mappings = load_move_map(map_path)
    selected_prefixes = [
        g.strip("/") if g.strip("/").endswith(".dart") else g.strip("/") + "/"
        for g in groups
    ]
    active = [
        (old_p, new_p)
        for (old_p, new_p) in all_mappings
        if not selected_prefixes or old_p in selected_prefixes
    ]
    if selected_prefixes:
        found = {old_p for old_p, _ in active}
        missing = [p for p in selected_prefixes if p not in found]
        if missing:
            raise ValueError(f"Group(s) not in {map_path}: {missing}")

    dart_files = list_dart_files(repo_root)
    file_moves: dict[str, str] = {}
    for rel_path in dart_files:
        for old_p, new_p in active:
            if old_p.endswith(".dart"):
                if rel_path == old_p:
                    file_moves[rel_path] = new_p
                    break
            elif rel_path.startswith(old_p):
                file_moves[rel_path] = new_p + rel_path[len(old_p) :]
                break

    if not file_moves:
        return {}

    # Move files first
    for old_rel, new_rel in sorted(file_moves.items()):
        old_abs = os.path.join(repo_root, old_rel)
        new_abs = os.path.join(repo_root, new_rel)
        os.makedirs(os.path.dirname(new_abs), exist_ok=True)
        if use_git_mv:
            subprocess.run(
                ["git", "-C", repo_root, "mv", old_rel, new_rel],
                check=True,
                capture_output=True,
                text=True,
            )
        else:
            os.rename(old_abs, new_abs)

    # Rewrite imports/exports/parts across all Dart files (moved and unmoved)
    updated_dart_files = list_dart_files(repo_root)
    reverse_moves = {v: k for k, v in file_moves.items()}
    for new_rel in updated_dart_files:
        old_rel = reverse_moves.get(new_rel, new_rel)
        abs_p = os.path.join(repo_root, new_rel)
        with open(abs_p, "r", encoding="utf-8") as f:
            orig = f.read()
        rewritten = rewrite_dart_content(orig, old_rel, new_rel, file_moves, pkg_name)
        if rewritten != orig:
            with open(abs_p, "w", encoding="utf-8") as f:
                f.write(rewritten)

    return file_moves


def main() -> int:
    parser = argparse.ArgumentParser(description="Move Dart folders and rewrite URIs.")
    parser.add_argument("--repo", default=".", help="Repo root")
    parser.add_argument("--map", default="tool/folder_move_map.tsv", help="TSV move map")
    parser.add_argument(
        "--group",
        action="append",
        default=[],
        help="Old prefix to move (e.g. lib/theme/). Repeat for multiple.",
    )
    parser.add_argument("--no-git", action="store_true", help="Use os.rename instead of git mv")
    args = parser.parse_args()
    moves = apply_moves(
        os.path.abspath(args.repo),
        os.path.abspath(os.path.join(args.repo, args.map)),
        args.group,
        use_git_mv=not args.no_git,
    )
    print(f"Moved {len(moves)} file(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

