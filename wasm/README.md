# gahshomar-wasm

WebAssembly bindings of [`gahshomar-core`](../core) for the gahshomar.org web app. Licence: MIT.

```sh
wasm-pack build wasm --target web --profile wasm-release  # writes wasm/pkg (JS, .wasm, .d.ts)
node wasm/tests/smoke.mjs                     # smoke test of the built package
```

- Dates cross the boundary as ISO strings (`"2026-12-18"`), never JS `Date`.
- Every date is inside the core's range, 1 Farvardin 1178 (`1799-03-21`) to the last day of
  3000 (`3622-03-20`). A function given or asked for a day outside it throws `outOfRange`:
  `fromYmd`, `addDays` past either end, and `makeMonth`, `nextMonth` or `prevMonth` past
  the last month page (see "Rules worth knowing" in [`../core`](../core/README.md)).
- Errors are thrown as `Error` with a stable code as the message: `invalidDate`,
  `outOfRange`, `badIsoDate`, `badJson`, `notABackup`, `badEvent` (a malformed
  event in stored JSON or a backup: nothing is read or added). Event validation returns an
  `EventProblem` code (or `undefined`) instead of throwing.
- TypeScript types for every data object are generated into `pkg/gahshomar_wasm.d.ts`.

```ts
import init, { EventBook, todayLocal, monthOf } from 'gahshomar-wasm';
await init();
const today = todayLocal();
const book = EventBook.fromJson(localStorage.getItem('gahshomar.events') ?? '[]');
const grid = book.monthGrid(monthOf('persian', today), 'saturday', today, { occasions: true });
```
