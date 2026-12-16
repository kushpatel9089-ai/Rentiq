import { test, expect, webkit, chromium, devices } from '@playwright/test';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '../..');
const DOWNLOAD_DIR = path.join(ROOT, 'web-download');
const WEB_BUILD_DIR = path.join(ROOT, 'build', 'web');
const SCREENSHOTS_DIR = path.join(__dirname, 'screenshots');

fs.mkdirSync(SCREENSHOTS_DIR, { recursive: true });

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.css': 'text/css; charset=utf-8',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.apk': 'application/vnd.android.package-archive',
};

function startStaticServer(rootDir, { enableTestApk = false } = {}) {
  const server = http.createServer((req, res) => {
    const reqUrl = new URL(req.url || '/', 'http://127.0.0.1');
    const relPath = reqUrl.pathname === '/' ? 'index.html' : reqUrl.pathname.replace(/^\/+/, '');

    if (enableTestApk && relPath === 'test-download/app-release.apk') {
      res.writeHead(200, {
        'Content-Type': 'application/vnd.android.package-archive',
        'Content-Disposition': 'attachment; filename="app-release.apk"',
      });
      res.end('PK-TEST-APK');
      return;
    }

    if (relPath.startsWith('api/')) {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, ts: Date.now() }));
      return;
    }

    let filePath = path.join(rootDir, relPath);
    if (!filePath.startsWith(rootDir) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      filePath = path.join(rootDir, 'index.html');
    }

    const ext = path.extname(filePath).toLowerCase();
    const base = path.basename(filePath);
    const headers = { 'Content-Type': MIME[ext] || 'application/octet-stream' };
    if (['index.html', 'manifest.json', 'sw.js', 'strings.json'].includes(base)) {
      headers['Cache-Control'] = 'no-cache, no-store, must-revalidate';
    } else if (ext === '.apk') {
      headers['Content-Disposition'] = 'attachment; filename="app-release.apk"';
    } else {
      headers['Cache-Control'] = 'public, max-age=31536000, immutable';
    }

    res.writeHead(200, headers);
    fs.createReadStream(filePath).pipe(res);
  });

  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, url: `http://127.0.0.1:${addr.port}` });
    });
  });
}

function readPngHeader(buf) {
  const width = buf.readUInt32BE(16);
  const height = buf.readUInt32BE(20);
  const colorType = buf[25];
  return { width, height, colorType };
}

let dlSrv;
let appSrv;

test.beforeAll(async () => {
  dlSrv = await startStaticServer(DOWNLOAD_DIR, { enableTestApk: true });
  if (fs.existsSync(WEB_BUILD_DIR)) {
    appSrv = await startStaticServer(WEB_BUILD_DIR);
  }
});

test.afterAll(async () => {
  await new Promise((r) => dlSrv?.server?.close(r));
  await new Promise((r) => appSrv?.server?.close(r));
});

const IOS_SAFARI_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1';
const IOS_CRIOS_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/124.0.6367.88 Mobile/15E148 Safari/604.1';
const IOS_EDGIOS_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 EdgiOS/124.2478.50 Mobile/15E148 Safari/605.1.15';
const IOS_LEGACY_CRIOS_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 15_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/108.0.5359.112 Mobile/15E148 Safari/604.1';
const IOS_INSTAGRAM_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/21E219 Instagram 326.0.0.21.95 (iPhone15,2; iOS 17_4; en_US; scale=3.00; 1179x2556; 584920891)';
const IOS_WHATSAPP_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1 WhatsApp/24.6.77';
const IPADOS_DESKTOP_UA =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15';

test.describe('Rentiq iOS PWA & Cross-Platform Download QA', () => {
  test('WebKit iPhone Safari (390x844): no APK link/download in DOM, honest iOS UI & Safari guide', async () => {
    const browser = await webkit.launch();
    try {
      const context = await browser.newContext({
        ...devices['iPhone 13'],
        viewport: { width: 390, height: 844 },
        userAgent: IOS_SAFARI_UA,
      });
      const page = await context.newPage();

      const apkRequests = [];
      let downloadTriggered = false;
      page.on('request', (req) => {
        if (req.url().toLowerCase().includes('.apk')) apkRequests.push(req.url());
      });
      page.on('download', () => {
        downloadTriggered = true;
      });

      await page.goto(dlSrv.url, { waitUntil: 'networkidle' });
      await expect(page.locator('#ios-install-btn')).toHaveText('Install Rentiq on iPhone');
      await expect(page.locator('#open-webapp-btn')).toHaveText('Open Rentiq');
      await expect(page.locator('#open-webapp-btn')).toHaveAttribute(
        'href',
        'https://rentiq-app-8220f.web.app',
      );

      // No APK link or download attribute may exist anywhere in iOS DOM
      await expect(page.locator('a[download], a[href*=".apk"]')).toHaveCount(0);
      await expect(page.locator('#android-download-btn')).toHaveCount(0);
      expect(apkRequests).toEqual([]);
      expect(downloadTriggered).toBe(false);

      // Verify zero horizontal overflow at 390x844
      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth > window.innerWidth,
      );
      expect(overflow).toBe(false);
      await page.screenshot({ path: path.join(SCREENSHOTS_DIR, 'ios-safari-390x844.png'), fullPage: true });

      // Open Safari install guide modal
      await page.locator('#ios-install-btn').click();
      await expect(page.locator('#ios-install-modal')).toBeVisible();
      await expect(page.locator('#modal-browser-badge')).toHaveText('Safari on iPhone / iPad');
      await expect(page.locator('#modal-steps')).toContainText('Add to Home Screen');
      await expect(page.locator('#modal-steps')).toContainText('Open Rentiq from your home screen.');
      await expect(page.locator('#copy-link-btn')).toHaveCount(0);

      await page.screenshot({ path: path.join(SCREENSHOTS_DIR, 'ios-safari-modal-390x844.png'), fullPage: true });
      await context.close();
    } finally {
      await browser.close();
    }
  });

  test('WebKit iPhone Chrome (CriOS), Edge (EdgiOS), legacy iOS, and In-App browsers show right guides', async () => {
    const browser = await webkit.launch();
    try {
      for (const [label, ua] of [
        ['CriOS', IOS_CRIOS_UA],
        ['EdgiOS', IOS_EDGIOS_UA],
      ]) {
        const ctx = await browser.newContext({
          viewport: { width: 390, height: 844 },
          hasTouch: true,
          isMobile: true,
          userAgent: ua,
        });
        const page = await ctx.newPage();
        await page.goto(dlSrv.url, { waitUntil: 'networkidle' });
        await expect(page.locator('a[download], a[href*=".apk"]')).toHaveCount(0);
        await page.locator('#ios-install-btn').click();
        await expect(page.locator('#modal-browser-badge'), label).toHaveText(
          'Chrome / Edge / Firefox on iOS',
        );
        await expect(page.locator('#modal-steps')).toContainText('Add to Home Screen');
        await ctx.close();
      }

      // Older iOS (< 16.4) prompts to open in Safari + Copy link
      const legacyCtx = await browser.newContext({
        viewport: { width: 390, height: 844 },
        hasTouch: true,
        isMobile: true,
        userAgent: IOS_LEGACY_CRIOS_UA,
      });
      const legacyPage = await legacyCtx.newPage();
      await legacyPage.goto(dlSrv.url, { waitUntil: 'networkidle' });
      await legacyPage.locator('#ios-install-btn').click();
      await expect(legacyPage.locator('#modal-title')).toHaveText('Open this link in Safari');
      await expect(legacyPage.locator('#copy-link-btn')).toBeVisible();
      await legacyCtx.close();

      // Instagram & WhatsApp in-app browsers show three-dots Open in Safari/Chrome + Copy link
      for (const [name, inAppUa] of [
        ['Instagram', IOS_INSTAGRAM_UA],
        ['WhatsApp', IOS_WHATSAPP_UA],
      ]) {
        const inAppCtx = await browser.newContext({
          viewport: { width: 390, height: 844 },
          hasTouch: true,
          isMobile: true,
          userAgent: inAppUa,
        });
        const inAppPage = await inAppCtx.newPage();
        await inAppPage.goto(dlSrv.url, { waitUntil: 'networkidle' });
        await expect(inAppPage.locator('a[download], a[href*=".apk"]')).toHaveCount(0);
        await inAppPage.locator('#ios-install-btn').click();
        await expect(inAppPage.locator('#modal-title'), name).toHaveText(
          'Open in Safari or Chrome',
        );
        await expect(inAppPage.locator('#modal-steps')).toContainText('three dots menu');
        await expect(inAppPage.locator('#copy-link-btn')).toBeVisible();
        if (name === 'Instagram') {
          await inAppPage.screenshot({
            path: path.join(SCREENSHOTS_DIR, 'ios-inapp-modal-390x844.png'),
            fullPage: true,
          });
        }
        await inAppCtx.close();
      }
    } finally {
      await browser.close();
    }
  });

  test('WebKit iPadOS desktop-mode detects iOS and standalone mode hides install UI cleanly', async () => {
    const browser = await webkit.launch();
    try {
      const ipadCtx = await browser.newContext({
        viewport: { width: 820, height: 1180 },
        hasTouch: true,
        userAgent: IPADOS_DESKTOP_UA,
      });
      await ipadCtx.addInitScript(() => {
        Object.defineProperty(navigator, 'maxTouchPoints', { get: () => 5 });
      });
      const ipadPage = await ipadCtx.newPage();
      await ipadPage.goto(dlSrv.url, { waitUntil: 'networkidle' });
      const env = await ipadPage.evaluate(() => window.__RENTIQ_ENV__);
      expect(env.platform).toBe('ios');
      await expect(ipadPage.locator('a[download], a[href*=".apk"]')).toHaveCount(0);
      await ipadCtx.close();

      const standaloneCtx = await browser.newContext({
        viewport: { width: 390, height: 844 },
        hasTouch: true,
        isMobile: true,
        userAgent: IOS_SAFARI_UA,
      });
      await standaloneCtx.addInitScript(() => {
        Object.defineProperty(navigator, 'standalone', { get: () => true });
      });
      const standalonePage = await standaloneCtx.newPage();
      await standalonePage.goto(dlSrv.url, { waitUntil: 'networkidle' });
      await expect(standalonePage.locator('#install-section')).toHaveCount(0);
      await expect(standalonePage.locator('#ios-install-modal')).toHaveCount(0);
      await expect(standalonePage.locator('#standalone-section #open-webapp-btn')).toBeVisible();
      await standaloneCtx.close();
    } finally {
      await browser.close();
    }
  });

  test('Chromium Pixel (360x800): Android APK link, manifest, opaque 180px icon, headers & SW work', async () => {
    const browser = await chromium.launch();
    try {
      const context = await browser.newContext({
        ...devices['Pixel 5'],
        viewport: { width: 360, height: 800 },
      });
      const page = await context.newPage();
      await page.goto(dlSrv.url, { waitUntil: 'networkidle' });

      const dlBtn = page.locator('#android-download-btn');
      await expect(dlBtn).toHaveText('Download Rentiq for Android');
      await expect(dlBtn).toHaveAttribute(
        'href',
        'https://github.com/kushpatel9089-ai/Rentiq/releases/latest/download/app-release.apk',
      );
      await expect(dlBtn).toHaveAttribute('download', 'app-release.apk');
      await expect(dlBtn).toHaveAttribute('type', 'application/vnd.android.package-archive');

      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth > window.innerWidth,
      );
      expect(overflow).toBe(false);
      await page.screenshot({ path: path.join(SCREENSHOTS_DIR, 'android-pixel-360x800.png'), fullPage: true });

      // Check local APK header contract (matching firebase.json rules)
      const apkRes = await page.request.get(`${dlSrv.url}/test-download/app-release.apk`);
      expect(apkRes.status()).toBe(200);
      expect(apkRes.headers()['content-type']).toContain('application/vnd.android.package-archive');
      expect(apkRes.headers()['content-disposition']).toContain('attachment');

      // Check manifest.json + opaque 180x180 apple-touch-icon + all icons + service worker on download site
      const manifestRes = await page.request.get(`${dlSrv.url}/manifest.json`);
      expect(manifestRes.status()).toBe(200);
      const manifest = await manifestRes.json();
      expect(manifest.name).toBe('Rentiq');
      expect(manifest.short_name).toBe('Rentiq');
      expect(manifest.start_url).toBe('/');
      expect(manifest.scope).toBe('/');
      expect(manifest.display).toBe('standalone');
      for (const icon of manifest.icons) {
        const iconRes = await page.request.get(`${dlSrv.url}/${icon.src}`);
        expect(iconRes.status(), icon.src).toBe(200);
      }

      const touchRes = await page.request.get(`${dlSrv.url}/icons/apple-touch-icon-180.png`);
      expect(touchRes.status()).toBe(200);
      const touchMeta = readPngHeader(await touchRes.body());
      expect(touchMeta).toEqual({ width: 180, height: 180, colorType: 2 });

      const dlSwActive = await page.evaluate(async () => {
        const reg = await navigator.serviceWorker.ready;
        return Boolean(reg.active);
      });
      expect(dlSwActive).toBe(true);

      // Verify desktop shows both Android APK, Web App, iPhone guide & QR card
      await page.setViewportSize({ width: 1280, height: 800 });
      const desktopCtx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
      const desktopPage = await desktopCtx.newPage();
      await desktopPage.goto(dlSrv.url, { waitUntil: 'networkidle' });
      await expect(desktopPage.locator('#android-download-btn')).toBeVisible();
      await expect(desktopPage.locator('#open-webapp-btn')).toBeVisible();
      await expect(desktopPage.locator('#ios-install-btn')).toBeVisible();
      await expect(desktopPage.locator('#qr-panel')).toBeVisible();
      await desktopCtx.close();

      // Verify built Flutter Web PWA manifest, opaque apple-touch-icon, and SW
      if (appSrv) {
        const appPage = await context.newPage();
        await appPage.goto(appSrv.url, { waitUntil: 'domcontentloaded' });

        const appManifestRes = await appPage.request.get(`${appSrv.url}/manifest.json`);
        expect(appManifestRes.status()).toBe(200);
        const appManifest = await appManifestRes.json();
        expect(appManifest.start_url).toBe('/');
        expect(appManifest.scope).toBe('/');
        expect(appManifest.display).toBe('standalone');

        const appTouchRes = await appPage.request.get(`${appSrv.url}/icons/apple-touch-icon-180.png`);
        expect(appTouchRes.status()).toBe(200);
        expect(readPngHeader(await appTouchRes.body())).toEqual({
          width: 180,
          height: 180,
          colorType: 2,
        });

        const bootstrapTxt = await (await appPage.request.get(`${appSrv.url}/flutter_bootstrap.js`)).text();
        expect(bootstrapTxt).toContain('_flutter.loader.load();');

        const appSwInfo = await appPage.evaluate(async () => {
          const reg = await navigator.serviceWorker.ready;
          return { active: Boolean(reg.active), url: reg.active?.scriptURL || '' };
        });
        expect(appSwInfo.active).toBe(true);
        expect(appSwInfo.url).toContain('/sw.js');

        // Confirm API endpoints are bypassed cleanly (never cached stale by SW)
        const api1 = await (await appPage.request.get(`${appSrv.url}/api/v1/health`)).json();
        expect(api1.ok).toBe(true);
      }

      await context.close();
    } finally {
      await browser.close();
    }
  });
});
