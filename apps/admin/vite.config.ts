import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';
export default defineConfig({
  plugins: [react()],
  build: { rollupOptions: { input: { admin: 'index.html', apoyar: 'apoyar/index.html' } } },
  test: { environment: 'jsdom', setupFiles: ['./src/test-setup.ts'] },
});
