import { cpSync, existsSync, mkdirSync, rmSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const rootDir = resolve(__dirname, '..');
const distDir = resolve(rootDir, 'dist');
const distAssetsDir = resolve(distDir, 'assets', 'login');
const distIndex = resolve(distDir, 'index.html');

const frontendDir = resolve(rootDir, '..', 'frontend');
const targetAssetsDir = resolve(frontendDir, 'assets', 'login');
const targetIndex = resolve(frontendDir, 'index.html');

if (!existsSync(distIndex)) {
  console.error('Missing build output:', distIndex);
  process.exit(1);
}

// Replace only the compiled login bundles; leave pages/, js/, css/, assets/logo/, and assets/images/ untouched.
if (existsSync(targetAssetsDir)) {
  rmSync(targetAssetsDir, { recursive: true, force: true });
}
mkdirSync(targetAssetsDir, { recursive: true });

if (existsSync(distAssetsDir)) {
  cpSync(distAssetsDir, targetAssetsDir, { recursive: true });
}

cpSync(distIndex, targetIndex);
console.log('Synced login build to:', targetIndex, 'and', targetAssetsDir);
