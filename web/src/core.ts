// The Rust core (gahshomar-core), compiled to WebAssembly. Every date calculation, the
// event store, occasions, Persian month names and the .ics export come from here; the
// React side only lays things out. Dates cross the boundary as ISO strings "YYYY-MM-DD".
import init, * as core from 'gahshomar-wasm';
import wasmUrl from 'gahshomar-wasm/gahshomar_wasm_bg.wasm?url';

export { core };
export type {
  CalendarKind as Cal, Day, EventBook, EventKind, EventProblem, Filter, Item, Lang, ListId, Month, MonthGrid, MonthNames, Weekday, YearlyEvent,
} from 'gahshomar-wasm';

export async function initCore(): Promise<void> {
  await init({ module_or_path: wasmUrl });
}
