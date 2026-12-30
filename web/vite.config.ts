/// <reference types="vitest/config" />
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Static site: everything runs in the browser, no server. Served from gahshomar.org/app/ (relative paths, so any folder works).
export default defineConfig({
  plugins: [react()],
  base: './',
  build: {
    target: 'es2022',
    rolldownOptions: {
      // The app, and beside it the part of the core that the website's front page loads
      // (src/site.ts). The website finds that file by its name, so it has a fixed one with no
      // hash: app/site-core.js on gahshomar.org. What both share (the core) is a file of its own.
      input: { index: 'index.html', 'site-core': 'src/site.ts' },
      // The page calls what site.ts exports; without this an app build drops an entry's exports.
      preserveEntrySignatures: 'exports-only',
      output: { entryFileNames: (chunk) => (chunk.name === 'site-core' ? 'site-core.js' : 'assets/[name]-[hash].js') },
    },
  },
  server: { fs: { allow: ['..'] } },
  test: { include: ['test/**/*.test.ts'] },
});
