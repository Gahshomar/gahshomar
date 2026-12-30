""".github/scripts/requeue.py: which finished runs get their jobs queued again. The jobs below are
shaped like GitHub's own answers for master runs of ios.yml on 2026-12-25 and 26.

The jobs have the names that ios.yml gives them since 2026-12-30: the phone's tests in two jobs on each
iOS (`ui` and `ui-system`, `newest (iphone)` and `newest (iphone-system)`), no job that builds for the
ones on the newest iOS, and one `videos` job for each job's recordings.
"""
import importlib.util
import pathlib

spec = importlib.util.spec_from_file_location(
    'requeue', pathlib.Path(__file__).parent.parent / '.github/scripts/requeue.py')
requeue = importlib.util.module_from_spec(spec)
spec.loader.exec_module(requeue)

NO_MAC = 'The job was not acquired by Runner of type hosted even after multiple attempts'
STEPS = [{'name': 'Set up job'}]
VIDEOS = ['ui', 'ui-system', 'ipad', 'small', 'watch', 'newest-iphone', 'newest-iphone-system', 'newest-ipad']


def ok(name):
    return {'name': name, 'conclusion': 'success', 'runner_id': 1000005921, 'steps': STEPS}


def no_mac(name):
    return {'name': name, 'conclusion': 'cancelled', 'runner_id': 0, 'steps': [], 'notes': [NO_MAC]}


def test_jobs_without_a_machine_are_queued_again():
    # Run 51920699566: every test passed, the two jobs on the newest iOS waited 49 minutes for a Mac.
    # A `videos` job whose recordings did not come passes without clips, so it does not stand in the way.
    jobs = [ok('ui'), ok('ui-system'), ok('ipad'), ok('layout'), ok('small'), ok('watch'),
            no_mac('newest (iphone)'), no_mac('newest (iphone-system)'), ok('newest (ipad)'), ok('website-shots'),
            *[ok(f'videos ({r})') for r in VIDEOS], ok('ios-videos')]
    again, why = requeue.decide(1, jobs, newer=False)
    assert again
    assert 'newest (iphone), newest (iphone-system)' in why


def test_jobs_that_wait_for_a_lost_one_do_not_stand_in_the_way():
    # No Mac for `ui-system`: GitHub then skips what waits for all of those jobs, the pictures and the clips.
    skipped = [{'name': name, 'conclusion': 'skipped', 'runner_id': 0, 'steps': []}
               for name in ['website-shots', *[f'videos ({r})' for r in VIDEOS], 'ios-videos']]
    jobs = [ok('ui'), no_mac('ui-system'), ok('newest (iphone)'), *skipped]
    again, why = requeue.decide(1, jobs, newer=False)
    assert again and 'No machine for ui-system (' in why


def test_the_names_here_are_the_jobs_of_the_workflow():
    import yaml
    jobs = yaml.safe_load((pathlib.Path(__file__).parent.parent / '.github/workflows/ios.yml').read_text(encoding='utf-8'))['jobs']
    assert sorted(jobs) == ['ios', 'ios-videos', 'newest', 'videos', 'website-shots']
    assert jobs['ios']['name'] == '${{ matrix.suite }}' and 'ui-system' in jobs['ios']['strategy']['matrix']['suite']
    assert jobs['newest']['name'] == 'newest (${{ matrix.device }})'
    assert [leg['device'] for leg in jobs['newest']['strategy']['matrix']['include']] == ['iphone', 'iphone-system', 'ipad']
    assert jobs['videos']['name'] == 'videos (${{ matrix.recordings }})'
    assert jobs['videos']['strategy']['matrix']['recordings'] == VIDEOS


def test_a_failed_test_is_never_run_again():
    # Run 51918793053: no Mac for ui and small, and a test failed on the newest iOS.
    failed = {'name': 'newest (iphone)', 'conclusion': 'failure', 'runner_id': 1000005940, 'steps': STEPS}
    again, why = requeue.decide(1, [no_mac('ui'), no_mac('small'), ok('watch'), failed], newer=False)
    assert not again
    assert 'newest (iphone) ran and did not pass' in why


def test_a_green_run_and_a_run_with_only_failures_are_left_alone():
    assert not requeue.decide(1, [ok('ui'), ok('watch')], newer=False)[0]
    failed = {'name': 'ui', 'conclusion': 'failure', 'runner_id': 7, 'steps': STEPS}
    assert not requeue.decide(1, [failed, ok('watch')], newer=False)[0]


def test_a_job_stopped_by_a_person_or_by_its_time_limit_is_not_queued_again():
    # Cancelled while it waited: no machine either, but GitHub's note names the person.
    by_hand = {'name': 'ui', 'conclusion': 'cancelled', 'runner_id': 0, 'steps': [],
               'notes': ['The run was canceled by @someone.']}
    assert not requeue.decide(1, [by_hand, ok('watch')], newer=False)[0]
    # Run 51667307098: ui ran into its hour.
    late = {'name': 'ui', 'conclusion': 'cancelled', 'runner_id': 7, 'steps': STEPS,
            'notes': ['The job has exceeded the maximum execution time of 1h0m0s']}
    assert not requeue.decide(1, [late, no_mac('small')], newer=False)[0]
    # No note at all: not known to be GitHub's doing.
    silent = {'name': 'ui', 'conclusion': 'cancelled', 'runner_id': 0, 'steps': []}
    assert not requeue.decide(1, [silent], newer=False)[0]


def test_not_when_a_newer_commit_is_being_tested():
    assert not requeue.decide(1, [ok('ui'), no_mac('small')], newer=True)[0]


def test_it_gives_up():
    jobs = [ok('ui'), no_mac('small')]
    assert requeue.decide(requeue.ATTEMPTS - 1, jobs, newer=False)[0]
    assert not requeue.decide(requeue.ATTEMPTS, jobs, newer=False)[0]
