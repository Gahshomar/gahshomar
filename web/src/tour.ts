// The first-run guided tour: a few popovers that point at the parts of the app.
// Shown once on a first visit; Settings can show it again. Uses driver.js (MIT).
import { driver, type DriveStep } from 'driver.js';
import 'driver.js/dist/driver.css';
import type { Strings } from './i18n';
import { NARROW } from './layout';
import { stepsFor, targetOf } from './tourSpec';

const KEY = 'gahshomar.webapp.tour';

export function tourSeen(): boolean {
  try { return localStorage.getItem(KEY) === 'done'; } catch { return true; }
}

let running = false;

export function startTour(t: Strings, num: (n: number) => string) {
  if (running) return;
  running = true;
  const narrow = matchMedia(NARROW).matches;
  const steps: DriveStep[] = stepsFor(narrow).map((s) => ({
    element: targetOf(s, narrow)!,
    popover: { title: t.tour[s.id][0], description: t.tour[s.id][1] },
    // On phones the other calendar's date sits right under the day's own: a tight ring keeps off it.
    onHighlightStarted: () => d.setConfig({ ...d.getConfig(), stagePadding: narrow && s.id === 'other' ? 3 : 6 }),
    // Wide windows put Today between the arrows: while the arrows are explained, Today steps back
    // so the step shows only what its text names.
    onHighlighted: () => document.body.classList.toggle('tourArrows', s.id === 'arrows'),
  }));
  const d = driver({
    steps,
    showProgress: true,
    progressText: '{{current}} / {{total}}',
    nextBtnText: t.tourNext,
    prevBtnText: t.tourPrev,
    doneBtnText: t.tourDone,
    popoverClass: 'gs-tour',
    // No sliding highlight for people who asked their system for less motion.
    animate: !matchMedia('(prefers-reduced-motion: reduce)').matches,
    stagePadding: 6,
    stageRadius: 10,
    overlayOpacity: 0.55,
    onPopoverRender: (pop, { state }) => {
      // Progress in the language's own digits.
      pop.progress.textContent = num((state.activeIndex ?? 0) + 1) + ' / ' + num(steps.length);
      pop.closeButton.setAttribute('aria-label', t.tourSkip);
      pop.closeButton.title = t.tourSkip;
    },
    onDestroyed: () => { running = false; document.body.classList.remove('tourArrows'); try { localStorage.setItem(KEY, 'done'); } catch { /* blocked */ } },
  });
  d.drive();
}
