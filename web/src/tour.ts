// The first-run guided tour: a few popovers that point at the parts of the app.
// Shown once on a first visit; Settings can show it again. Uses driver.js (MIT).
import { driver, type DriveStep } from 'driver.js';
import 'driver.js/dist/driver.css';
import type { Strings } from './i18n';

const KEY = 'gahshomar.webapp.tour';
// Each step points at an element; the order follows the page from top to bottom.
const TARGETS = ['#calSeg', '#grid', '#evList', '#newBtn', '#expBtn', '#pinBtn', '#pins', '#menuBtn'];

export function tourSeen(): boolean {
  try { return localStorage.getItem(KEY) === 'done'; } catch { return true; }
}

let running = false;

export function startTour(t: Strings, num: (n: number) => string) {
  if (running) return;
  running = true;
  const steps: DriveStep[] = TARGETS.map((element, i) => ({
    element,
    popover: { title: t.tour[i][0], description: t.tour[i][1] },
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
    onDestroyed: () => { running = false; try { localStorage.setItem(KEY, 'done'); } catch { /* blocked */ } },
  });
  d.drive();
}
