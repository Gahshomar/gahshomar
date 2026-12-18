// The tour spec (also in TOUR.md): one control or idea per step, and each step spotlights exactly
// the element its text is about. The text for each id is in i18n.ts (`tour`).
export const TOUR = [
  { id: 'calendar', target: '#calSeg' },
  { id: 'today', target: '#todayBtn' },
  { id: 'month', target: '#monthNav' },
  { id: 'grid', target: '#grid' },
  { id: 'day', target: '#big' },
  { id: 'other', target: '#altDate' },
  { id: 'events', target: '#evList' },
  { id: 'new', target: '#newBtn' },
  { id: 'export', target: '#expBtn' },
  { id: 'pin', target: '#pinBtn' },
  { id: 'pins', target: '#pins' },
  { id: 'settings', target: '#menuBtn' },
] as const;
export type TourStep = (typeof TOUR)[number]['id'];
