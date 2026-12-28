import { createReadStream, existsSync, statSync } from 'node:fs';
import { extname, resolve } from 'node:path';
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

const MIME = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.webp': 'image/webp',
  '.json': 'application/json',
  '.js': 'text/javascript',
  '.css': 'text/css',
  '.html': 'text/html',
};

function serveFrontendStatic() {
  const frontendRoot = resolve(__dirname, '..', 'frontend');
  const serve = (req, res, next) => {
    const rawUrl = (req.url || '/').split('?')[0];
    if (
      !rawUrl.startsWith('/assets/logo/') &&
      !rawUrl.startsWith('/assets/images/') &&
      rawUrl !== '/manifest.json'
    ) {
      return next();
    }
    const candidate = resolve(frontendRoot, '.' + rawUrl);
    if (!candidate.startsWith(frontendRoot) || !existsSync(candidate) || !statSync(candidate).isFile()) {
      return next();
    }
    res.setHeader('Content-Type', MIME[extname(candidate).toLowerCase()] || 'application/octet-stream');
    createReadStream(candidate).pipe(res);
  };
  return {
    name: 'rentiq-serve-frontend-static',
    configureServer(server) {
      server.middlewares.use(serve);
    },
    configurePreviewServer(server) {
      server.middlewares.use(serve);
    },
  };
}

export default defineConfig({
  plugins: [react(), serveFrontendStatic()],
  base: '/',
  publicDir: false,
  build: {
    outDir: 'dist',
    assetsDir: 'assets/login',
    emptyOutDir: true,
    sourcemap: false,
    rollupOptions: {
      output: {
        manualChunks: {
          three: ['three'],
          r3f: ['@react-three/fiber', '@react-three/drei'],
          motion: ['framer-motion'],
        },
      },
    },
  },
  server: {
    port: 5173,
    open: false,
  },
});
