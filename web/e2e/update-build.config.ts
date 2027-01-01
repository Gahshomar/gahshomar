// The app's own build (../vite.config.ts) with one line added to its start: a mark the update
// test in offline.spec.ts reads to tell two builds apart. The line changes the script, so its
// file gets another name, as after a real change of the app. Nothing under src/ knows of it.
import { mergeConfig, type Plugin } from 'vite';
import base from '../vite.config';

const mark: Plugin = {
  name: 'e2e-build-mark',
  enforce: 'pre',
  transform(code, id) {
    if (id.endsWith('/src/main.tsx')) return code + `\nglobalThis.__e2eBuild = ${JSON.stringify(process.env.E2E_BUILD_MARK ?? '')};\n`;
  },
};

export default mergeConfig(base, { plugins: [mark] });
