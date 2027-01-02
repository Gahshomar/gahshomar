#!/usr/bin/env python3
"""Stops a release whose app has not passed its own tests on master (rule release-needs-passing-tests).

    release_gate.py TEST_WORKFLOW [--commit SHA] [--ask NAME]
    release_gate.py TEST_WORKFLOW --store-package RUN_ID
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

Tests that may fail without the run being red (BESIDE): Windows' Widgets board and the PowerToys
Command Palette, which Microsoft changes. Master stays green and daily work goes on, but a release
needs both of them passed in the very run that counts above, and not failed since in a run of
windows-widgets.yml by itself for the same app. If one failed, was run again after it failed, or did
not run, the release stops, and with --ask (NAME is what is released, the tag) it asks the maintainer
in an issue with the label question. Only the maintainer's yes lets that one commit out: an entry in
qa/windows-released-anyway.json on master (see `said_yes`; TESTING.md says how to write it).

--store-package is for the run of the tests itself: may its package be named as the one for the Store?
Not when another test of the run did not pass and was started again, which no yes lets out either. It
writes checked=true or checked=false for the next step and is no failure either way.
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
# Jobs that may fail without the run being red, and that a release needs all the same: the names GitHub
# gives them in a run of the test workflow, and the workflow that runs them by itself too.
BESIDE = {'windows.yml': {'widgets-board / board': 'Widgets board', 'widgets-board / palette': 'Command Palette'}}
ALONE = {'windows.yml': 'windows-widgets.yml'}
# No tests: the call of that workflow, the job that captions the films of those two (it fails when they made none),
# and the job that names the package by what this script says.
NO_TEST = {'windows.yml': ('widgets-board', 'widgets-board / captions', 'store-package')}
YES = 'qa/windows-released-anyway.json'
NOT_PASSED = DID_NOT_PASS, DID_NOT_RUN = 'did not pass', 'did not run to its end'  # what came of such a test


class Stop(Exception):
    """The release does not go on; the text says why and what to do."""


class Ask(Stop):
    """Only the maintainer's yes lets this release out. `failed`: [(test, what came of it, run address)]."""
    def __init__(self, text, failed):
        super().__init__(text)
        self.failed = failed


# ---- What a run of the tests says -----------------------------------------------------------------

def ran(job):
    """Did a machine take this job? One that GitHub cancelled while it waited has no machine and no step."""
    return bool(job.get('runner_id')) or bool(job.get('steps'))


def not_passed(job):
    """A job that ran and did not pass: failed, ran out of time, or was stopped while it ran."""
    done = job.get('conclusion')
    return done in ('failure', 'timed_out') or (ran(job) and done not in ('success', 'skipped', 'neutral'))


def attempt(job):
    return job.get('run_attempt') or 1


def by_name(jobs):
    """{name: that job in every try, the first try first}"""
    tries = {}
    for job in sorted(jobs, key=attempt):
        tries.setdefault(job['name'], []).append(job)
    return tries


def run_again(jobs):
    """The jobs that ran, did not pass and were started again, whatever came of it then."""
    def same_work(a, b):
        # A later try lists the jobs it did not start again once more, with the machine and times of before.
        return all(a.get(k) == b.get(k) for k in ('runner_id', 'started_at', 'completed_at'))
    return sorted(name for name, each in by_name(jobs).items()
                  if any(not_passed(j) and attempt(j) < attempt(later) and not same_work(j, later) for j in each for later in each))


def verdict(run, jobs):
    """(PASSED | FAILED | AGAIN | NO_MACHINE | RUNNING, the jobs it is about).

    run: GitHub's run, with `status` and `conclusion`.
    jobs: the jobs of every try of the run (`filter=all`), each with `name`, `run_attempt`,
          `conclusion`, `runner_id`, `steps`, `started_at` and `completed_at`.
    """
    if run.get('status') != 'completed':
        return RUNNING, []
    again = run_again(jobs)
    if again:
        return AGAIN, again
    if run.get('conclusion') == 'success':
        # A job that may fail (continue-on-error) leaves the run green: the workflow says so itself.
        return PASSED, []
    # Each job as it last ran. A job that was not queued again keeps the result of its earlier try.
    last = [j for each in by_name(jobs).values() for j in each if attempt(j) == attempt(each[-1])]
    failed = sorted(j['name'] for j in last if not_passed(j))
    if failed:
        return FAILED, failed
    waiting = sorted(j['name'] for j in last if j.get('conclusion') not in ('success', 'skipped', 'neutral'))
    if waiting:
        return NO_MACHINE, waiting
    # Red without a job that says why (the workflow file could not be read, for example).
    return FAILED, []


def required(workflow, jobs):
    """The jobs that no yes stands in for: all but the two widget tests and those that test nothing."""
    aside = {*BESIDE.get(workflow, ()), *NO_TEST.get(workflow, ())}
    return [j for j in jobs if j['name'] not in aside]


def required_verdict(workflow, run, jobs):
    """The verdict without the jobs that are judged by `beside`. GitHub may end a run as cancelled when one of
    those never got a machine; when every other job is fine, that is no fault of theirs."""
    rest = required(workflow, jobs)
    what, names = verdict(run, rest)
    if rest and what == FAILED and not names and any(j not in rest and j.get('conclusion') != 'success' for j in jobs):
        return PASSED, []
    return what, names


def beside(workflow, run, jobs, alone=()):
    """[(test, what came of it, run address)] of the tests that may fail and did not pass.

    alone: [(run, its jobs)] of the workflow that runs them by itself, for commits with the same app.
    A failure is never made good by a later pass: the maintainer decides."""
    bad = []
    for name, test in BESIDE.get(workflow, {}).items():
        tries = [j for j in jobs if j['name'] == name]
        if any(j.get('conclusion') and not_passed(j) for j in tries):
            bad.append((test, DID_NOT_PASS, run['html_url']))
        elif not any(j.get('conclusion') == 'success' for j in tries):
            bad.append((test, DID_NOT_RUN, run['html_url']))
        for other, its in alone:
            if any(j['name'] == name.split(' / ')[-1] and j.get('conclusion') and not_passed(j) for j in its):
                bad.append((test, DID_NOT_PASS, other['html_url']))
    return bad


def first_end(jobs):
    """When the first try of a run ended, as GitHub writes times (they sort as text)."""
    return max((j.get('completed_at') or '' for j in jobs if (j.get('run_attempt') or 1) == 1), default='')


def said_yes(entries, commit, failed):
    """The maintainer's answer that lets this commit out in spite of `failed`, or None.

    An entry of qa/windows-released-anyway.json: {"commit": all 40 characters of the commit that is released
    (for a package of windows.yml, the commit of its run), "failed": {"Widgets board": {address of the run: "did not
    pass" or "did not run to its end", as `beside` says it}}, "answer": the address of the maintainer's comment,
    "on": the day}. It counts for that commit, those tests, those runs and what came of them, and for nothing else: a
    test that had no machine when the maintainer said yes, and then ran and failed, is a new question."""
    for e in entries:
        if e['commit'] == commit and all(e['failed'].get(test, {}).get(url) == what for test, what, url in failed):
            return e['answer']
    return None


def listed(failed):
    return '; '.join(f'{test} {what} in {url}' for test, what, url in failed)


def with_consent(workflow, commit, failed, entries):
    """What to add to the message when nothing failed or the maintainer said yes; raises Ask otherwise."""
    if not failed:
        return ''
    answer = said_yes(entries(), commit, failed)
    if answer:
        return f'\n  ({listed(failed)}. The maintainer said yes to this commit all the same: {answer})'
    raise Ask(f'{listed(failed)}. Master stays green with that, but commit {commit[:9]} is not released: it needs both '
              'the Widgets board and the Command Palette test passed for the same app. Ask the maintainer in an issue with '
              f'the label question. Only after a yes, add this commit to {YES} on master (TESTING.md, "When the '
              'Widgets board or the Command Palette test failed") and start this job again. Without a yes: fix what failed. '
              f'After a fix in the app, release the commit whose tests pass. A fix of the widget test alone does not start {workflow}, '
              'and its later pass does not clear this failure: then the release waits for the yes or for the next change to the app.', failed)


def decide(workflow, commit, on_master, runs, same_app, jobs_of, alone=lambda since: [], entries=lambda: []):
    """Returns what to print when the release may go on; raises Stop otherwise.

    workflow: the test workflow's file name. commit: the release commit.
    on_master: whether that commit is on master.
    runs: the test workflow's runs for pushes to master, newest first.
    same_app(sha): whether no file of the app differs between that commit and the release commit
                   (None: git could not tell).
    jobs_of(run): the jobs of every try of a run.
    alone(since): the runs of ALONE that began after that time, for commits with the same app, with their jobs.
    entries(): what is in YES on master.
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
        jobs = jobs_of(run)
        what, names = required_verdict(workflow, run, jobs)
        where = f'{workflow} run {run["html_url"]} (commit {run["head_sha"][:9]})'
        which = ', '.join(names)
        if what == PASSED:
            yes = with_consent(workflow, commit, beside(workflow, run, jobs, alone(first_end(jobs)) if workflow in ALONE else ()), entries)
            note = ''.join(f'\n  (An earlier run of the same app had no machine for {n}: {u})' for u, n in lost)
            return (f'The tests passed: {where} tested the app that commit {short} releases'
                    + ('.' if run['head_sha'] == commit else ': no file of the app differs between the two commits.') + note + yes)
        if what == RUNNING:
            raise Stop(f'The tests have not finished: {where} is the run that tests the app of commit {short}, and it is still '
                       'going. Nothing is released before it is green. When it is, start this release job again (on its '
                       'page: "Re-run failed jobs"; it is no test, and nothing was sent yet).')
        if what == AGAIN:
            raise Stop(f'A failed test was run again: in {where}, {which} ran, did not pass, and was started again. A failed '
                       f'test is fixed, not tried again (TESTING.md), so this run does not count for commit {short}, green '
                       'or not. Fix what failed, merge it, and release the commit whose tests pass the first time.')
        if what == FAILED:
            raise Stop(f'The tests did not pass: {where} tested the app of commit {short}, and '
                       + (f'{which} did not pass' if names else 'it is red without a job that ran')
                       + '. Nothing is released from it. Fix what failed, merge it, and release the commit whose tests pass.')
        lost.append((run['html_url'], which))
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


def output(name, value):
    """For the next steps of a workflow's job."""
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write(f'{name}={value}\n')


def ask(repo, name, commit, failed):
    """The question to the maintainer, once for each release: an issue with the label question."""
    title = f'May {name} go out? A Windows widget test did not pass'
    for issue in json.loads(gh(f'repos/{repo}/issues?labels=question&state=open&per_page=100')):
        if issue['title'] == title and commit in (issue.get('body') or ''):
            return issue['html_url']
    body = '\n'.join([
        f'The Windows release {name} (commit {commit}) has stopped. Nothing was sent to the Microsoft Store.', '',
        *(f'- **{test}** {what}: {url}' for test, what, url in failed), '',
        'The other tests of this app passed. These two use the Widgets board and the PowerToys Command Palette, which are '
        'Microsoft\'s and change, so a failure can be theirs or the app\'s.', '',
        '**May this commit be released all the same?**', '',
        'A. No: what failed is fixed first (recommended, until someone has looked at why it failed).',
        'B. Yes, this one commit.', '',
        f'After a yes: an entry in `{YES}` with the address of the answer, and the job `tested` of the release is started again '
        '(TESTING.md, "When the Widgets board or the Command Palette test failed").'])
    return json.loads(gh('-X', 'POST', f'repos/{repo}/issues', '-f', f'title={title}', '-f', f'body={body}', '-f', 'labels[]=question'))['html_url']


def store_package(workflow, commit, run, jobs, alone, entries):
    """(may the package of this run be named as the one for the Store?, why), from the run itself."""
    # The workflow starts this job only when the other tests have passed, but not whether they did so the first time. The
    # run itself is still going, so `required_verdict` cannot be asked.
    again = run_again(required(workflow, jobs))
    if again:
        return False, f'NOT FOR THE STORE. A failed test was run again: in {run["html_url"]}, {", ".join(again)} ran, did not pass, and was ' \
                      'started again. A failed test is fixed, not tried again (TESTING.md), so this run never counts, and no yes of the ' \
                      'maintainer changes that. Fix what failed, merge it, and take the package of a run whose tests pass the first time.'
    failed = beside(workflow, run, jobs, alone)
    try:
        return True, 'The Widgets board and the Command Palette test passed with this package, or the maintainer said yes: it may be ' \
                     f'submitted to the Store, unless a later run of {ALONE[workflow]} by itself failed for the same app (TESTING.md, ' \
                     '"Which package may go to the Store").' + with_consent(workflow, commit, failed, entries)
    except Ask as stop:
        return False, f'NOT FOR THE STORE. {stop}'


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('workflow', help='the test workflow, ios.yml for example')
    parser.add_argument('--commit', default=None, help='the commit that is released (default: $GITHUB_SHA)')
    parser.add_argument('--ask', metavar='NAME', help='what is released: when only the maintainer can let it out, ask in an issue')
    parser.add_argument('--store-package', metavar='RUN_ID', help='the run of the tests that asks about its own package')
    o = parser.parse_args(argv)
    repo = os.environ['GITHUB_REPOSITORY']
    commit = ''
    try:
        commit = (o.commit if o.commit is not None else os.environ.get('GITHUB_SHA', '')).strip()
        if not re.fullmatch(r'[0-9a-f]{40}', commit):
            raise Stop(f'Which commit is released is not known ("{commit}" is not a commit\'s 40 characters), so its tests '
                       f'cannot be found in {o.workflow}. Nothing is released.')
        paths = watched(ROOT / '.github/workflows' / o.workflow)

        def runs_of(workflow):
            return json.loads(gh('-X', 'GET', f'repos/{repo}/actions/workflows/{workflow}/runs', '-f', 'branch=master',
                                 '-f', 'event=push', '-f', f'per_page={SCANNED}'))['workflow_runs']

        def same_app(sha):
            files = differing(sha, commit)
            return None if files is None else not [f for f in files if matches(paths, f)]

        def jobs_of(run):
            out = gh('--paginate', f'repos/{repo}/actions/runs/{run["id"]}/jobs?filter=all&per_page=100', '--jq', '.jobs[]')
            return [json.loads(line) for line in out.splitlines() if line.strip()]

        def alone(since):
            # Such a run takes the package of the last green run of the tests. One that began after the run that counts
            # had ended, for a commit with the same app, had that package or one of the same app.
            later = [r for r in runs_of(ALONE[o.workflow]) if r['created_at'] > since and same_app(r['head_sha']) is not False]
            return [(r, jobs_of(r)) for r in later]

        def entries():
            try:
                return json.loads(gh('-H', 'Accept: application/vnd.github.raw+json', f'repos/{repo}/contents/{YES}?ref=master'))
            except (subprocess.CalledProcessError, ValueError) as e:
                print(f'{YES} on master could not be read, so there is no yes: {e}')
                return []

        if o.store_package:
            run = json.loads(gh(f'repos/{repo}/actions/runs/{o.store_package}'))
            jobs = jobs_of(run)
            # The first time nothing can have come after it; started again after a yes, something can.
            checked, why = store_package(o.workflow, commit, run, jobs, alone(first_end(jobs)) if run['run_attempt'] > 1 else (), entries)
            output('checked', str(checked).lower())
            print(why if checked else f'::warning title=This package is not for the Store::{why}')
            if os.environ.get('GITHUB_STEP_SUMMARY'):
                with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as f:
                    f.write(f'### Package for the Microsoft Store\n\n{why}\n')
            return 0
        try:
            # "ahead" or "identical": master has the commit.
            on_master = gh(f'repos/{repo}/compare/{commit}...master', '--jq', '.status').strip() in ('ahead', 'identical')
        except subprocess.CalledProcessError:
            on_master = False
        print(decide(o.workflow, commit, on_master, runs_of(o.workflow), same_app, jobs_of, alone, entries))
    except Stop as stop:
        print(f'::error title=Not released: {o.workflow} has not passed for this app::{stop}')
        if isinstance(stop, Ask) and o.ask:
            print(f'The maintainer is asked: {ask(repo, o.ask, commit, stop.failed)}')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
