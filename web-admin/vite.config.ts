import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  server: {
    port: 3000,
    host: true,
    proxy: {
      '/api': {
        target: 'http://192.168.100.33:8080',
        changeOrigin: true,
        configure: (proxy) => {
          proxy.on('error', () => {
            // Silently handle connection error when Go backend is not running
          });
        },
      },
      '/health': {
        target: 'http://192.168.100.33:8080',
        changeOrigin: true,
        configure: (proxy) => {
          proxy.on('error', () => {
            // Silently handle connection error when Go backend is not running
          });
        },
      },
    },
  },
});
