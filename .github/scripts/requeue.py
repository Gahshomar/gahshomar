#!/usr/bin/env python3
"""Queues the jobs of a finished run again when GitHub had no machine for them.

    requeue.py RUN_ID       (in a workflow: GH_TOKEN and GITHUB_REPOSITORY are set)

GitHub gives up on a job that no machine took: after 15 minutes or more of waiting the job is
cancelled without a step, its page says "The job was not acquired by Runner of type hosted even
after multiple attempts", and the run is red though nothing was tested. Such a job is queued
again here. A job that ran is never run again, whatever its result (TESTING.md: a failed test is
fixed, not tried again), so a run in which a test failed is left as it is.
"""
import json
import os
import subprocess
import sys

LOST = 'was not acquired by Runner'  # GitHub's note on a job that no machine took
ATTEMPTS = 4  # of one run, the first included: queued again three times at most


def lost(job):
    """Did no machine take this job? It was cancelled without a machine, a step, or another reason."""
    ran = bool(job.get('runner_id')) or bool(job.get('steps'))
    return job['conclusion'] == 'cancelled' and not ran and any(LOST in n for n in job.get('notes', []))


def decide(attempt, jobs, newer):
    """(queue again?, why), for a finished run.

    attempt: which try of the run this was, from 1.
    jobs: the jobs of that try, each with GitHub's `name`, `conclusion`, `runner_id` and `steps`,
          and `notes`: the texts GitHub wrote on the job's page.
    newer: whether the same workflow has started again on the branch since.
    """
    without = [j['name'] for j in jobs if lost(j)]
    others = [j['name'] for j in jobs if j['conclusion'] not in ('success', 'skipped') and not lost(j)]
    if not without:
        return False, 'Every job that did not pass had a machine: nothing to queue again.'
    names = ', '.join(without)
    if others:
        # GitHub can only queue again all jobs that did not pass, and the run stays red anyway.
        return False, (f'No machine for {names}, but {", ".join(others)} ran and did not pass: '
                       'a job that ran is not run again.')
    if newer:
        # It tests this commit too, and a waiting newer run would be cancelled to make room.
        return False, f'No machine for {names}, but the workflow has started again for a newer commit.'
    if attempt >= ATTEMPTS:
        return False, f'No machine for {names}, the {attempt}th time: giving up.'
    return True, f'No machine for {names} (try {attempt} of {ATTEMPTS}): queued again. No job that ran is run again.'


def api(path, *args):
    out = subprocess.run(['gh', 'api', path, *args], check=True, capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def main(run_id):
    repo = os.environ['GITHUB_REPOSITORY']
    run = api(f'repos/{repo}/actions/runs/{run_id}')
    jobs = api(f'repos/{repo}/actions/runs/{run_id}/jobs?filter=latest&per_page=100')['jobs']
    for job in jobs:
        if job['conclusion'] == 'cancelled':
            job['notes'] = [a.get('message') or '' for a in api(f'repos/{repo}/check-runs/{job["id"]}/annotations')]
    runs = api(f'repos/{repo}/actions/workflows/{run["workflow_id"]}/runs', '-X', 'GET',
               '-f', f'branch={run["head_branch"]}', '-f', 'per_page=20')['workflow_runs']
    newer = any(r['run_number'] > run['run_number'] for r in runs)
    again, why = decide(run['run_attempt'], jobs, newer)
    print(f'{run["name"]} #{run["run_number"]}: {why}')
    if again:
        api(f'repos/{repo}/actions/runs/{run_id}/rerun-failed-jobs', '-X', 'POST')
        print(f'::notice title=Queued again::{run["name"]} #{run["run_number"]}: {why}')


if __name__ == '__main__':
    main(sys.argv[1])
