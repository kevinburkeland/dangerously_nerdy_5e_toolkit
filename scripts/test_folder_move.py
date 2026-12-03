#!/usr/bin/env python3
"""Self-tests for scripts/move_folders.py and scripts/check_pure_move.py."""

import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_pure_move
import move_folders


def _git(repo: str, *args: str) -> str:
    res = subprocess.run(
        ["git", "-C", repo, *args],
        check=True,
        capture_output=True,
        text=True,
    )
    return res.stdout.strip()


def test_pure_move_and_non_pure_detection() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        _git(tmp, "init")
        _git(tmp, "config", "user.email", "test@example.com")
        _git(tmp, "config", "user.name", "Test User")

        os.makedirs(os.path.join(tmp, "lib", "theme"), exist_ok=True)
        os.makedirs(os.path.join(tmp, "lib", "screens"), exist_ok=True)
        os.makedirs(os.path.join(tmp, "test"), exist_ok=True)
        os.makedirs(os.path.join(tmp, "tool"), exist_ok=True)

        with open(os.path.join(tmp, "pubspec.yaml"), "w") as f:
            f.write("name: sample_app\n")
        with open(os.path.join(tmp, "tool", "folder_move_map.tsv"), "w") as f:
            f.write("lib/theme/\tlib/presentation/theme/\n")
        with open(os.path.join(tmp, "lib", "theme", "app_theme.dart"), "w") as f:
            f.write("class AppTheme { const AppTheme(); }\n")
        with open(os.path.join(tmp, "lib", "screens", "home.dart"), "w") as f:
            f.write("import '../theme/app_theme.dart';\nconst t = AppTheme();\n")
        with open(os.path.join(tmp, "test", "home_test.dart"), "w") as f:
            f.write("import 'package:sample_app/theme/app_theme.dart';\nconst t = AppTheme();\n")

        _git(tmp, "add", "-A")
        _git(tmp, "commit", "-m", "init")

        # 1. Pure move succeeds
        moves = move_folders.apply_moves(
            tmp,
            os.path.join(tmp, "tool", "folder_move_map.tsv"),
            ["lib/theme/"],
        )
        assert moves == {"lib/theme/app_theme.dart": "lib/presentation/theme/app_theme.dart"}
        _git(tmp, "add", "-A")
        _git(tmp, "commit", "-m", "pure move")

        problems = check_pure_move.check_pure_move_commit(tmp, "HEAD")
        assert not problems, f"Expected pure move to pass, got: {problems}"

        # Verify relative & package imports were rewritten
        home_src = open(os.path.join(tmp, "lib", "screens", "home.dart")).read()
        assert "../presentation/theme/app_theme.dart" in home_src
        test_src = open(os.path.join(tmp, "test", "home_test.dart")).read()
        assert "package:sample_app/presentation/theme/app_theme.dart" in test_src

        # 2. Non-pure move (logic change in moved file) must FAIL
        with open(
            os.path.join(tmp, "lib", "presentation", "theme", "app_theme.dart"), "w"
        ) as f:
            f.write("class AppTheme { const AppTheme(); int extra() => 1; }\n")
        _git(tmp, "add", "-A")
        _git(tmp, "commit", "-m", "sneaky edit")
        bad_problems = check_pure_move.check_pure_move_commit(tmp, "HEAD")
        assert bad_problems, "Expected check_pure_move to fail on non-URI edit"


if __name__ == "__main__":
    test_pure_move_and_non_pure_detection()
    print("test_folder_move.py: ALL PASSED")

