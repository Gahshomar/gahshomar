/// <reference types="vitest/config" />
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { VitePWA } from 'vite-plugin-pwa';

// Static site: everything runs in the browser, no server. Served from gahshomar.org/app/ (relative paths, so any folder works).
export default defineConfig({
  plugins: [
    react(),
    // Offline: the build writes a Workbox service worker (sw.js) that keeps every file the app
    // starts with, so after one visit it opens without a connection. src/main.tsx registers it.
    VitePWA({
      // public/manifest.webmanifest is the manifest; the plugin writes none and adds no script.
      manifest: false,
      injectRegister: null,
      workbox: {
        globPatterns: ['**/*.{html,js,css,wasm,woff2,png,svg,ico,webmanifest}'],
        // For the website's front page, which this worker does not serve (it is outside the app's folder).
        globIgnores: ['site-core.js'],
        // A new deploy takes over as soon as it is downloaded and drops the old files, so the
        // next opening shows it. A page that is open is left as it is: nothing reloads it.
        skipWaiting: true,
        clientsClaim: true,
        cleanupOutdatedCaches: true,
        // Any address in the app's folder opens the app (also with ?… after it). The worker's
        // scope is that folder, so the website's other pages never come here.
        navigateFallback: 'index.html',
      },
    }),
  ],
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
