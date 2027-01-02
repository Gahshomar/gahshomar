// The new day on the computer's own clock (real-clock.ts). It has a file name that `npm run e2e` does not
// take: it sets the clock of the whole computer, so nothing may run beside it, and only CI runs it, last.
import { defineConfig } from '@playwright/test';
import base from '../playwright.config';

const servers = [base.webServer ?? []].flat();
export default defineConfig({
  testMatch: 'real-clock.ts',
  forbidOnly: true,
  retries: 0,
  workers: 1,
  reporter: 'list',
  // A minute until midnight, half a minute until the last timer after it, and the start.
  timeout: 150_000,
  // The commands are written for web/.
  webServer: servers.map((s) => ({ ...s, cwd: '..' })),
});
