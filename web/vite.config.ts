/// <reference types="vitest/config" />
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Static site: everything runs in the browser, no server. Served from gahshomar.org/app/ (relative paths, so any folder works).
export default defineConfig({
  plugins: [react()],
  base: './',
  build: { target: 'es2022' },
  server: { fs: { allow: ['..'] } },
  test: { include: ['test/**/*.test.ts'] },
});
