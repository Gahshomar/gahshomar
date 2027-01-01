#!/usr/bin/env python3
"""Stops a release whose app has not passed its own tests on master (rule release-needs-passing-tests).

    release_gate.py TEST_WORKFLOW [--commit SHA]
    (in a workflow: GH_TOKEN, GITHUB_REPOSITORY and GITHUB_SHA are set; the job needs `actions: read`)

TEST_WORKFLOW is the app's own test workflow, ios.yml for example. SHA is the commit that is built and
released; without it, the commit of the run. A release workflow starts for a version file or a tag, and
the tests start only for the app's files, so the two are seldom runs of one commit. This script finds
the tests of the app that is released:

  - The release commit must be on master.
  - The app's files are the ones the test workflow lists under `paths:`, which is what starts it.
  - A run of the test workflow for a push to master counts when none of those files differs between
    its commit and the release commit: it tested the very app that is released, whichever of the two
    commits is the older.
  - Of those runs the newest that had a machine for every job decides. It must have passed.

It stops, with the workflow, the commit, the run's address and what to do, when
  - no such run is there (the tests never ran for this app);
  - the run has not finished: nothing waits here, the release is started again when it has;
  - a job of the run ran and did not pass;
  - a job that ran and did not pass was run again, whatever the second result (TESTING.md: a failed
    test is fixed, not tried again);
  - GitHub had no machine for some of its jobs, so not every test ran.

When GitHub had no Mac. Such a job was cancelled before it started, and nothing in it ran: it has
neither failed nor passed, and the release waits for it. requeue.yml queues these jobs again by
itself, three times. After that a person may queue them again on the run's page ("Re-run failed
jobs"), and only when no job that ran is among the failed ones: GitHub would run that one again too,
and this script then refuses the run for good. The other way is the next change to the app, whose run
tests it anew. There is no list of exceptions: a release never goes out on tests that did not run.
"""
import argparse
import ast
import json
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
PASSED, FAILED, AGAIN, NO_MACHINE, RUNNING = 'passed', 'failed', 'run again', 'no machine', 'running'
SCANNED = 100  # runs of the test workflow that are looked at, newest first


class Stop(Exception):
    """The release does not go on; the text says why and what to do."""


# ---- What a run of the tests says -----------------------------------------------------------------

def ran(job):
    """Did a machine take this job? One that GitHub cancelled while it waited has no machine and no step."""
    return bool(job.get('runner_id')) or bool(job.get('steps'))


def not_passed(job):
    """A job that ran and did not pass: failed, ran out of time, or was stopped while it ran."""
    done = job.get('conclusion')
    return done in ('failure', 'timed_out') or (ran(job) and done not in ('success', 'skipped', 'neutral'))


def verdict(run, jobs):
    """(PASSED | FAILED | AGAIN | NO_MACHINE | RUNNING, the jobs it is about).

    run: GitHub's run, with `status` and `conclusion`.
    jobs: the jobs of every try of the run (`filter=all`), each with `name`, `run_attempt`,
          `conclusion`, `runner_id`, `steps`, `started_at` and `completed_at`.
    """
    if run.get('status') != 'completed':
        return RUNNING, []
    def attempt(job):
        return job.get('run_attempt') or 1

    def same_work(a, b):
        # A later try lists the jobs it did not start again once more, with the machine and times of before.
        return all(a.get(k) == b.get(k) for k in ('runner_id', 'started_at', 'completed_at'))
    tries = {}
    for job in sorted(jobs, key=attempt):
        tries.setdefault(job['name'], []).append(job)
    again = sorted(name for name, each in tries.items()
                   if any(not_passed(j) and attempt(j) < attempt(later) and not same_work(j, later) for j in each for later in each))
    if again:
        return AGAIN, again
    if run.get('conclusion') == 'success':
        # A job that may fail (continue-on-error) leaves the run green: the workflow says so itself.
        return PASSED, []
    # Each job as it last ran. A job that was not queued again keeps the result of its earlier try.
    last = [j for each in tries.values() for j in each if attempt(j) == attempt(each[-1])]
    failed = sorted(j['name'] for j in last if not_passed(j))
    if failed:
        return FAILED, failed
    waiting = sorted(j['name'] for j in last if j.get('conclusion') not in ('success', 'skipped', 'neutral'))
    if waiting:
        return NO_MACHINE, waiting
    # Red without a job that says why (the workflow file could not be read, for example).
    return FAILED, []


def decide(workflow, commit, on_master, runs, same_app, jobs_of):
    """Returns what to print when the release may go on; raises Stop otherwise.

    workflow: the test workflow's file name. commit: the release commit.
    on_master: whether that commit is on master.
    runs: the test workflow's runs for pushes to master, newest first.
    same_app(sha): whether no file of the app differs between that commit and the release commit
                   (None: git could not tell).
    jobs_of(run): the jobs of every try of a run.
    """
    short = commit[:9]
    if not on_master:
        raise Stop(f'Commit {short} is not on master. Only what is merged is released: {workflow} tests pushes to master '
                   'and nothing else. Merge the change, wait for its tests, and release the master commit.')
    lost = []
    found = False
    for run in runs[:SCANNED]:
        same = True if run['head_sha'] == commit else same_app(run['head_sha'])
        if same is None:
            raise Stop(f'git could not compare commit {run["head_sha"][:9]} of {workflow} run {run["html_url"]} with the release '
                       f'commit {short}, so nobody can tell whether that run tested this app. Start this job again; if it '
                       'says the same, look at the "fetch" lines above.')
        if not same:
            if found:
                break  # older runs tested an older app
            continue
        found = True
        what, names = verdict(run, jobs_of(run))
        where = f'{workflow} run {run["html_url"]} (commit {run["head_sha"][:9]})'
        listed = ', '.join(names)
        if what == PASSED:
            note = ''.join(f'\n  (An earlier run of the same app had no machine for {n}: {u})' for u, n in lost)
            return (f'The tests passed: {where} tested the app that commit {short} releases'
                    + ('.' if run['head_sha'] == commit else ': no file of the app differs between the two commits.') + note)
        if what == RUNNING:
            raise Stop(f'The tests have not finished: {where} is the run that tests the app of commit {short}, and it is still '
                       'going. Nothing is released before it is green. When it is, start this release job again (on its '
                       'page: "Re-run failed jobs"; it is no test, and nothing was sent yet).')
        if what == AGAIN:
            raise Stop(f'A failed test was run again: in {where}, {listed} ran, did not pass, and was started again. A failed '
                       f'test is fixed, not tried again (TESTING.md), so this run does not count for commit {short}, green '
                       'or not. Fix what failed, merge it, and release the commit whose tests pass the first time.')
        if what == FAILED:
            raise Stop(f'The tests did not pass: {where} tested the app of commit {short}, and '
                       + (f'{listed} did not pass' if names else 'it is red without a job that ran')
                       + '. Nothing is released from it. Fix what failed, merge it, and release the commit whose tests pass.')
        lost.append((run['html_url'], listed))
    if lost:
        url, names = lost[0]
        raise Stop(f'Not every test ran: GitHub had no machine for {names} in {workflow} run {url}, which tests the app of '
                   f'commit {short}. No test failed, and none of these ran, so the release waits. requeue.yml queues such '
                   'jobs again three times by itself; after that, queue them again on the run\'s page ("Re-run failed jobs"), '
                   'which is allowed only because no job that ran is among them, or release after the next change to '
                   'the app, whose run tests it anew. Then start this release job again.')
    raise Stop(f'No run of {workflow} on master tested the app that commit {short} releases: none of its last {min(len(runs), SCANNED)} runs '
               'for a push to master is of a commit with the same app files. The tests start when a file under the '
               f'`paths:` of .github/workflows/{workflow} changes on master. Release a commit whose app they have run for.')


# ---- The app's files ------------------------------------------------------------------------------

def watched(workflow_file):
    """The `paths:` that a push to master must touch for the test workflow to run, as it lists them."""
    text = pathlib.Path(workflow_file).read_text(encoding='utf-8')
    line = re.search(r'^\s+paths: (\[.*\])\s*$', text, re.M)
    try:
        paths = ast.literal_eval(line.group(1)) if line else None
    except (ValueError, SyntaxError):
        paths = None
    if not isinstance(paths, list) or not paths or not all(isinstance(p, str) for p in paths):
        raise Stop(f'{pathlib.Path(workflow_file).name} does not list its `paths:` on one line, so nobody can tell which '
                   'files are the app\'s. Nothing is released until it does.')
    return paths


def matches(patterns, path):
    """Does a list of GitHub's path patterns take this file? The last pattern that fits decides, and
    one that starts with ! leaves the file out. `*` stands for anything but a slash and `**` for
    anything; a pattern with another of GitHub's signs is taken to fit, to be on the safe side."""
    taken = False
    for pattern in patterns:
        leaves_out, pattern = pattern.startswith('!'), pattern.removeprefix('!')
        if re.search(r'[?+\[\]\\]', pattern):
            fits = True
        else:
            fits = re.fullmatch(''.join('.*' if part == '**' else '[^/]*' if part == '*' else re.escape(part)
                                        for part in re.split(r'(\*\*|\*)', pattern)), path) is not None
        if fits:
            taken = not leaves_out
    return taken


def differing(a, b, root=None):
    """The files that differ between two commits, or None when git cannot say. A workflow's checkout
    has only its own commit, so the two are fetched first, each without its history or file contents."""
    def git(*args):
        return subprocess.run(['git', *args], cwd=str(root or ROOT), capture_output=True, text=True)
    for commit in (a, b):
        if not re.fullmatch(r'[0-9a-f]{40}', commit or ''):
            return None
        if git('cat-file', '-e', f'{commit}^{{commit}}').returncode != 0:
            fetched = git('fetch', '--quiet', '--depth=1', '--filter=blob:none', 'origin', commit)
            if fetched.returncode != 0:
                print(f'fetch of {commit}: {fetched.stderr.strip()}')
                return None
    listed = git('diff', '--name-only', '--no-renames', '-z', a, b)
    return [f for f in listed.stdout.split('\0') if f] if listed.returncode == 0 else None


# ---- GitHub ---------------------------------------------------------------------------------------

def gh(*args):
    return subprocess.run(['gh', 'api', *args], check=True, capture_output=True, text=True).stdout


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('workflow', help='the test workflow, ios.yml for example')
    parser.add_argument('--commit', default=None, help='the commit that is released (default: $GITHUB_SHA)')
    o = parser.parse_args(argv)
    repo = os.environ['GITHUB_REPOSITORY']
    try:
        commit = (o.commit if o.commit is not None else os.environ.get('GITHUB_SHA', '')).strip()
        if not re.fullmatch(r'[0-9a-f]{40}', commit):
            raise Stop(f'Which commit is released is not known ("{commit}" is not a commit\'s 40 characters), so its tests '
                       f'cannot be found in {o.workflow}. Nothing is released.')
        paths = watched(ROOT / '.github/workflows' / o.workflow)
        try:
            # "ahead" or "identical": master has the commit.
            on_master = gh(f'repos/{repo}/compare/{commit}...master', '--jq', '.status').strip() in ('ahead', 'identical')
        except subprocess.CalledProcessError:
            on_master = False
        runs = json.loads(gh('-X', 'GET', f'repos/{repo}/actions/workflows/{o.workflow}/runs', '-f', 'branch=master',
                             '-f', 'event=push', '-f', f'per_page={SCANNED}'))['workflow_runs']

        def same_app(sha):
            files = differing(sha, commit)
            return None if files is None else not [f for f in files if matches(paths, f)]

        def jobs_of(run):
            out = gh('--paginate', f'repos/{repo}/actions/runs/{run["id"]}/jobs?filter=all&per_page=100', '--jq', '.jobs[]')
            return [json.loads(line) for line in out.splitlines() if line.strip()]
        print(decide(o.workflow, commit, on_master, runs, same_app, jobs_of))
    except Stop as stop:
        print(f'::error title=Not released: {o.workflow} has not passed for this app::{stop}')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
