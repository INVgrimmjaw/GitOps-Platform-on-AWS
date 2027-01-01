import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  plugins: [react()],
  // The version is fixed at build time. Nothing here depends on the environment, so the same image
  // can move from dev to prod without a rebuild.
  define: { __WEB_VERSION__: JSON.stringify(process.env['APP_VERSION'] ?? '0.0.0-dev') },
  server: { proxy: { '/api': 'http://localhost:8080' } },
  test: { environment: 'jsdom', setupFiles: ['test/setup.ts'], include: ['test/**/*.test.tsx'] },
});
