// The tour spec: one control or idea per step, and each step spotlights exactly
// the element its text is about. The text for each id is in i18n.ts (`tour`).
export const TOUR = [
  { id: 'calendar', target: '#calSeg' },
  { id: 'today', target: '#todayBtn' },
  { id: 'month', target: '#mNav' },
  { id: 'arrows', target: '#arrows' },
  { id: 'grid', target: '#grid' },
  // On phones the grid itself shows the picked day; the line under it names the other calendar.
  { id: 'day', target: '#big', phone: null },
  { id: 'other', target: '#altDate' },
  { id: 'events', target: '#evList' },
  { id: 'new', target: '#newBtn' },
  { id: 'export', target: '#expBtn' },
  { id: 'pin', target: '#pinBtn' },
  // On phones the pinned dates are their own view: the step points at its tab.
  { id: 'pins', target: '#pins', phone: '#pinsTab' },
  { id: 'settings', target: '#menuBtn' },
] as const;

/** The element a step spotlights, in the wide or the phone layout. */
export const targetOf = (s: (typeof TOUR)[number], narrow: boolean): string | null => (narrow && 'phone' in s ? s.phone : s.target);
/** The steps shown in the wide or the phone layout. */
export const stepsFor = (narrow: boolean) => TOUR.filter((s) => targetOf(s, narrow) !== null);
export type TourStep = (typeof TOUR)[number]['id'];
