import { defineConfig, Plugin } from 'vite';
import path from 'node:path';
import electron from 'vite-plugin-electron/simple';
import react from '@vitejs/plugin-react';

function optionalPeerDepsMock(): Plugin {
  return {
    name: 'optional-peer-deps-mock',
    resolveId(id) {
      if (id === 'bufferutil' || id === 'utf-8-validate') {
        return '\0virtual:' + id;
      }
      return null;
    },
    load(id) {
      if (id === '\0virtual:bufferutil' || id === '\0virtual:utf-8-validate') {
        return 'export default undefined; export const mask = undefined; export const unmask = undefined; export const isValidUTF8 = undefined;';
      }
      return null;
    },
  };
}

export default defineConfig({
  plugins: [
    react(),
    optionalPeerDepsMock(),
    electron({
      main: {
        entry: 'src/main/index.ts',
        vite: {
          plugins: [optionalPeerDepsMock()],
          build: {
            rollupOptions: {
              external: ['koffi'],
            },
          },
        },
      },
      preload: {
        input: path.join(__dirname, 'src/preload/index.ts'),
        vite: {
          build: {
            rollupOptions: {
              output: {
                format: 'cjs',
                entryFileNames: 'preload.cjs',
              },
            },
          },
        },
      },
      renderer: {},
    }),
  ],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, 'src'),
    },
  },
});
