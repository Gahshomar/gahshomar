import { defineConfig, devices } from '@playwright/test';

// End-to-end tests on a desktop and a phone: against the production build (vite preview),
// or against a deployed site when E2E_BASE_URL is set (e.g. https://gahshomar.github.io/).
const live = process.env.E2E_BASE_URL;
export default defineConfig({
  testDir: 'e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: 0,
  // GitHub's runners have 4 cores; Playwright's default (half of them) leaves two idle.
  workers: process.env.CI ? '100%' : undefined,
  reporter: process.env.CI ? [['list'], ['html', { open: 'never' }]] : 'list',
  use: {
    // Another browser binary, for machines that wrap Playwright's own (TESTING.md).
    launchOptions: process.env.CHROMIUM_BIN ? { executablePath: process.env.CHROMIUM_BIN } : {},
    baseURL: live || 'http://localhost:4173',
    trace: 'off',
  },
  projects: [
    { name: 'desktop', use: { ...devices['Desktop Chrome'] } },
    { name: 'phone', use: { ...devices['Pixel 7'] } },
  ],
  webServer: live ? undefined : [
    { command: 'npm run preview -- --port 4173 --strictPort', port: 4173, reuseExistingServer: !process.env.CI },
    // The website with this build of the app under /app/, as gahshomar.org has it, for e2e/site.spec.ts.
    // It is asked to end (not killed, which is the default), so that it removes its copy of the site.
    { command: 'python3 ../site/tools/preview.py 4174', port: 4174, reuseExistingServer: !process.env.CI, gracefulShutdown: { signal: 'SIGTERM', timeout: 2000 } },
  ],
});
