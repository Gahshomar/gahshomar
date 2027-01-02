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


# ---- Windows: the Widgets board and the Command Palette test may fail without the run being red ----
BOARD, PALETTE = 'widgets-board / board', 'widgets-board / palette'
YES = {'commit': RELEASE, 'failed': {'Widgets board': {'https://github.example/runs/7': 'did not pass'}}, 'answer': 'https://github.example/issues/1#issuecomment-2', 'on': '2027-01-05'}


def windows_jobs(*others):
    """A run of windows.yml in which everything else passed."""
    return [job('build'), job('cli-films'), job('captions'), job('widgets-board / captions'), job('store-package'), job('release'), *others]


def windows(jobs, conclusion='success', alone=(), entries=(), sha=TESTED, commit=RELEASE):
    asked = []

    def later(since):
        asked.append(since)
        return list(alone)
    said = gate.decide('windows.yml', commit, True, [run(7, sha, conclusion)], lambda s: s in (RELEASE, TESTED), lambda r: jobs, later, lambda: list(entries))
    assert asked, 'the runs of windows-widgets.yml by itself were not looked at'
    return said


def windows_asks(*args, **kwargs):
    with pytest.raises(gate.Ask) as stop:
        windows(*args, **kwargs)
    text = str(stop.value)
    assert 'Ask the maintainer' in text and 'label question' in text and RELEASE[:9] in text and '\n' not in text, text
    return text, stop.value.failed


def test_a_windows_release_needs_both_widget_tests():
    said = windows(windows_jobs(job(BOARD), job(PALETTE)))
    assert 'The tests passed' in said and 'yes' not in said
    # Run 53203251865 of windows.yml (2027-01-01): green, and GitHub's answer for the board's job is failure.
    text, failed = windows_asks(windows_jobs(job(BOARD, 'failure'), job(PALETTE)))
    assert 'Widgets board did not pass in https://github.example/runs/7' in text and 'Command Palette did' not in text
    assert failed == [('Widgets board', 'did not pass', 'https://github.example/runs/7')]
    text, failed = windows_asks(windows_jobs(job(BOARD, 'timed_out'), job(PALETTE, 'failure')))
    assert [f[0] for f in failed] == ['Widgets board', 'Command Palette']
    # Run again after it failed: the first result stays, and only the maintainer can let it out.
    text, failed = windows_asks(windows_jobs(job(BOARD, 'failure'), job(PALETTE), job(BOARD, attempt=2)))
    assert [f[:2] for f in failed] == [('Widgets board', 'did not pass')]
    # Another app's runs are as before: a job that may fail is not asked about there.
    assert 'The tests passed' in decide([run(7, TESTED)], {7: [job('ui'), job(BOARD, 'failure')]})


def test_a_widget_test_that_did_not_run_has_not_passed():
    for conclusion in ('success', 'cancelled', 'failure'):
        text, failed = windows_asks(windows_jobs(no_mac(BOARD), job(PALETTE)), conclusion)
        assert failed == [('Widgets board', 'did not run to its end', 'https://github.example/runs/7')], conclusion
    # The call was skipped as a whole, so neither job is there (run 52892908356).
    text, failed = windows_asks(windows_jobs(job('widgets-board', 'skipped', machine=False)))
    assert [f[0] for f in failed] == ['Widgets board', 'Command Palette']
    assert [f[0] for f in windows_asks(windows_jobs(job(BOARD, 'skipped', machine=False), job(PALETTE)))[1]] == ['Widgets board']
    # It never had a machine, and was queued again: that is its first result.
    assert 'The tests passed' in windows(windows_jobs(no_mac(BOARD), job(PALETTE), job(BOARD, attempt=2)))


def test_the_other_windows_tests_stop_a_release_that_no_yes_lets_out():
    everything = {'commit': RELEASE, 'failed': {t: {'https://github.example/runs/7': 'did not pass'} for t in gate.BESIDE['windows.yml'].values()}, 'answer': 'x', 'on': ''}
    for bad in ([job('build', 'failure')], [job('captions', 'failure'), job('captions', attempt=2)], [no_mac('cli-films')]):
        with pytest.raises(gate.Stop) as stop:
            gate.decide('windows.yml', RELEASE, True, [run(7, TESTED, 'failure')], lambda s: True, lambda r: [*bad, job(BOARD, 'failure'), job(PALETTE)], lambda since: [], lambda: [everything])
        assert not isinstance(stop.value, gate.Ask), stop.value
    # Red, and no job says why: also not when both widget tests passed.
    with pytest.raises(gate.Stop) as stop:
        gate.decide('windows.yml', RELEASE, True, [run(7, TESTED, 'failure')], lambda s: True, lambda r: windows_jobs(job(BOARD), job(PALETTE)), lambda since: [], lambda: [everything])
    assert 'red without a job' in str(stop.value)
    # The job that only names the package is no test: it may fail on a download and be started again.
    jobs = [j for j in windows_jobs(job(BOARD), job(PALETTE)) if j['name'] != 'store-package'] + [job('store-package', 'failure'), job('store-package', attempt=2)]
    assert 'The tests passed' in windows(jobs)


def test_a_later_failure_of_the_widget_tests_alone_counts():
    """windows-widgets.yml by itself tests the package of the last green run of windows.yml."""
    good = windows_jobs(job(BOARD), job(PALETTE))
    text, failed = windows_asks(good, alone=[(run(9, TESTED), [job('board'), job('palette', 'failure')])])
    assert failed == [('Command Palette', 'did not pass', 'https://github.example/runs/9')]
    assert 'The tests passed' in windows(good, alone=[(run(9, TESTED), [job('board'), job('palette')])])
    # A later pass does not make a failure good.
    assert windows_asks(windows_jobs(job(BOARD, 'failure'), job(PALETTE)), alone=[(run(9, TESTED), [job('board'), job('palette')])])
    assert gate.first_end([job('a'), job('b', attempt=2)]) == job('a')['completed_at']


def test_the_maintainers_yes_lets_out_one_commit_and_no_other():
    bad = windows_jobs(job(BOARD, 'failure'), job(PALETTE))
    said = windows(bad, entries=[YES])
    assert 'The maintainer said yes to this commit' in said and YES['answer'] in said and 'Widgets board did not pass' in said
    # Not for another commit, also one with the same app; not for another run, another test, or a shortened commit.
    windows_asks(bad, entries=[YES | {'commit': TESTED}])
    windows_asks(bad, entries=[YES | {'commit': RELEASE[:9]}])
    windows_asks(bad, entries=[YES | {'failed': {'Widgets board': {'https://github.example/runs/5': 'did not pass'}}}])
    windows_asks(bad, entries=[YES | {'failed': {'Command Palette': {'https://github.example/runs/7': 'did not pass'}}}])
    windows_asks(windows_jobs(job(BOARD, 'failure'), job(PALETTE, 'failure')), entries=[YES])
    windows_asks(bad, entries=[YES], alone=[(run(9, TESTED), [job('board', 'failure')])])
    # Said yes to a test that had no machine: not to its failure once it was queued again, nor the other way round.
    unrun = YES | {'failed': {'Widgets board': {'https://github.example/runs/7': 'did not run to its end'}}}
    assert 'The maintainer said yes' in windows(windows_jobs(no_mac(BOARD), job(PALETTE)), entries=[unrun])
    windows_asks(windows_jobs(no_mac(BOARD), job(PALETTE), job(BOARD, 'failure', attempt=2)), entries=[unrun])
    windows_asks(windows_jobs(no_mac(BOARD), job(PALETTE)), entries=[YES])


def test_the_widget_films_captions_stop_nothing():
    """`widgets-board / captions` fails with "No job made films" when neither widget test had a machine."""
    name = 'widgets-board / captions'
    others = [j for j in windows_jobs() if j['name'] != name]
    again = [*others, no_mac(BOARD), no_mac(PALETTE), job(name, 'failure'), job(BOARD, attempt=2), job(PALETTE, attempt=2), job(name, attempt=2)]
    assert 'The tests passed' in windows(again)
    # GitHub ended that run as cancelled: the two tests are asked about, and the captions are not named.
    text, failed = windows_asks([*others, no_mac(BOARD), no_mac(PALETTE), job(name, 'failure')], 'cancelled')
    assert [f[:2] for f in failed] == [('Widgets board', 'did not run to its end'), ('Command Palette', 'did not run to its end')] and 'captions' not in text
    # It does not stand in for a test either, and the captions of the app's own films still count.
    windows_asks([*others, job(BOARD, 'failure'), job(PALETTE), job(name)])
    with pytest.raises(gate.Stop) as stop:
        windows(windows_jobs(job(BOARD), job(PALETTE), job('captions', 'failure'), job('captions', attempt=2)))
    assert 'A failed test was run again' in str(stop.value)


@pytest.fixture
def github(monkeypatch, tmp_path):
    """GitHub's answers for windows.yml; `state` is changed by the test."""
    state = {'jobs': windows_jobs(job(BOARD, 'failure'), job(PALETTE)), 'yes': [], 'issues': [], 'posted': [], 'attempt': 1, 'conclusion': 'success', 'alone': []}
    monkeypatch.setenv('GITHUB_REPOSITORY', 'someone/something')
    monkeypatch.setenv('GITHUB_SHA', RELEASE)
    for name in ('GITHUB_OUTPUT', 'GITHUB_STEP_SUMMARY'):
        monkeypatch.setenv(name, str(tmp_path / name))

    def gh(*args):
        path = next(a for a in args if a.startswith('repos/'))
        if '/compare/' in path:
            return 'ahead\n'
        if '/contents/' in path:
            assert path.endswith('/contents/qa/windows-released-anyway.json?ref=master')
            if state['yes'] is None:
                raise gate.subprocess.CalledProcessError(1, 'gh')
            return json.dumps(state['yes'])
        if '/issues' in path:
            if 'POST' not in args:
                assert 'labels=question' in path and 'state=open' in path
                return json.dumps(state['issues'])
            fields = dict(a.split('=', 1) for a in args if '=' in a)
            assert fields['labels[]'] == 'question'
            state['posted'].append(fields)
            state['issues'].append({'title': fields['title'], 'body': fields['body'], 'html_url': 'https://github.example/issues/1'})
            return json.dumps(state['issues'][-1])
        if '/jobs?' in path:
            return ''.join(json.dumps(j) + '\n' for j in ([job('board', 'failure')] if '/runs/9/' in path else state['jobs']))
        if path.endswith('windows-widgets.yml/runs'):
            return json.dumps({'workflow_runs': state['alone']})
        if path.endswith('windows.yml/runs'):
            return json.dumps({'workflow_runs': [run(7, RELEASE, state['conclusion'])]})
        assert path == 'repos/someone/something/actions/runs/7', path
        return json.dumps(run(7, RELEASE, status='in_progress') | {'run_attempt': state['attempt']})
    monkeypatch.setattr(gate, 'gh', gh)
    monkeypatch.setattr(gate, 'differing', lambda a, b, root=None: [])
    state['output'], state['summary'] = tmp_path / 'GITHUB_OUTPUT', tmp_path / 'GITHUB_STEP_SUMMARY'
    return state


def test_a_stopped_windows_release_asks_the_maintainer_once(github, capsys):
    release = ['windows.yml', '--ask', 'windows-v6.0.1']
    assert gate.main(['windows.yml']) == 1 and github['posted'] == []
    assert gate.main(release) == 1
    out = capsys.readouterr().out
    assert 'Widgets board did not pass' in out and 'The maintainer is asked: https://github.example/issues/1' in out
    question = github['posted'][0]
    assert 'windows-v6.0.1' in question['title'] and RELEASE in question['body'] and '**Widgets board** did not pass: https://github.example/runs/7' in question['body']
    # Started again without an answer: still stopped, and not asked a second time.
    assert gate.main(release) == 1 and len(github['posted']) == 1
    github['yes'] = [YES]
    assert gate.main(release) == 0 and len(github['posted']) == 1
    # Answers that cannot be read are no yes.
    github['yes'] = None
    capsys.readouterr()
    assert gate.main(release) == 1 and 'could not be read' in capsys.readouterr().out
    github['yes'] = [YES]
    # A build that failed is no question: it is fixed.
    github['jobs'][0], github['conclusion'] = job('build', 'failure'), 'failure'
    assert gate.main(release) == 1 and len(github['posted']) == 1


def test_a_run_of_later_date_by_itself_is_found(github):
    github['jobs'] = windows_jobs(job(BOARD), job(PALETTE))
    github['alone'] = [run(9, RELEASE) | {'created_at': '2026-12-25T21:57:00Z'}]  # the run of windows.yml went on until 21:58
    assert gate.main(['windows.yml']) == 0
    github['alone'][0]['created_at'] = '2026-12-25T22:10:00Z'
    assert gate.main(['windows.yml']) == 1


def test_the_package_gets_the_stores_name_only_when_the_widget_tests_passed(github, capsys):
    mark = ['windows.yml', '--store-package', '7']
    # A failure: no such name, a warning and the summary say what failed, nobody is asked, and the run stays green.
    assert gate.main(mark) == 0
    assert github['output'].read_text() == 'checked=false\n' and github['posted'] == []
    out = capsys.readouterr().out
    assert out.startswith('::warning title=') and 'Widgets board did not pass' in out
    assert 'NOT FOR THE STORE' in github['summary'].read_text() and 'Widgets board did not pass' in github['summary'].read_text()
    # After the maintainer's yes the job is started again.
    github['yes'], github['attempt'] = [YES], 2
    assert gate.main(mark) == 0 and github['output'].read_text().endswith('checked=true\n')
    assert YES['answer'] in github['summary'].read_text()
    github['yes'], github['attempt'], github['jobs'] = [], 1, windows_jobs(job(BOARD), job(PALETTE))
    assert gate.main(mark) == 0 and github['output'].read_text() == 'checked=false\nchecked=true\nchecked=true\n'
    # Still running as far as GitHub says: not passed.
    github['jobs'] = windows_jobs(job(BOARD, None), job(PALETTE))
    assert gate.main(mark) == 0 and github['output'].read_text().endswith('checked=false\n')


def test_a_run_with_a_failed_test_that_was_run_again_has_no_package_for_the_store(github):
    mark = ['windows.yml', '--store-package', '7']
    github['attempt'] = 2
    github['yes'] = [YES | {'failed': {t: {'https://github.example/runs/7': 'did not pass'} for t in gate.BESIDE['windows.yml'].values()}}]
    rest = [job(BOARD), job(PALETTE), job('cli-films'), job('captions')]
    # The UI tests failed and passed the second time: every job this one waits for says success, and no yes helps.
    for first in ('failure', 'timed_out', 'cancelled'):
        github['summary'].unlink(missing_ok=True)
        github['jobs'] = [job('build', first), job('build', attempt=2), *rest]
        assert gate.main(mark) == 0 and github['output'].read_text().endswith('checked=false\n'), first
        said = github['summary'].read_text()
        assert 'NOT FOR THE STORE. A failed test was run again' in said and 'build ran, did not pass' in said and github['posted'] == []
    # No machine the first time, or only listed once more: nothing that failed was tried again.
    for build in ([no_mac('build'), job('build', attempt=2)], [job('build'), job('build', attempt=2, began=1)]):
        github['jobs'] = [*build, *rest, job('store-package'), job('store-package', None, attempt=2)]
        assert gate.main(mark) == 0 and github['output'].read_text().endswith('checked=true\n')
    # The other job that is still going, and has no result yet, is no failure.
    github['jobs'] = [job('build'), *rest, job('release', None), job('store-package', None)]
    assert gate.main(mark) == 0 and github['output'].read_text().endswith('checked=true\n')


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
