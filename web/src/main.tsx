import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import '@fontsource-variable/inter';
import '@fontsource-variable/vazirmatn';
import './styles.css';
import { initCore } from './core';
import { App } from './App';

initCore().then(() => {
  createRoot(document.getElementById('root')!).render(<StrictMode><App /></StrictMode>);
});

// Offline: the worker the build writes (vite.config.ts) keeps the app's files, so it opens without
// a connection. Beside the page, so its scope is the app's own folder (/app/ on gahshomar.org).
// After the page has loaded, so the first visit is not slowed down. Not in `npm run dev`.
if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  addEventListener('load', () => { navigator.serviceWorker.register('./sw.js').catch(() => { /* no worker: the app works as before, online */ }); });
}
