""".github/scripts/release_gate.py: which releases go on and which stop, with invented answers of
GitHub's (the runs of a test workflow on master, the jobs of every try of a run) and of git (whether
a file of the app differs between two commits)."""
import importlib.util
import json
import pathlib

import pytest

ROOT = pathlib.Path(__file__).parent.parent
spec = importlib.util.spec_from_file_location('release_gate', ROOT / '.github/scripts/release_gate.py')
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)

RELEASE, TESTED, OLDER, NEWER = 'c' * 40, 'a' * 40, '9' * 40, 'd' * 40
STEPS = [{'name': 'Set up job'}]


def run(number, sha, conclusion='success', status='completed'):
    return {'id': number, 'head_sha': sha, 'status': status, 'conclusion': conclusion if status == 'completed' else None,
            'html_url': f'https://github.example/runs/{number}'}


def job(name, conclusion='success', attempt=1, machine=True, began=None):
    """began: the try in which it really ran. A later try lists a job that it did not start again once
    more, with the machine and the times of before (as GitHub does: run 51844136094 of ios.yml)."""
    began = began or attempt
    return {'name': name, 'conclusion': conclusion, 'run_attempt': attempt,
            'runner_id': 1000005800 + began if machine else 0, 'steps': STEPS if machine else [],
            'started_at': f'2026-12-25T2{began}:30:56Z', 'completed_at': f'2026-12-25T2{began}:58:00Z'}


def no_mac(name, attempt=1):
    return job(name, 'cancelled', attempt, machine=False)


def decide(runs, jobs, same=(RELEASE, TESTED), on_master=True, commit=RELEASE):
    """same: the commits whose app files are the release commit's. jobs: {run id: its jobs}."""
    return gate.decide('ios.yml', commit, on_master, runs, lambda sha: sha in same, lambda r: jobs[r['id']])


def stopped(*args, **kwargs):
    with pytest.raises(gate.Stop) as stop:
        decide(*args, **kwargs)
    text = str(stop.value)
    # Every stop names the workflow and the commit, and says what to do.
    assert 'ios.yml' in text and RELEASE[:9] in text, text
    return text


def test_a_release_goes_on_when_the_tests_of_its_app_passed():
    # The version file's commit starts no tests: the run is of an older commit with the same app.
    said = decide([run(7, TESTED)], {7: [job('ui'), job('ipad'), job('watch')]})
    assert 'The tests passed' in said and 'runs/7' in said and 'no file of the app differs' in said
    # The run of the release commit itself needs no comparison.
    said = gate.decide('ios.yml', RELEASE, True, [run(8, RELEASE)], lambda sha: 1 / 0, lambda r: [job('ui')])
    assert 'runs/8' in said and 'differs' not in said
    # A newer run on master that tested another app is passed over, whatever it says.
    said = decide([run(9, NEWER, 'failure'), run(7, TESTED)], {9: [job('ui', 'failure')], 7: [job('ui')]})
    assert 'runs/7' in said
    # A job that is allowed to fail leaves the run green, as the workflow says itself.
    assert 'The tests passed' in decide([run(7, TESTED)], {7: [job('build'), job('widgets-board / board', 'failure')]})


def test_a_failed_test_stops_the_release():
    text = stopped([run(7, TESTED, 'failure')], {7: [job('ui'), job('ipad', 'failure'), job('watch')]})
    assert 'The tests did not pass' in text and 'runs/7' in text and 'ipad did not pass' in text and 'Fix what failed' in text
    # Also a job that a person or a time limit stopped while it ran, and a job GitHub lost beside it.
    text = stopped([run(7, TESTED, 'cancelled')], {7: [job('ui', 'cancelled'), no_mac('newest (ipad)')]})
    assert 'ui did not pass' in text and 'newest (ipad)' not in text
    text = stopped([run(7, TESTED, 'failure')], {7: [job('ui', 'timed_out')]})
    assert 'ui did not pass' in text
    # An older green run of another app does not help.
    text = stopped([run(7, TESTED, 'failure'), run(5, OLDER)], {7: [job('ui', 'failure')], 5: [job('ui')]})
    assert 'runs/7' in text and 'runs/5' not in text
    # Red without any job (a workflow file GitHub could not read): not passed.
    assert 'red without a job that ran' in stopped([run(7, TESTED, 'failure')], {7: []})


def test_no_run_of_the_tests_stops_the_release():
    text = stopped([], {})
    assert 'No run of ios.yml on master tested the app' in text and '`paths:`' in text
    # Runs there are, but of another app.
    text = stopped([run(9, NEWER), run(5, OLDER)], {9: [job('ui')], 5: [job('ui')]})
    assert 'No run of ios.yml on master tested the app' in text and 'last 2 runs' in text


def test_a_run_that_has_not_finished_stops_the_release_and_nothing_waits():
    for status in ('queued', 'in_progress', 'waiting'):
        text = stopped([run(7, TESTED, status=status)], {7: [job('ui', None)]})
        assert 'have not finished' in text and 'runs/7' in text and 'start this release job again' in text
    # An older green run of the same files does not stand in for the one that is running.
    text = stopped([run(8, RELEASE, status='in_progress'), run(7, TESTED)], {8: [], 7: [job('ui')]})
    assert 'runs/8' in text


def test_a_run_that_github_had_no_mac_for_has_not_passed():
    # Run 51920699566 of ios.yml (2026-12-26): every test that ran passed, two jobs never got a Mac.
    jobs = [job('ui'), job('ipad'), job('watch'), no_mac('newest (iphone)'), no_mac('newest (iphone-system)'),
            job('videos (newest-iphone)', 'skipped', machine=False)]
    text = stopped([run(7, TESTED, 'failure')], {7: jobs})
    assert 'Not every test ran' in text and 'no machine for newest (iphone), newest (iphone-system)' in text and 'runs/7' in text
    assert 'No test failed' in text and 'requeue.yml' in text and 'Re-run failed jobs' in text and 'next change to the app' in text
    assert 'videos' not in text
    # The way through: the jobs that never ran are queued again (requeue.yml, or by hand) and pass.
    # The second try lists the jobs of the first that it did not start again, as they were.
    again = jobs[:3] + [job(n, attempt=2, began=1) for n in ('ui', 'ipad', 'watch')] + [
        no_mac('newest (iphone)'), no_mac('newest (iphone-system)'),
        job('newest (iphone)', attempt=2), job('newest (iphone-system)', attempt=2), job('videos (newest-iphone)', attempt=2)]
    assert 'The tests passed' in decide([run(7, TESTED, 'success')], {7: again})
    # Still no machine the second time: still waiting.
    again = jobs[:3] + [no_mac('newest (iphone)'), no_mac('newest (iphone)', 2)]
    assert 'Not every test ran' in stopped([run(7, TESTED, 'cancelled')], {7: again})
    # Or another run on master tested the same files and had its machines: that one decides.
    said = decide([run(8, RELEASE, 'failure'), run(7, TESTED)], {8: [no_mac('ui')], 7: [job('ui')]})
    assert 'The tests passed' in said and 'runs/7' in said and 'runs/8' in said
    text = stopped([run(8, RELEASE, 'failure'), run(7, TESTED, 'failure')], {8: [no_mac('ui')], 7: [job('ui', 'failure')]})
    assert 'The tests did not pass' in text and 'runs/7' in text


def test_a_failed_test_that_was_run_again_never_counts():
    # Queued again by hand after it failed, and green the second time: the run is green, the release stops.
    jobs = [job('ui'), job('ipad', 'failure'), job('ipad', attempt=2)]
    text = stopped([run(7, TESTED, 'success')], {7: jobs})
    assert 'A failed test was run again' in text and 'ipad ran, did not pass, and was started again' in text and 'runs/7' in text
    # Also when the second try is still red, or one job failed and another never got a machine.
    assert 'run again' in stopped([run(7, TESTED, 'failure')], {7: [job('ui', 'failure'), job('ui', 'failure', 2)]})
    jobs = [job('ui', 'timed_out'), no_mac('ipad'), job('ui', attempt=2), job('ipad', attempt=2)]
    assert 'ui ran, did not pass' in stopped([run(7, TESTED, 'success')], {7: jobs})
    # A failed job that a later try only lists again was not run again: the run has simply failed.
    jobs = [job('ui', 'failure'), no_mac('ipad'), job('ui', 'failure', attempt=2, began=1), job('ipad', attempt=2)]
    text = stopped([run(7, TESTED, 'failure')], {7: jobs})
    assert 'The tests did not pass' in text and 'ui did not pass' in text and 'run again' not in text


def test_only_what_is_on_master_is_released():
    text = stopped([run(7, TESTED)], {7: [job('ui')]}, on_master=False)
    assert 'is not on master' in text


def test_a_commit_that_git_cannot_compare_stops_the_release():
    with pytest.raises(gate.Stop) as stop:
        gate.decide('ios.yml', RELEASE, True, [run(7, TESTED)], lambda sha: None, lambda r: [job('ui')])
    assert 'git could not compare' in str(stop.value) and 'runs/7' in str(stop.value)


def test_the_apps_files_are_the_test_workflows_paths(tmp_path):
    paths = gate.watched(ROOT / '.github/workflows/ios.yml')
    assert gate.matches(paths, 'ios/Gahshomar/RootView.swift') and gate.matches(paths, 'core/src/lib.rs') and gate.matches(paths, 'Cargo.lock')
    # The version file that starts the release, the App Store page and the Mac app are not the iPhone app.
    for other in ('ios/testflight-version.txt', 'ios/appstore/settings.json', 'ios/GahshomarMac/MainView.swift', 'TESTING.md', 'site/index.html'):
        assert not gate.matches(paths, other), other
    assert gate.matches(gate.watched(ROOT / '.github/workflows/macos.yml'), 'ios/GahshomarMac/MainView.swift')
    assert gate.matches(gate.watched(ROOT / '.github/workflows/windows.yml'), 'windows/Gahshomar/App.xaml.cs')
    # A workflow whose paths cannot be read says nothing about which files are the app's.
    odd = tmp_path / 'odd.yml'
    odd.write_text('on:\n  push:\n    paths:\n      - ios/**\n')
    with pytest.raises(gate.Stop):
        gate.watched(odd)


def test_two_commits_are_compared_by_their_files(tmp_path):
    import subprocess

    def git(*args):
        return subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@example.org', *args], cwd=tmp_path,
                              check=True, capture_output=True, text=True).stdout.strip()
    git('init', '-q')
    (tmp_path / 'ios').mkdir()
    (tmp_path / 'ios/App.swift').write_text('one\n')
    git('add', '.'), git('commit', '-qm', 'app')
    tested = git('rev-parse', 'HEAD')
    (tmp_path / 'ios/testflight-version.txt').write_text('6.0.0\n')
    git('add', '.'), git('commit', '-qm', 'version')
    release = git('rev-parse', 'HEAD')
    (tmp_path / 'ios/App.swift').write_text('two\n')
    git('add', '.'), git('commit', '-qm', 'app again')
    newer = git('rev-parse', 'HEAD')
    paths = ['ios/**', '!ios/*testflight-version.txt']
    assert [f for f in gate.differing(tested, release, tmp_path) if gate.matches(paths, f)] == []
    assert [f for f in gate.differing(newer, release, tmp_path) if gate.matches(paths, f)] == ['ios/App.swift']
    for gone in ('f' * 40, 'master', '', None, '--upload-pack=x'):
        assert gate.differing(gone, release, tmp_path) is None


def test_the_script_says_why_it_stopped(monkeypatch, capsys):
    monkeypatch.setenv('GITHUB_REPOSITORY', 'someone/something')
    monkeypatch.delenv('GITHUB_SHA', raising=False)
    # The commit of the build that is handed in was not found: nothing is asked, nothing goes on.
    assert gate.main(['ios.yml', '--commit', '']) == 1
    out = capsys.readouterr().out
    assert out.startswith('::error title=Not released: ios.yml has not passed for this app::') and 'is not known' in out
    # Asked in this order below; the jobs' address has "/runs/" in it too, so it comes first here.
    answers = {'compare': 'ahead\n', 'jobs': json.dumps(job('ui')) + '\n' + json.dumps(job('ipad')) + '\n',
               'runs': json.dumps({'workflow_runs': [run(7, TESTED)]})}
    asked = []

    def gh(*args):
        asked.append(args)
        return answers[next(k for k in answers if any(f'/{k}' in a for a in args))]
    monkeypatch.setattr(gate, 'gh', gh)
    monkeypatch.setattr(gate, 'differing', lambda a, b, root=None: ['ios/testflight-version.txt', 'TESTING.md'])
    assert gate.main(['ios.yml', '--commit', RELEASE]) == 0
    assert 'The tests passed' in capsys.readouterr().out
    # Only pushes to master are asked for, and the jobs of every try.
    assert any('branch=master' in a for a in asked[1]) and any('event=push' in a for a in asked[1])
    assert any('filter=all' in a for a in asked[2])
    monkeypatch.setattr(gate, 'differing', lambda a, b, root=None: ['ios/Gahshomar/RootView.swift'])
    assert gate.main(['ios.yml', '--commit', RELEASE]) == 1
    assert 'No run of ios.yml on master tested the app' in capsys.readouterr().out
    answers['compare'] = 'diverged\n'
    assert gate.main(['ios.yml', '--commit', RELEASE]) == 1
    assert 'is not on master' in capsys.readouterr().out
