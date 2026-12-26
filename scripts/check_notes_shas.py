#!/usr/bin/env python3
import sys
import os
import re
import argparse
import subprocess
import urllib.request
import urllib.error
import urllib.parse
import json
import time
import socket
import http.client
from datetime import datetime, timezone

RETRY_MAX_RETRIES = 3
RETRY_DELAY_1_SECONDS = 2
RETRY_DELAY_2_SECONDS = 4
RETRY_DELAY_3_SECONDS = 8
RETRY_DELAYS_SECONDS = (RETRY_DELAY_1_SECONDS, RETRY_DELAY_2_SECONDS, RETRY_DELAY_3_SECONDS)
DEFAULT_HTTP_TIMEOUT_SECONDS = 15


def is_git_repo(path):
    if not os.path.isdir(path):
        return False
    res = subprocess.run(['git', '-C', path, 'rev-parse', '--git-dir'],
                         capture_output=True, text=True)
    return res.returncode == 0


def is_commit_in_repo(repo, sha):
    res = subprocess.run(['git', '-C', repo, 'cat-file', '-e', f'{sha}^{{commit}}'],
                         capture_output=True, text=True)
    return res.returncode == 0


def get_commit_date(repo, sha):
    res = subprocess.run(['git', '-C', repo, 'log', '-1', '--format=%cI', sha],
                         capture_output=True, text=True)
    if res.returncode == 0 and res.stdout.strip():
        try:
            return datetime.fromisoformat(res.stdout.strip())
        except Exception:
            return None
    return None


RED_CONCLUSIONS = {'failure', 'timed_out', 'startup_failure', 'action_required'}

# Frozen notes written before Fix 1.2 required ## Fix titles section and byte-identity
FROZEN_FIX_TITLES_NOTES = {
    'bonus_slice_1_1_progress.md',
    'cleanup_slice_10_1_progress.md',
}

# Frozen notes that existed at start heads of Bonus slice 2 (exempt from Fix 1.3 cause lines and cancelled runs)
FROZEN_RED_RUNS_NOTES = {
    'bonus_slice_1_1_progress.md',
    'bonus_slice_1_progress.md',
    'cleanup_slice_10_1_progress.md',
    'cleanup_slice_10_progress.md',
    'cleanup_slice_5_progress.md',
    'cleanup_slice_6_progress.md',
    'cleanup_slice_7_progress.md',
    'cleanup_slice_8_progress.md',
    'cleanup_slice_9_progress.md',
}

# Frozen notes that existed before Cleanup slice 20 Fix 2.3 (exempt from failed-attempt disclosure rule)
FROZEN_FAILED_ATTEMPTS_NOTES = {
    'cleanup_slice_19_progress.md',
}


def is_frozen_for_failed_attempts(base_name):
    if base_name in FROZEN_RED_RUNS_NOTES or base_name in FROZEN_FAILED_ATTEMPTS_NOTES:
        return True
    if base_name.startswith('bonus_slice_'):
        return True
    m = re.match(r'^cleanup_slice_(\d+)_progress\.md$', base_name)
    if m and int(m.group(1)) < 20:
        return True
    return False

# Frozen notes that existed at start heads of Cleanup slice 11 (exempt from Fix 2.4 ancestor and same-repo rule)
# Bonus slice 2 notes name 9dceefe2... for 1.1 run 42936489472, which Fix 2.4 would reject.
FROZEN_FIX_COMMIT_ANCESTOR_NOTES = {
    'bonus_slice_1_1_progress.md',
    'bonus_slice_1_progress.md',
    'bonus_slice_2_progress.md',
    'bonus_slice_3_progress.md',
    'cleanup_slice_10_1_progress.md',
    'cleanup_slice_10_progress.md',
    'cleanup_slice_5_progress.md',
    'cleanup_slice_6_progress.md',
    'cleanup_slice_7_progress.md',
    'cleanup_slice_8_progress.md',
    'cleanup_slice_9_progress.md',
}

# Frozen notes that existed before Cleanup slice 12 (exempt from Fix 2.2 strict descendant step row checks)
# Slice 11 notes Step 1 row names the start head (corrected under Open issues and deviations in slice 12).
FROZEN_STEP_ROW_ANCESTOR_NOTES = {
    'cleanup_slice_11_progress.md',
    'test_progress.md',
    'test_progress_ns55.md',
    'test_progress_ns56.md',
    'test_progress_ns57.md',
}

# Frozen notes that existed before Cleanup slice 16 (exempt from Fix 1.3 ticked step row run-id requirement)
# Slice 14 Step 6 and Slice 15 Step 7 rows carry a second bare SHA without ' run <id>'.
FROZEN_TICKED_STEP_RUN_NOTES = {
    'cleanup_slice_14_progress.md',
    'cleanup_slice_15_progress.md',
}

# Frozen notes that existed at start heads of Network slice 8 (exempt from Fix 1.6 Rule B predecessor check)
FROZEN_PREDECESSOR_RED_RUNS_NOTES = {
    'bonus_slice_1_1_progress.md',
    'bonus_slice_1_progress.md',
    'bonus_slice_2_progress.md',
    'bonus_slice_3_progress.md',
    'cleanup_slice_10_1_progress.md',
    'cleanup_slice_10_progress.md',
    'cleanup_slice_11_progress.md',
    'cleanup_slice_12_progress.md',
    'cleanup_slice_13_progress.md',
    'cleanup_slice_14_progress.md',
    'cleanup_slice_15_progress.md',
    'cleanup_slice_16_progress.md',
    'cleanup_slice_17_progress.md',
    'cleanup_slice_18_progress.md',
    'cleanup_slice_19_progress.md',
    'cleanup_slice_20_progress.md',
    'cleanup_slice_5_progress.md',
    'cleanup_slice_6_progress.md',
    'cleanup_slice_7_progress.md',
    'cleanup_slice_8_progress.md',
    'cleanup_slice_9_progress.md',
    'mutation_evidence_backfill.md',
    'network_slice_1_progress.md',
    'network_slice_2_progress.md',
    'network_slice_3_progress.md',
    'network_slice_4_progress.md',
    'network_slice_5_progress.md',
    'network_slice_6_progress.md',
    'network_slice_7_progress.md',
    'review_fix_slice_1_progress.md',
    'review_fix_slice_2_progress.md',
}


def parse_iso_dt(ts):
    if not ts or not isinstance(ts, str):
        return None
    try:
        cleaned = ts.strip()
        if cleaned.endswith('Z'):
            cleaned = cleaned[:-1] + '+00:00'
        return datetime.fromisoformat(cleaned)
    except Exception:
        return None


def get_notes_file_last_commit(file_path, repos):
    abs_fp = os.path.abspath(file_path)
    for r in repos:
        abs_rp = os.path.abspath(r['path'])
        rel = os.path.relpath(abs_fp, abs_rp)
        if not rel.startswith('..') and os.path.exists(os.path.join(abs_rp, rel)):
            res = subprocess.run(
                ['git', '-C', r['path'], 'log', '-1', '--format=%H%n%cI', 'HEAD', '--', rel],
                capture_output=True, text=True
            )
            if res.returncode == 0:
                out_lines = [l.strip() for l in res.stdout.splitlines() if l.strip()]
                if len(out_lines) >= 2:
                    return out_lines[0].lower(), parse_iso_dt(out_lines[1])
    return None, None


def main():
    parser = argparse.ArgumentParser(description='Check commit SHAs and CI run IDs in notes files.')
    parser.add_argument('--repo', action='append', required=True,
                        help='Path to a git repository (optionally PATH=OWNER/NAME) to verify commits against')
    parser.add_argument('--api-base', default='https://api.github.com',
                        help='Base URL for GitHub API (default: https://api.github.com)')
    parser.add_argument('files', nargs='+', help='Files to check')

    args = parser.parse_args()

    repo_entries = []
    has_any_github_name = False

    for entry in args.repo:
        if '=' in entry:
            path, github_name = entry.split('=', 1)
            has_any_github_name = True
        else:
            path, github_name = entry, None
        if not is_git_repo(path):
            print(f"Error: '{path}' is not a valid git repository.", file=sys.stderr)
            sys.exit(1)
        repo_entries.append({'path': path, 'github_name': github_name})

    if args.api_base != 'https://api.github.com':
        has_any_github_name = True

    hex_pattern = re.compile(r'(?<![0-9a-zA-Z])([0-9a-fA-F]+)(?![0-9a-zA-Z])')
    claim_pattern = re.compile(r'(?<![0-9a-fA-F])([0-9a-fA-F]{40}) run ([0-9]+)(?![0-9])')
    red_attempt_claim_pattern = re.compile(r'(?<![0-9a-fA-F])([0-9a-fA-F]{40}) red run ([0-9]+) attempt ([0-9]+)(?![0-9])')
    red_claim_pattern = re.compile(r'(?<![0-9a-fA-F])([0-9a-fA-F]{40}) red run ([0-9]+)(?![0-9])(?!\s+attempt\b)')
    cancelled_claim_pattern = re.compile(r'(?<![0-9a-fA-F])([0-9a-fA-F]{40}) cancelled run ([0-9]+)(?![0-9])')

    mention_pattern = re.compile(r'(?i)(?<![a-zA-Z])runs?[^a-zA-Z0-9\n]{1,3}([0-9]{6,})(?![0-9])')
    sha_mention_pattern = re.compile(r'(?i)(?<![0-9a-fA-F])([0-9a-fA-F]{40})[^a-zA-Z0-9\n]+runs?[^a-zA-Z0-9\n]{1,3}([0-9]+)(?![0-9])')

    problems = []
    total_shas_checked = 0
    total_runs_checked = 0
    total_red_runs_checked = 0
    total_ranges_checked = 0
    total_files_checked = len(args.files)
    total_fix_checklists_checked = 0
    total_fix_ids_checked = 0

    verified_commits = {}
    failed_commits = set()
    run_cache = {}
    run_jobs_cache = {}
    run_attempt_cache = {}
    job_logs_cache = {}
    repo_runs_cache = {}
    workflow_scope_cache = {}

    headers = {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'check_notes_shas',
    }
    github_token = os.environ.get('GITHUB_TOKEN')
    if github_token:
        headers['Authorization'] = f'Bearer {github_token}'

    no_retry_wait = os.environ.get('CHECK_NOTES_NO_RETRY_WAIT') == '1'
    try:
        http_timeout = float(os.environ.get('CHECK_NOTES_TIMEOUT_SECONDS', DEFAULT_HTTP_TIMEOUT_SECONDS))
    except ValueError:
        http_timeout = DEFAULT_HTTP_TIMEOUT_SECONDS

    def api_get(url, parse_json=True):
        url_path = urllib.parse.urlparse(url).path
        for attempt_idx in range(RETRY_MAX_RETRIES + 1):
            req = urllib.request.Request(url, headers=headers)
            try:
                with urllib.request.urlopen(req, timeout=http_timeout) as resp:
                    status_code = resp.getcode()
                    raw = resp.read()
                    if parse_json:
                        return status_code, json.loads(raw.decode('utf-8')), url_path
                    return status_code, raw.decode('utf-8', errors='replace'), url_path
            except urllib.error.HTTPError as e:
                status_code = e.code
                if 500 <= status_code <= 599 and attempt_idx < RETRY_MAX_RETRIES:
                    print(f"Retry {attempt_idx + 1}/{RETRY_MAX_RETRIES} for {url_path} (HTTP {status_code})", file=sys.stderr)
                    if not no_retry_wait:
                        time.sleep(RETRY_DELAYS_SECONDS[attempt_idx])
                    continue
                if parse_json:
                    try:
                        body = e.read().decode('utf-8')
                        data_or_err = json.loads(body)
                    except Exception:
                        data_or_err = None
                    return status_code, data_or_err, url_path
                return status_code, '', url_path
            except (TimeoutError, socket.timeout, ConnectionResetError, urllib.error.URLError, http.client.HTTPException) as e:
                if attempt_idx < RETRY_MAX_RETRIES:
                    print(f"Retry {attempt_idx + 1}/{RETRY_MAX_RETRIES} for {url_path} ({e})", file=sys.stderr)
                    if not no_retry_wait:
                        time.sleep(RETRY_DELAYS_SECONDS[attempt_idx])
                    continue
                return 0, str(e), url_path
            except Exception as e:
                return 0, str(e), url_path

    def commit_has_scope_job(repo_path, sha):
        cache_key = (repo_path, sha)
        if cache_key in workflow_scope_cache:
            return workflow_scope_cache[cache_key]
        res = subprocess.run(
            ['git', '-C', repo_path, 'show', f'{sha}:.github/workflows/release.yml'],
            capture_output=True, text=True,
        )
        if res.returncode == 0:
            val = (True, 'Decide CI scope' in res.stdout)
            workflow_scope_cache[cache_key] = val
            return val
        err = res.stderr.strip()
        if ('does not exist in' in err or 'exists on disk, but not in' in err):
            t_res = subprocess.run(
                ['git', '-C', repo_path, 'cat-file', '-e', f'{sha}^{{tree}}'],
                capture_output=True, text=True,
            )
            if t_res.returncode == 0:
                val = (True, False)
                workflow_scope_cache[cache_key] = val
                return val
            err = t_res.stderr.strip() or f'missing tree for {sha}'
        val = (False, err or f'git show exit {res.returncode}')
        workflow_scope_cache[cache_key] = val
        return val

    def fetch_run(owner_repo, run_id):
        cache_key = (owner_repo, str(run_id))
        if cache_key in run_cache:
            return run_cache[cache_key]
        url = f"{args.api_base.rstrip('/')}/repos/{owner_repo}/actions/runs/{run_id}"
        status_code, data_or_err, url_path = api_get(url, parse_json=True)
        run_cache[cache_key] = (status_code, data_or_err, url_path)
        return status_code, data_or_err, url_path

    def fetch_run_attempt(owner_repo, run_id, attempt_num):
        cache_key = (owner_repo, str(run_id), int(attempt_num))
        if cache_key in run_attempt_cache:
            return run_attempt_cache[cache_key]
        url = f"{args.api_base.rstrip('/')}/repos/{owner_repo}/actions/runs/{run_id}/attempts/{attempt_num}"
        status_code, data_or_err, url_path = api_get(url, parse_json=True)
        run_attempt_cache[cache_key] = (status_code, data_or_err, url_path)
        return status_code, data_or_err, url_path

    def fetch_run_jobs(owner_repo, run_id):
        cache_key = (owner_repo, str(run_id))
        if cache_key in run_jobs_cache:
            return run_jobs_cache[cache_key]
        url = f"{args.api_base.rstrip('/')}/repos/{owner_repo}/actions/runs/{run_id}/jobs?per_page=50"
        status_code, data_or_err, url_path = api_get(url, parse_json=True)
        run_jobs_cache[cache_key] = (status_code, data_or_err, url_path)
        return status_code, data_or_err, url_path

    def fetch_job_logs(owner_repo, job_id):
        cache_key = (owner_repo, str(job_id))
        if cache_key in job_logs_cache:
            return job_logs_cache[cache_key]
        url = f"{args.api_base.rstrip('/')}/repos/{owner_repo}/actions/jobs/{job_id}/logs"
        status_code, body, url_path = api_get(url, parse_json=False)
        job_logs_cache[cache_key] = (status_code, body, url_path)
        return status_code, body, url_path

    def fetch_repo_runs(owner_repo, oldest_commit_date=None):
        if owner_repo in repo_runs_cache:
            return repo_runs_cache[owner_repo]

        all_runs = []
        page = 1
        while True:
            url = f"{args.api_base.rstrip('/')}/repos/{owner_repo}/actions/runs?branch=main&per_page=100&page={page}"
            status_code, data, _ = api_get(url, parse_json=True)
            if status_code != 200 or not isinstance(data, (dict, list)):
                if page > 1 and status_code == 404:
                    break
                repo_runs_cache[owner_repo] = (status_code, None)
                return status_code, None
            w_runs = data.get('workflow_runs', []) if isinstance(data, dict) else data
            all_runs.extend(w_runs)
            for r in w_runs:
                r_id = str(r.get('id', ''))
                if r_id:
                    run_cache[(owner_repo, r_id)] = (200, r, f"/repos/{owner_repo}/actions/runs/{r_id}")

            if len(w_runs) < 100:
                break

            if oldest_commit_date:
                all_older = True
                for r in w_runs:
                    c_at = r.get('created_at')
                    if c_at:
                        try:
                            r_date = datetime.fromisoformat(c_at.replace('Z', '+00:00'))
                            if r_date >= oldest_commit_date:
                                all_older = False
                                break
                        except Exception:
                            all_older = False
                            break
                    else:
                        all_older = False
                        break
                if all_older:
                    break

            page += 1

        repo_runs_cache[owner_repo] = (200, all_runs)
        return 200, all_runs

    def find_repo_for_sha(sha):
        sha_lower = sha.lower()
        if sha_lower in verified_commits:
            return verified_commits[sha_lower]
        for r in repo_entries:
            if is_commit_in_repo(r['path'], sha_lower):
                verified_commits[sha_lower] = r
                return r
        return None

    # First pass: check file existence and collect oldest start commit across all notes files
    oldest_start_date = None
    files_data = {}

    for file_path in args.files:
        if not os.path.isfile(file_path):
            problems.append(f"{file_path}:1: File does not exist")
            continue

        with open(file_path, 'r', encoding='utf-8', errors='replace') as f:
            lines = f.readlines()
        files_data[file_path] = lines

        for line in lines:
            if line.startswith('Start heads:'):
                shas = hex_pattern.findall(line)
                for s in shas:
                    if len(s) == 40:
                        for r in repo_entries:
                            if is_commit_in_repo(r['path'], s):
                                d = get_commit_date(r['path'], s)
                                if d:
                                    if oldest_start_date is None or d < oldest_start_date:
                                        oldest_start_date = d

    # Pre-fetch runs for repos with github_name if run verification active and any file has slice metadata
    any_has_slice_metadata = any(
        ('Status:' in ''.join(lines) or 'Start heads:' in ''.join(lines))
        for lines in files_data.values()
    )
    if has_any_github_name and any_has_slice_metadata:
        for r in repo_entries:
            if r['github_name']:
                st, _ = fetch_repo_runs(r['github_name'], oldest_start_date)
                if st != 200:
                    err_msg = f"HTTP {st}" if st else "network error"
                    problems.append(f"could not verify run list for {r['github_name']} ({err_msg})")

    for file_path, lines in files_data.items():
        base_name = os.path.basename(file_path)
        in_red_runs_section = False
        in_deviations_section = False
        red_run_claims_in_file = {}
        red_attempt_claims_in_file = {}
        cancelled_run_claims_in_file = {}
        file_content = ''.join(lines)
        has_slice_metadata = ('Status:' in file_content or 'Start heads:' in file_content)

        for line_idx, line in enumerate(lines, 1):
            stripped = line.strip()

            if stripped.startswith('## '):
                in_red_runs_section = (stripped == '## Red runs on main')
                in_deviations_section = (stripped == '## Open issues and deviations')

            # 1. SHA verification
            for match in hex_pattern.finditer(line):
                hex_str = match.group(1)
                length = len(hex_str)

                if length < 40:
                    continue

                total_shas_checked += 1

                if length > 40:
                    problems.append(f"{file_path}:{line_idx}: {hex_str} is longer than 40 characters")
                    continue

                sha = hex_str.lower()
                if sha in verified_commits:
                    continue
                if sha in failed_commits:
                    problems.append(f"{file_path}:{line_idx}: {hex_str} is not a commit in any given repo")
                    continue

                repo = find_repo_for_sha(sha)
                if not repo:
                    failed_commits.add(sha)
                    problems.append(f"{file_path}:{line_idx}: {hex_str} is not a commit in any given repo")

            # 2. Run id mentions and claims
            if has_any_github_name:
                valid_claim_spans = set()
                for m in claim_pattern.finditer(line):
                    valid_claim_spans.add(m.span())
                if in_red_runs_section:
                    for m in red_attempt_claim_pattern.finditer(line):
                        valid_claim_spans.add(m.span())
                    for m in red_claim_pattern.finditer(line):
                        valid_claim_spans.add(m.span())
                    for m in cancelled_claim_pattern.finditer(line):
                        valid_claim_spans.add(m.span())
                if in_deviations_section:
                    for m in re.finditer(r'(?i)\bruns?\s+[0-9]+(?:\s+attempt\s+[0-9]+)?\s+cause(\s+correction)?:', line):
                        valid_claim_spans.add(m.span())

                mentions_in_line = []
                for m in mention_pattern.finditer(line):
                    mentions_in_line.append((m.start(), m.end(), m.group(1), m.group(0)))
                for m in sha_mention_pattern.finditer(line):
                    mentions_in_line.append((m.start(), m.end(), m.group(2), m.group(0)))

                seen_mention_spans = set()
                for start, end, run_id, full_match in mentions_in_line:
                    span_key = (start, end)
                    if span_key in seen_mention_spans:
                        continue
                    seen_mention_spans.add(span_key)

                    is_valid = any(c_start <= start and end <= c_end for c_start, c_end in valid_claim_spans)
                    if not is_valid:
                        if re.fullmatch(r'(?i)run\s+[0-9]{6,}', full_match.strip()):
                            has_sha_prefix = False
                            if start >= 41:
                                preceding = line[start - 41:start]
                                if preceding.endswith(' ') and re.fullmatch(r'[0-9a-fA-F]{40}', preceding[:40]):
                                    has_sha_prefix = True
                            if not has_sha_prefix:
                                problems.append(f"{file_path}:{line_idx}: run id without its head SHA")
                            else:
                                problems.append(f"{file_path}:{line_idx}: run {run_id}: run id not in \"<sha> run <id>\" form")
                        else:
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: run id not in \"<sha> run <id>\" form")

            # 3. Standard run claims
            for match in claim_pattern.finditer(line):
                sha = match.group(1).lower()
                run_id = match.group(2)
                total_runs_checked += 1

                repo = find_repo_for_sha(sha)
                if not repo:
                    continue

                if not repo['github_name']:
                    problems.append(f"{file_path}:{line_idx}: no GitHub name for repo {repo['path']}")
                    continue

                owner_repo = repo['github_name']
                status_code, data_or_err, url_path = fetch_run(owner_repo, run_id)

                if status_code == 404:
                    problems.append(f"{file_path}:{line_idx}: run {run_id}: not found")
                elif status_code == 200 and isinstance(data_or_err, dict):
                    head_sha = str(data_or_err.get('head_sha', '')).lower()
                    conclusion = data_or_err.get('conclusion')
                    if head_sha != sha:
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: head_sha is {head_sha}")
                    elif conclusion != 'success':
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: conclusion is {conclusion}")
                    else:
                        wf_ok, has_scope_job = commit_has_scope_job(repo['path'], sha)
                        if not wf_ok:
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: could not read workflow at {sha}: {has_scope_job}")
                        elif has_scope_job:
                            j_st, j_data, j_url_path = fetch_run_jobs(owner_repo, run_id)
                            if j_st == 200 and isinstance(j_data, dict):
                                jobs = j_data.get('jobs', [])
                                scope_job = next((j for j in jobs if 'Decide CI scope' in str(j.get('name', ''))), None)
                                is_notes_only = scope_job is not None and any(
                                    'Notes text checks' in str(j.get('name', '')) and j.get('conclusion') == 'success'
                                    for j in jobs
                                )
                                if is_notes_only:
                                    l_st, l_text, l_url_path = fetch_job_logs(owner_repo, scope_job.get('id'))
                                    if l_st != 200:
                                        problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify notes-only scope log (HTTP {l_st} at {l_url_path})")
                                    else:
                                        sm = re.search(r'scope=notes-only\s+parent=([0-9a-fA-F]{40})\s+parent_run=([0-9]+)', l_text)
                                        if not sm:
                                            problems.append(f"{file_path}:{line_idx}: run {run_id}: notes-only run has no valid scope line")
                                        else:
                                            p_sha = sm.group(1).lower()
                                            p_run_id = sm.group(2)
                                            p_st, p_data, p_url_path = fetch_run(owner_repo, p_run_id)
                                            if p_st == 404:
                                                problems.append(f"{file_path}:{line_idx}: run {run_id}: parent run {p_run_id} not found")
                                            elif p_st == 200 and isinstance(p_data, dict):
                                                p_head = str(p_data.get('head_sha', '')).lower()
                                                p_conc = p_data.get('conclusion')
                                                if p_head != p_sha:
                                                    problems.append(f"{file_path}:{line_idx}: run {run_id}: parent run {p_run_id} head_sha is {p_head} (expected {p_sha})")
                                                elif p_conc != 'success':
                                                    problems.append(f"{file_path}:{line_idx}: run {run_id}: parent run {p_run_id} conclusion is {p_conc}")
                                            else:
                                                p_err = f"HTTP {p_st}" if p_st else str(p_data)
                                                problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify parent run {p_run_id} ({p_err} at {p_url_path})")
                            elif j_st != 200:
                                j_err = f"HTTP {j_st}" if j_st else str(j_data)
                                problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify run jobs ({j_err} at {j_url_path})")
                else:
                    err_msg = f"HTTP {status_code}" if status_code else str(data_or_err)
                    problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify run {run_id} ({err_msg} at {url_path})")

            # 4. Red and cancelled run claims in ## Red runs on main
            if in_red_runs_section:
                for match in red_attempt_claim_pattern.finditer(line):
                    sha = match.group(1).lower()
                    run_id = match.group(2)
                    attempt_num = int(match.group(3))
                    red_attempt_claims_in_file[(str(run_id), attempt_num)] = (sha, line_idx)
                    total_red_runs_checked += 1

                    repo = find_repo_for_sha(sha)
                    if not repo:
                        continue

                    if not repo['github_name']:
                        problems.append(f"{file_path}:{line_idx}: no GitHub name for repo {repo['path']}")
                        continue

                    owner_repo = repo['github_name']
                    status_code, data_or_err, url_path = fetch_run_attempt(owner_repo, run_id, attempt_num)

                    if status_code == 404:
                        problems.append(f"{file_path}:{line_idx}: run {run_id} attempt {attempt_num}: not found")
                    elif status_code == 200 and isinstance(data_or_err, dict):
                        head_sha = str(data_or_err.get('head_sha', '')).lower()
                        conclusion = data_or_err.get('conclusion')
                        if head_sha != sha:
                            problems.append(f"{file_path}:{line_idx}: run {run_id} attempt {attempt_num}: head_sha is {head_sha}")
                        elif conclusion == 'success' or not conclusion:
                            problems.append(f"{file_path}:{line_idx}: run {run_id} attempt {attempt_num}: is not red (conclusion {conclusion})")
                    else:
                        err_msg = f"HTTP {status_code}" if status_code else str(data_or_err)
                        problems.append(f"{file_path}:{line_idx}: run {run_id} attempt {attempt_num}: could not verify ({err_msg} at {url_path})")

                for match in red_claim_pattern.finditer(line):
                    sha = match.group(1).lower()
                    run_id = match.group(2)
                    red_run_claims_in_file[str(run_id)] = (sha, line_idx)
                    total_red_runs_checked += 1

                    repo = find_repo_for_sha(sha)
                    if not repo:
                        continue

                    if not repo['github_name']:
                        problems.append(f"{file_path}:{line_idx}: no GitHub name for repo {repo['path']}")
                        continue

                    owner_repo = repo['github_name']
                    status_code, data_or_err, url_path = fetch_run(owner_repo, run_id)

                    if status_code == 404:
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: not found")
                    elif status_code == 200 and isinstance(data_or_err, dict):
                        head_sha = str(data_or_err.get('head_sha', '')).lower()
                        conclusion = data_or_err.get('conclusion')
                        if head_sha != sha:
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: head_sha is {head_sha}")
                        elif conclusion not in RED_CONCLUSIONS:
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: is not red (conclusion {conclusion})")
                    else:
                        err_msg = f"HTTP {status_code}" if status_code else str(data_or_err)
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify run {run_id} ({err_msg} at {url_path})")

                for match in cancelled_claim_pattern.finditer(line):
                    sha = match.group(1).lower()
                    run_id = match.group(2)
                    cancelled_run_claims_in_file[str(run_id)] = (sha, line_idx)
                    total_red_runs_checked += 1

                    repo = find_repo_for_sha(sha)
                    if not repo:
                        continue

                    if not repo['github_name']:
                        problems.append(f"{file_path}:{line_idx}: no GitHub name for repo {repo['path']}")
                        continue

                    owner_repo = repo['github_name']
                    status_code, data_or_err, url_path = fetch_run(owner_repo, run_id)

                    if status_code == 404:
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: not found")
                    elif status_code == 200 and isinstance(data_or_err, dict):
                        head_sha = str(data_or_err.get('head_sha', '')).lower()
                        conclusion = data_or_err.get('conclusion')
                        if head_sha != sha:
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: head_sha is {head_sha}")
                        elif conclusion != 'cancelled':
                            problems.append(f"{file_path}:{line_idx}: run {run_id}: is not cancelled (conclusion {conclusion})")
                    else:
                        err_msg = f"HTTP {status_code}" if status_code else str(data_or_err)
                        problems.append(f"{file_path}:{line_idx}: run {run_id}: could not verify run {run_id} ({err_msg} at {url_path})")

        # 5. Slice range & undisclosed red runs check
        if has_slice_metadata and has_any_github_name:
            start_heads_line = None
            last_heads_line = None
            status_val = None

            for line in lines:
                if line.startswith('Status:'):
                    if 'IN PROGRESS' in line:
                        status_val = 'IN PROGRESS'
                    elif 'COMPLETE' in line:
                        status_val = 'COMPLETE'
                elif line.startswith('Start heads:'):
                    start_heads_line = line
                elif line.startswith('Last pushed heads'):
                    last_heads_line = line

            if not start_heads_line or not status_val:
                problems.append(f"{file_path}: cannot work out slice range")
            else:
                start_shas = [s.lower() for s in hex_pattern.findall(start_heads_line) if len(s) == 40]
                last_shas = [s.lower() for s in hex_pattern.findall(last_heads_line) if len(s) == 40] if last_heads_line else []

                # Verify Last pushed heads really were green
                if last_heads_line:
                    for l_idx, line in enumerate(lines, 1):
                        if line.startswith('Last pushed heads'):
                            for l_sha in last_shas:
                                l_repo = find_repo_for_sha(l_sha)
                                if not l_repo or not l_repo['github_name']:
                                    problems.append(f"{file_path}:{l_idx}: cannot work out slice range")
                                    continue
                                owner_repo = l_repo['github_name']
                                st, runs = fetch_repo_runs(owner_repo, oldest_start_date)
                                if st != 200 or runs is None:
                                    err_msg = f"HTTP {st}" if st else "network error"
                                    problems.append(f"{file_path}:{l_idx}: could not verify ({err_msg})")
                                else:
                                    has_green = any(
                                        str(r.get('head_sha', '')).lower() == l_sha and
                                        r.get('status') == 'completed' and
                                        r.get('conclusion') == 'success'
                                        for r in runs
                                    )
                                    if not has_green:
                                        problems.append(f"{file_path}:{l_idx}: last pushed head {l_sha} has no green run")

                # Match each start SHA to its repo
                repo_ranges = []
                for s_sha in start_shas:
                    r = find_repo_for_sha(s_sha)
                    if not r:
                        problems.append(f"{file_path}: cannot work out slice range")
                        continue

                    e_sha = None
                    if status_val == 'IN PROGRESS':
                        res = subprocess.run(['git', '-C', r['path'], 'rev-parse', 'HEAD'],
                                             capture_output=True, text=True)
                        if res.returncode == 0 and res.stdout.strip():
                            e_sha = res.stdout.strip().lower()
                    else: # COMPLETE
                        # If this repo is the one containing file_path
                        # Check git log -S'Status: COMPLETE' on file_path inside r['path']
                        rel_file = os.path.relpath(file_path, r['path'])
                        if not rel_file.startswith('..') and os.path.exists(os.path.join(r['path'], rel_file)):
                            res = subprocess.run(
                                ['git', '-C', r['path'], 'log', '--reverse', "-SStatus: COMPLETE", '--format=%H', '--', rel_file],
                                capture_output=True, text=True
                            )
                            c_lines = [cl.strip().lower() for cl in res.stdout.splitlines() if cl.strip()]
                            if c_lines:
                                e_sha = c_lines[0]

                        if not e_sha:
                            # Match from Last pushed heads in r
                            for cand in last_shas:
                                if is_commit_in_repo(r['path'], cand):
                                    e_sha = cand
                                    break

                    if not e_sha or not is_commit_in_repo(r['path'], e_sha):
                        problems.append(f"{file_path}: cannot work out slice range")
                        continue

                    repo_ranges.append((r, s_sha, e_sha))

                # Precompute file metadata (Status, Last pushed heads, last commit sha/time) for Fix 1.6 Rules A & B
                file_closing_sha, file_closing_dt = get_notes_file_last_commit(file_path, repo_entries)

                for r, s_sha, e_sha in repo_ranges:
                    total_ranges_checked += 1
                    rev_res = subprocess.run(
                        ['git', '-C', r['path'], 'rev-list', f'{s_sha}..{e_sha}'],
                        capture_output=True, text=True
                    )
                    if rev_res.returncode != 0:
                        problems.append(f"{file_path}: cannot work out slice range")
                        continue

                    slice_commits = set(c.strip().lower() for c in rev_res.stdout.splitlines() if c.strip())

                    if r['github_name']:
                        owner_repo = r['github_name']
                        st, runs = fetch_repo_runs(owner_repo, oldest_start_date)
                        if st != 200 or runs is None:
                            err_msg = f"HTTP {st}" if st else "network error"
                            problems.append(f"{file_path}: could not verify ({err_msg})")
                        else:
                            for run in runs:
                                h_sha = str(run.get('head_sha', '')).lower()
                                if h_sha in slice_commits:
                                    # Fix 1.6 Rule A: a closed slice stops collecting runs after its closing commit
                                    if status_val == 'COMPLETE' and file_closing_dt is not None:
                                        run_created_at = parse_iso_dt(run.get('created_at'))
                                        if run_created_at is not None and run_created_at > file_closing_dt:
                                            continue
                                    status = run.get('status')
                                    conc = run.get('conclusion')
                                    r_id = str(run.get('id', ''))
                                    r_num = run.get('run_number', '?')
                                    if status == 'completed':
                                        if conc in RED_CONCLUSIONS:
                                            if r_id not in red_run_claims_in_file:
                                                problems.append(
                                                    f"{file_path}: undisclosed red run {r_id} (run number {r_num}) on {h_sha} in {owner_repo}"
                                                )
                                        elif conc == 'cancelled' and base_name not in FROZEN_RED_RUNS_NOTES:
                                            if r_id not in cancelled_run_claims_in_file:
                                                problems.append(
                                                    f"{file_path}: undisclosed cancelled run {r_id} (run number {r_num}) on {h_sha} in {owner_repo}"
                                                )
                                        run_attempt = int(run.get('run_attempt') or 1)
                                        if run_attempt > 1 and not is_frozen_for_failed_attempts(base_name):
                                            for att in range(1, run_attempt):
                                                att_st, att_data, att_url = fetch_run_attempt(owner_repo, r_id, att)
                                                if att_st != 200 or not isinstance(att_data, dict):
                                                    att_err = f"HTTP {att_st}" if att_st else str(att_data)
                                                    problems.append(f"{file_path}: could not verify attempt {att} of run {r_id} ({att_err} at {att_url})")
                                                elif att_data.get('conclusion') != 'success':
                                                    if (r_id, att) not in red_attempt_claims_in_file:
                                                        problems.append(
                                                            f"{file_path}: undisclosed failed attempt {att} of run {r_id} on {h_sha} in {owner_repo}"
                                                        )

                # Fix 1.6 Rule B: next slice picks up post-close red/cancelled/failed-attempt runs on its start heads
                if base_name not in FROZEN_PREDECESSOR_RED_RUNS_NOTES and (
                    len(args.files) > 1 or os.path.basename(os.path.dirname(os.path.abspath(file_path))) == 'notes'
                ):
                    for r, s_sha, _e_sha in repo_ranges:
                        preds = []
                        for cand_fp in args.files:
                            if os.path.abspath(cand_fp) == os.path.abspath(file_path):
                                continue
                            if not os.path.isfile(cand_fp):
                                continue
                            with open(cand_fp, 'r', encoding='utf-8', errors='replace') as cf:
                                c_lines = cf.readlines()
                            c_status = None
                            c_last_shas = []
                            for cl in c_lines:
                                if cl.startswith('Status:'):
                                    if 'COMPLETE' in cl:
                                        c_status = 'COMPLETE'
                                    elif 'IN PROGRESS' in cl:
                                        c_status = 'IN PROGRESS'
                                elif cl.startswith('Last pushed heads'):
                                    c_last_shas = [s.lower() for s in hex_pattern.findall(cl) if len(s) == 40]
                            if c_status != 'COMPLETE':
                                continue
                            c_close_sha, c_close_dt = get_notes_file_last_commit(cand_fp, repo_entries)
                            if s_sha in c_last_shas or (c_close_sha is not None and s_sha == c_close_sha):
                                preds.append((cand_fp, c_close_dt))

                        if len(preds) == 0:
                            problems.append(f"{file_path}: no predecessor notes file found for start head {s_sha}")
                        elif len(preds) > 1:
                            pred_names = ', '.join(p[0] for p in preds)
                            problems.append(f"{file_path}: multiple predecessor notes files found for start head {s_sha}: {pred_names}")
                        else:
                            pred_fp, pred_closing_dt = preds[0]
                            if pred_closing_dt is None:
                                problems.append(f"{file_path}: cannot determine closing commit time of predecessor {pred_fp} for start head {s_sha}")
                            elif r['github_name']:
                                owner_repo = r['github_name']
                                st, runs = fetch_repo_runs(owner_repo, oldest_start_date)
                                if st != 200 or runs is None:
                                    err_msg = f"HTTP {st}" if st else "network error"
                                    problems.append(f"{file_path}: could not verify ({err_msg})")
                                else:
                                    for run in runs:
                                        h_sha = str(run.get('head_sha', '')).lower()
                                        if h_sha != s_sha:
                                            continue
                                        run_created_at = parse_iso_dt(run.get('created_at'))
                                        if run_created_at is None or run_created_at <= pred_closing_dt:
                                            continue
                                        status = run.get('status')
                                        conc = run.get('conclusion')
                                        r_id = str(run.get('id', ''))
                                        r_num = run.get('run_number', '?')
                                        if status == 'completed':
                                            if conc in RED_CONCLUSIONS:
                                                if r_id not in red_run_claims_in_file:
                                                    problems.append(
                                                        f"{file_path}: undisclosed red run {r_id} (run number {r_num}) on {h_sha} in {owner_repo}"
                                                    )
                                            elif conc == 'cancelled':
                                                if r_id not in cancelled_run_claims_in_file:
                                                    problems.append(
                                                        f"{file_path}: undisclosed cancelled run {r_id} (run number {r_num}) on {h_sha} in {owner_repo}"
                                                    )
                                            run_attempt = int(run.get('run_attempt') or 1)
                                            if run_attempt > 1:
                                                for att in range(1, run_attempt):
                                                    att_st, att_data, att_url = fetch_run_attempt(owner_repo, r_id, att)
                                                    if att_st != 200 or not isinstance(att_data, dict):
                                                        att_err = f"HTTP {att_st}" if att_st else str(att_data)
                                                        problems.append(f"{file_path}: could not verify attempt {att} of run {r_id} ({att_err} at {att_url})")
                                                    elif att_data.get('conclusion') != 'success':
                                                        if (r_id, att) not in red_attempt_claims_in_file:
                                                            problems.append(
                                                                f"{file_path}: undisclosed failed attempt {att} of run {r_id} on {h_sha} in {owner_repo}"
                                                            )

        # 6. Fix checklist & Fix titles verification (Fix 1.2)
        base_name = os.path.basename(file_path)
        fix_ids_line = None
        mutation_ids_line = None
        has_fix_checklist_section = False
        checklist_lines = []
        in_fix_checklist_section = False

        has_fix_titles_section = False
        titles_lines = []
        in_fix_titles_section = False

        has_deviations_section = False
        in_deviations_section = False
        deviation_lines = []

        for line_idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if line.startswith('Fix ids:'):
                fix_ids_line = (line_idx, line)
            elif line.startswith('Mutation ids:'):
                mutation_ids_line = (line_idx, line)
            if stripped.startswith('## '):
                in_fix_checklist_section = (stripped == '## Fix checklist')
                in_fix_titles_section = (stripped == '## Fix titles')
                in_deviations_section = (stripped == '## Open issues and deviations')
                if in_fix_checklist_section:
                    has_fix_checklist_section = True
                if in_fix_titles_section:
                    has_fix_titles_section = True
                if in_deviations_section:
                    has_deviations_section = True
            elif in_fix_checklist_section:
                checklist_lines.append((line_idx, line))
            elif in_fix_titles_section:
                titles_lines.append((line_idx, line))
            elif in_deviations_section:
                deviation_lines.append((line_idx, line))

        is_frozen_fix_titles = base_name in FROZEN_FIX_TITLES_NOTES
        is_frozen = base_name in {'cleanup_slice_10_progress.md'}

        if has_fix_checklist_section and not fix_ids_line and not is_frozen:
            problems.append(f"{file_path}: '## Fix checklist' section present but no 'Fix ids:' line")
        elif fix_ids_line:
            total_fix_checklists_checked += 1
            raw_ids = fix_ids_line[1][len('Fix ids:'):].strip().split()
            expected_ids = raw_ids
            total_fix_ids_checked += len(expected_ids)

            if len(expected_ids) != len(set(expected_ids)):
                for eid in expected_ids:
                    if expected_ids.count(eid) > 1:
                        problems.append(f"{file_path}:{fix_ids_line[0]}: duplicate Fix id '{eid}' in 'Fix ids:' line")
                        break

            if not has_fix_checklist_section:
                problems.append(f"{file_path}: 'Fix ids:' line present but no '## Fix checklist' section")

            fix_title_map = {}
            if not is_frozen_fix_titles:
                if not has_fix_titles_section:
                    problems.append(f"{file_path}: 'Fix ids:' line present but no '## Fix titles' section")
                else:
                    parsed_titles = []
                    for l_idx, raw_line in titles_lines:
                        s = raw_line.strip()
                        if not s:
                            continue
                        m = re.match(r'^Fix\s+(\S+):\s*(.*)$', s)
                        if not m or not m.group(2).strip():
                            problems.append(f"{file_path}:{l_idx}: malformed Fix title line '{s}'")
                        else:
                            parsed_titles.append((l_idx, m.group(1), m.group(2).strip()))

                    if len(parsed_titles) != len(expected_ids):
                        problems.append(f"{file_path}: '## Fix titles' has {len(parsed_titles)} title(s), expected {len(expected_ids)}")
                    else:
                        for (l_idx, tid, title), exp_id in zip(parsed_titles, expected_ids):
                            if tid != exp_id:
                                problems.append(f"{file_path}:{l_idx}: Fix title id '{tid}' is out of order or does not match expected id '{exp_id}'")
                            else:
                                fix_title_map[tid] = title

                # Byte-identity check against commit that first added notes file
                file_repo = None
                abs_fp = os.path.abspath(file_path)
                for r in repo_entries:
                    abs_rp = os.path.abspath(r['path'])
                    if abs_fp == abs_rp or abs_fp.startswith(abs_rp + os.sep):
                        file_repo = r
                        break

                if file_repo:
                    sh_res = subprocess.run(['git', '-C', file_repo['path'], 'rev-parse', '--is-shallow-repository'],
                                            capture_output=True, text=True)
                    if sh_res.returncode == 0 and sh_res.stdout.strip() == 'true':
                        problems.append(f"{file_path}: repository '{file_repo['path']}' is a shallow clone; cannot verify commit history")
                    else:
                        rel_path = os.path.relpath(file_path, file_repo['path'])
                        res = subprocess.run(['git', '-C', file_repo['path'], 'log', '--diff-filter=A', '--format=%H', '--', rel_path],
                                             capture_output=True, text=True)
                        commits = [c.strip() for c in res.stdout.splitlines() if c.strip()]
                        if commits:
                            first_sha = commits[-1]
                            show_res = subprocess.run(['git', '-C', file_repo['path'], 'show', f'{first_sha}:{rel_path}'],
                                                      capture_output=True, text=True)
                            if show_res.returncode != 0:
                                problems.append(f"{file_path}: could not read {file_path} from commit {first_sha}")
                            else:
                                orig_lines = show_res.stdout.splitlines(keepends=True)
                                def extract_sections(raw_l):
                                    f_id = None
                                    m_id = None
                                    t_sec = []
                                    in_t = False
                                    for line in raw_l:
                                        if line.startswith('Fix ids:'):
                                            f_id = line
                                        elif line.startswith('Mutation ids:'):
                                            m_id = line
                                        elif line.strip().startswith('## '):
                                            if line.strip() == '## Fix titles':
                                                in_t = True
                                                t_sec.append(line)
                                            else:
                                                in_t = False
                                        elif in_t:
                                            t_sec.append(line)
                                    return f_id, m_id, t_sec

                                cur_id_line, cur_m_id_line, cur_t_sec = extract_sections(lines)
                                orig_id_line, orig_m_id_line, orig_t_sec = extract_sections(orig_lines)
                                if cur_id_line != orig_id_line:
                                    problems.append(f"{file_path}: 'Fix ids:' line differs from the commit that first added this file ({first_sha})")
                                if cur_m_id_line != orig_m_id_line:
                                    problems.append(f"{file_path}: 'Mutation ids:' line differs from the commit that first added this file ({first_sha})")
                                if cur_t_sec != orig_t_sec:
                                    problems.append(f"{file_path}: '## Fix titles' section differs from the commit that first added this file ({first_sha})")

            # Check mutation ids line
            expected_m_ids = []
            if mutation_ids_line:
                raw_m_ids = mutation_ids_line[1][len('Mutation ids:'):].strip().split()
                expected_m_ids = raw_m_ids
                if len(expected_m_ids) != len(set(expected_m_ids)):
                    for mid in expected_m_ids:
                        if expected_m_ids.count(mid) > 1:
                            problems.append(f"{file_path}:{mutation_ids_line[0]}: duplicate Mutation id '{mid}' in 'Mutation ids:' line")
                            break
                for mid in expected_m_ids:
                    if not re.match(r'^[A-Z0-9]+$', mid):
                        problems.append(f"{file_path}:{mutation_ids_line[0]}: invalid Mutation id '{mid}' in 'Mutation ids:' line (must be upper-case letters and digits)")

            # Check checklist lines
            seen_ids = set()
            for l_idx, raw_line in checklist_lines:
                s = raw_line.strip()
                if not s:
                    continue
                if is_frozen_fix_titles:
                    m = re.match(r'^Fix\s+(\S+)\s+(done|not done):\s*(.*)$', s)
                    if not m or not m.group(3).strip():
                        problems.append(f"{file_path}:{l_idx}: malformed Fix checklist line '{s}'")
                        continue
                    fix_id = m.group(1)
                else:
                    m = re.match(r'^Fix\s+(\S+)\s+(done|not done):\s*(\[([^\]]*)\])?\s*(.*)$', s)
                    if not m:
                        problems.append(f"{file_path}:{l_idx}: malformed Fix checklist line '{s}'")
                        continue
                    fix_id = m.group(1)
                    has_bracket = bool(m.group(3))
                    bracket_title = m.group(4) if has_bracket else ''
                    text = m.group(5).strip()
                    if not has_bracket:
                        problems.append(f"{file_path}:{l_idx}: Fix checklist line '{s}' has no bracket '[<title>]'")
                    elif fix_id in fix_title_map and bracket_title != fix_title_map[fix_id]:
                        problems.append(f"{file_path}:{l_idx}: Fix checklist line bracket '[{bracket_title}]' does not match Fix title '[{fix_title_map[fix_id]}]'")
                    if not text:
                        problems.append(f"{file_path}:{l_idx}: Fix checklist line '{s}' has empty text")

                if fix_id not in expected_ids:
                    problems.append(f"{file_path}:{l_idx}: Fix id '{fix_id}' in checklist is not expected")
                elif fix_id in seen_ids:
                    problems.append(f"{file_path}:{l_idx}: duplicate Fix id '{fix_id}' in checklist")
                else:
                    seen_ids.add(fix_id)

            file_status = None
            for line in lines:
                if line.startswith('Status:'):
                    if 'IN PROGRESS' in line:
                        file_status = 'IN PROGRESS'
                    elif 'COMPLETE' in line:
                        file_status = 'COMPLETE'
                    break

            if file_status == 'COMPLETE':
                for exp_id in expected_ids:
                    if exp_id not in seen_ids:
                        problems.append(f"{file_path}: missing Fix id '{exp_id}' in checklist")

        # 6.5. Fix 1.3 cause line verification
        if base_name not in FROZEN_RED_RUNS_NOTES:
            cause_lines = {}
            attempt_cause_lines = {}
            for l_idx, raw_line in deviation_lines:
                s = raw_line.strip()
                m_att = re.match(r'^Run\s+([0-9]+)\s+attempt\s+([0-9]+)\s+cause:\s*(.+?);\s*fixed by\s+([0-9a-fA-F]{40})$', s)
                if m_att:
                    c_run_id = m_att.group(1)
                    c_att = int(m_att.group(2))
                    c_text = m_att.group(3).strip()
                    c_sha = m_att.group(4).lower()
                    attempt_cause_lines[(c_run_id, c_att)] = (l_idx, c_text, c_sha)
                    continue
                m = re.match(r'^Run\s+([0-9]+)\s+cause:\s*(.+?);\s*fixed by\s+([0-9a-fA-F]{40})$', s)
                if m:
                    c_run_id = m.group(1)
                    c_text = m.group(2).strip()
                    c_sha = m.group(3).lower()
                    cause_lines[c_run_id] = (l_idx, c_text, c_sha)

            is_frozen_ancestor = base_name in FROZEN_FIX_COMMIT_ANCESTOR_NOTES

            def verify_cause(r_id, head_sha, l_idx, run_type, att_num=None):
                if att_num is not None:
                    key = (r_id, att_num)
                    if key not in attempt_cause_lines:
                        problems.append(f"{file_path}: run {r_id} attempt {att_num} ({run_type}) has no 'Run {r_id} attempt {att_num} cause: <text>; fixed by <sha>' line under '## Open issues and deviations'")
                        return
                    c_l_idx, c_text, c_sha = attempt_cause_lines[key]
                    label = f"Run {r_id} attempt {att_num}"
                else:
                    if r_id not in cause_lines:
                        problems.append(f"{file_path}: run {r_id} ({run_type}) has no 'Run {r_id} cause: <text>; fixed by <sha>' line under '## Open issues and deviations'")
                        return
                    c_l_idx, c_text, c_sha = cause_lines[r_id]
                    label = f"Run {r_id}"
                if not c_text:
                    problems.append(f"{file_path}:{c_l_idx}: {label} cause has empty text")
                if att_num is None and c_sha == head_sha.lower():
                    problems.append(f"{file_path}:{c_l_idx}: {label} cause fixed by commit {c_sha} cannot be the {run_type} run's own head SHA")
                else:
                    c_repo = find_repo_for_sha(c_sha)
                    if not c_repo:
                        problems.append(f"{file_path}:{c_l_idx}: {label} cause fixed by commit {c_sha} is not in any given repo")
                    elif not is_frozen_ancestor:
                        r_repo = find_repo_for_sha(head_sha)
                        if r_repo and c_repo['path'] != r_repo['path']:
                            problems.append(f"{file_path}:{c_l_idx}: {label} cause fixed by commit {c_sha} in '{c_repo['path']}' is not in the same repo as the {run_type} run's head SHA '{r_repo['path']}'")
                        elif r_repo and c_sha != head_sha.lower():
                            anc_res = subprocess.run(
                                ['git', '-C', r_repo['path'], 'merge-base', '--is-ancestor', head_sha, c_sha],
                                capture_output=True, text=True
                            )
                            if anc_res.returncode != 0:
                                problems.append(f"{file_path}:{c_l_idx}: {label} cause fixed by commit {c_sha} is not a descendant of {run_type} run head {head_sha}")

            for r_id, (head_sha, l_idx) in red_run_claims_in_file.items():
                verify_cause(r_id, head_sha, l_idx, 'red')

            for (r_id, att_num), (head_sha, l_idx) in red_attempt_claims_in_file.items():
                verify_cause(r_id, head_sha, l_idx, 'red', att_num=att_num)

            for r_id, (head_sha, l_idx) in cancelled_run_claims_in_file.items():
                verify_cause(r_id, head_sha, l_idx, 'cancelled')

        file_status = None
        for line in lines:
            if line.startswith('Status:'):
                if 'IN PROGRESS' in line:
                    file_status = 'IN PROGRESS'
                elif 'COMPLETE' in line:
                    file_status = 'COMPLETE'
                break

        # 7. Mutation branches verification (Fix 5.5, Fix 2.3)
        has_mutation_section = False
        in_mutation_section = False
        mutation_lines = []

        for line_idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith('## '):
                if stripped == '## Mutation branches':
                    has_mutation_section = True
                    in_mutation_section = True
                else:
                    in_mutation_section = False
            elif in_mutation_section:
                mutation_lines.append((line_idx, line))

        is_frozen_mutation = os.path.basename(file_path) in {'cleanup_slice_10_progress.md', 'cleanup_slice_10_1_progress.md'}
        if file_status == 'COMPLETE' and fix_ids_line and not is_frozen_mutation and not has_mutation_section:
            problems.append(f"{file_path}: 'Status: COMPLETE' with 'Fix ids:' line requires '## Mutation branches' section")

        if has_mutation_section:
            parsed_branches = []
            prefixes = set()
            for l_idx, raw_line in mutation_lines:
                s = raw_line.strip()
                if not s:
                    continue
                if s == 'None':
                    continue
                m = re.match(r'^(mutation/([a-z0-9]+)-([a-z0-9]+))\s+([0-9a-fA-F]{40})$', s)
                if not m:
                    problems.append(f"{file_path}:{l_idx}: malformed mutation branch line '{s}'")
                    continue
                branch_name = m.group(1)
                prefix = m.group(2)
                branch_id = m.group(3)
                sha = m.group(4).lower()
                parsed_branches.append((l_idx, branch_name, prefix, branch_id, sha))
                prefixes.add(prefix)

                repo = find_repo_for_sha(sha)
                if not repo:
                    problems.append(f"{file_path}:{l_idx}: mutation commit {sha} is not in any given repo")
                else:
                    res = subprocess.run(['git', '-C', repo['path'], 'log', '-1', '--format=%s', sha],
                                         capture_output=True, text=True)
                    if res.returncode != 0 or not res.stdout.strip():
                        problems.append(f"{file_path}:{l_idx}: could not read commit subject for {sha}")
                    else:
                        subject = res.stdout.strip()
                        expected_prefix = f"MUTATION — do not merge: {branch_id}".lower()
                        if not subject.lower().startswith(expected_prefix):
                            problems.append(f"{file_path}:{l_idx}: mutation branch '{branch_name}' commit {sha} subject '{subject}' does not start with 'MUTATION — do not merge: {branch_id.upper()}'")

            if mutation_ids_line:
                if len(prefixes) > 1:
                    problems.append(f"{file_path}: mutation branches have multiple prefixes: {sorted(list(prefixes))}")

                expected_m_ids_lower = [mid.lower() for mid in expected_m_ids]
                seen_branch_ids = [b_id.lower() for (_, _, _, b_id, _) in parsed_branches]
                deviation_m_ids = set()
                for _dl_idx, raw_dl in deviation_lines:
                    m_dev = re.match(r'^\s*(?:-\s*)?Deviation:\s*([A-Za-z0-9_]+)\b', raw_dl)
                    if m_dev:
                        deviation_m_ids.add(m_dev.group(1).lower())

                if file_status == 'COMPLETE':
                    for mid in expected_m_ids:
                        if mid.lower() not in seen_branch_ids and mid.lower() not in deviation_m_ids:
                            problems.append(f"{file_path}: missing mutation branch for id '{mid}'")
                    for l_idx, branch_name, prefix, b_id, sha in parsed_branches:
                        if b_id.lower() not in expected_m_ids_lower:
                            problems.append(f"{file_path}:{l_idx}: unexpected mutation branch '{branch_name}' (id '{b_id.upper()}' not in 'Mutation ids:')")
                    if not parsed_branches and expected_m_ids:
                        problems.append(f"{file_path}: 'Status: COMPLETE' requires mutation branches for all Mutation ids")
                elif file_status == 'IN PROGRESS':
                    for l_idx, branch_name, prefix, b_id, sha in parsed_branches:
                        if b_id.lower() not in expected_m_ids_lower:
                            problems.append(f"{file_path}:{l_idx}: unexpected mutation branch '{branch_name}' (id '{b_id.upper()}' not in 'Mutation ids:')")

        # 8. Step rows verification (Fix 2.2)
        if mutation_ids_line and base_name not in FROZEN_STEP_ROW_ANCESTOR_NOTES:
            start_heads_line = None
            for line in lines:
                if line.startswith('Start heads:'):
                    start_heads_line = line
                    break

            repo_start_shas = {}
            if start_heads_line:
                start_shas = [s.lower() for s in hex_pattern.findall(start_heads_line) if len(s) == 40]
                for s_sha in start_shas:
                    r = find_repo_for_sha(s_sha)
                    if r:
                        repo_start_shas[r['path']] = s_sha

            last_step_sha = {}  # repo_path -> (sha, line_idx)
            in_steps_section = False

            for line_idx, line in enumerate(lines, 1):
                stripped = line.strip()
                if stripped.startswith('## '):
                    in_steps_section = (stripped == '## Steps')
                elif in_steps_section and re.match(r'^-\s*\[x\]\s*Step\b', stripped, re.IGNORECASE):
                    for m in hex_pattern.finditer(line):
                        if len(m.group(1)) != 40:
                            continue
                        sha = m.group(1).lower()
                        if base_name not in FROZEN_TICKED_STEP_RUN_NOTES and not re.match(r'^ run ([0-9]+)(?![0-9])', line[m.end():]):
                            problems.append(
                                f"{file_path}:{line_idx}: ticked step row SHA {sha} has no ' run <id>' after it"
                            )
                        repo = find_repo_for_sha(sha)
                        if not repo:
                            problems.append(f"{file_path}:{line_idx}: step commit {sha} not found in any given repo")
                            continue
                        r_path = repo['path']
                        if r_path not in repo_start_shas:
                            problems.append(f"{file_path}:{line_idx}: no start head found in Start heads: for repo '{r_path}' (commit {sha})")
                            continue
                        start_sha = repo_start_shas[r_path]
                        if sha == start_sha:
                            problems.append(f"{file_path}:{line_idx}: step commit {sha} is equal to start head {start_sha}")
                        else:
                            anc_res = subprocess.run(
                                ['git', '-C', r_path, 'merge-base', '--is-ancestor', start_sha, sha],
                                capture_output=True, text=True
                            )
                            if anc_res.returncode != 0:
                                problems.append(f"{file_path}:{line_idx}: step commit {sha} is not a descendant of start head {start_sha}")

                        if r_path in last_step_sha:
                            prev_sha, prev_line_idx = last_step_sha[r_path]
                            if sha == prev_sha:
                                problems.append(f"{file_path}:{line_idx}: step commit {sha} is equal to earlier step commit {prev_sha} on line {prev_line_idx}")
                            else:
                                anc_prev = subprocess.run(
                                    ['git', '-C', r_path, 'merge-base', '--is-ancestor', prev_sha, sha],
                                    capture_output=True, text=True
                                )
                                if anc_prev.returncode != 0:
                                    problems.append(f"{file_path}:{line_idx}: step commit {sha} is not a descendant of earlier step commit {prev_sha} on line {prev_line_idx}")

                        last_step_sha[r_path] = (sha, line_idx)

    if problems:
        for p in problems:
            print(p, file=sys.stderr)
        print(f"Checked {total_fix_checklists_checked} Fix checklist(s), {total_fix_ids_checked} Fix id(s).", file=sys.stderr)
        print(f"Checked {total_files_checked} file(s), {total_shas_checked} SHA(s), {total_runs_checked} run id(s) checked, {total_red_runs_checked} red run(s) checked, and {total_ranges_checked} slice range(s) checked. Found {len(problems)} problem(s).", file=sys.stderr)
        sys.exit(1)

    print(f"Checked {total_fix_checklists_checked} Fix checklist(s), {total_fix_ids_checked} Fix id(s).")
    print(f"Checked {total_files_checked} file(s), {total_shas_checked} SHA(s), {total_runs_checked} run id(s) checked, {total_red_runs_checked} red run(s) checked, and {total_ranges_checked} slice range(s) checked. All SHAs are valid commits.")
    sys.exit(0)


if __name__ == '__main__':
    main()
