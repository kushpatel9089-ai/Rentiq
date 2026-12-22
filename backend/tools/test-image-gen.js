'use strict';

/**
 * Offline unit test suite for backend/tools/lib/imageGen.js.
 * Uses synthetic sharp images + mocked Cloudflare responses (zero live API calls, zero secrets).
 *
 * Run: node backend/tools/test-image-gen.js
 */

const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const sharp = require('sharp');
const {
  IMAGE_PROMPT_VERSION,
  estimateCloudflareNeurons,
  sanitizeDescriptor,
  buildProductImagePrompts,
  hashToSeed,
  buildCacheKey,
  createCloudflareProvider,
  validateRawImageBuffer,
  postProcessImage,
  ImageGenSession,
} = require('./lib/imageGen');

async function makeSyntheticProductImage(width = 1024, height = 1024, solidOnly = false) {
  if (solidOnly) {
    return sharp({
      create: { width, height, channels: 3, background: { r: 242, g: 243, b: 245 } },
    })
      .png()
      .toBuffer();
  }

  // Create a realistic studio test PNG with a shaded geometric product on #F2F3F5
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}">
    <rect width="100%" height="100%" fill="#F2F3F5"/>
    <ellipse cx="${width / 2}" cy="${height * 0.72}" rx="${width * 0.24}" ry="${height * 0.05}" fill="#CBD5E1"/>
    <rect x="${width * 0.24}" y="${height * 0.24}" width="${width * 0.52}" height="${height * 0.45}" rx="42" fill="#1E293B"/>
    <circle cx="${width * 0.5}" cy="${height * 0.46}" r="${width * 0.14}" fill="#0F172A" stroke="#64748B" stroke-width="18"/>
    <circle cx="${width * 0.5}" cy="${height * 0.46}" r="${width * 0.07}" fill="#38BDF8"/>
    <rect x="${width * 0.62}" y="${height * 0.28}" width="${width * 0.08}" height="${height * 0.04}" rx="8" fill="#E2E8F0"/>
  </svg>`;
  // Add subtle non-zero noise pixels so compressed JPEG exceeds MIN_RAW_BYTES cleanly
  const base = await sharp(Buffer.from(svg)).resize(width, height).raw().toBuffer();
  for (let i = 0; i < base.length; i += 29) {
    base[i] = Math.min(255, Math.max(0, base[i] + ((i % 7) - 3)));
  }
  return sharp(base, { raw: { width, height, channels: 4 } }).png().toBuffer();
}

async function run() {
  let passed = 0;
  async function test(name, fn) {
    await fn();
    passed += 1;
    console.log(`  PASS  ${name}`);
  }

  console.log('Running imageGen unit tests...\n');

  await test('estimateCloudflareNeurons matches official formula (4 & 6 steps)', () => {
    const u4 = estimateCloudflareNeurons({ width: 1024, height: 1024, steps: 4 });
    assert.strictEqual(u4.tiles, 4);
    assert.strictEqual(u4.neurons, 172.8);

    const u6 = estimateCloudflareNeurons({ width: 1024, height: 1024, steps: 6 });
    assert.strictEqual(u6.tiles, 4);
    assert.strictEqual(u6.neurons, 249.6);
  });

  await test('sanitizeDescriptor strips brand names & text-inducing specs', () => {
    const clean = sanitizeDescriptor('MacBook Pro 14" 512GB SSD (M-Series) + USB-C');
    assert.ok(!/macbook/i.test(clean), `Expected MacBook stripped, got: ${clean}`);
    assert.ok(!/512gb/i.test(clean), `Expected 512GB stripped, got: ${clean}`);
    assert.ok(!/usb-c/i.test(clean), `Expected USB-C stripped, got: ${clean}`);
  });

  await test('buildProductImagePrompts creates 3 or 4 studio view variants', () => {
    const item = {
      title: 'Full-Frame Mirrorless Body + 28-70mm Kit',
      shortName: 'Mirrorless Kit',
      subType: 'Mirrorless',
      condition: 'Like New',
      specifications: { Included: '2x Batteries, Charger', Build: 'Matte Magnesium Body' },
    };
    const p3 = buildProductImagePrompts(item, 'Cameras & Lenses', 3);
    assert.strictEqual(p3.length, 3);
    assert.strictEqual(p3[0].viewKey, 'hero');
    assert.strictEqual(p3[1].viewKey, 'three_quarter');
    assert.strictEqual(p3[2].viewKey, 'detail');
    assert.strictEqual(p3[0].promptVersion, IMAGE_PROMPT_VERSION);
    assert.ok(p3[0].prompt.includes('no logos'));
    assert.ok(p3[0].prompt.includes('no watermark'));

    const p4 = buildProductImagePrompts(item, 'Cameras & Lenses', 4);
    assert.strictEqual(p4.length, 4);
    assert.strictEqual(p4[3].viewKey, 'in_box');
    assert.ok(p4[3].prompt.includes('Batteries'));
  });

  await test('validateRawImageBuffer rejects tiny & blank images and accepts valid product', async () => {
    await assert.rejects(() => validateRawImageBuffer(Buffer.alloc(100), sharp), /too small/i);
    const blank = await makeSyntheticProductImage(1024, 1024, true);
    await assert.rejects(() => validateRawImageBuffer(blank, sharp), /too small|blank|flat/i);
    const valid = await makeSyntheticProductImage(1024, 1024, false);
    const meta = await validateRawImageBuffer(valid, sharp);
    assert.strictEqual(meta.width, 1024);
    assert.strictEqual(meta.height, 1024);
  });

  await test('postProcessImage upscales 1024->1600 JPEG & WebP, strips EXIF, pads 1:1', async () => {
    const valid = await makeSyntheticProductImage(1024, 1024, false);
    const jpg = await postProcessImage(valid, { format: 'jpeg', quality: 85 });
    assert.strictEqual(jpg.width, 1600);
    assert.strictEqual(jpg.height, 1600);
    assert.strictEqual(jpg.upscaled, true);
    assert.strictEqual(jpg.format, 'jpeg');
    assert.strictEqual(jpg.extension, 'jpg');
    const jpgMeta = await sharp(jpg.buffer).metadata();
    assert.strictEqual(jpgMeta.exif, undefined);

    const webp = await postProcessImage(valid, { format: 'webp', quality: 85 });
    assert.strictEqual(webp.width, 1600);
    assert.strictEqual(webp.height, 1600);
    assert.strictEqual(webp.format, 'webp');
    assert.strictEqual(webp.extension, 'webp');
  });

  await test('ImageGenSession caches, respects --max-images, retries safety/quality, stops on quota', async () => {
    const tmpCache = fs.mkdtempSync(path.join(os.tmpdir(), 'rentiq-imggen-'));
    try {
      const validPng = await makeSyntheticProductImage(1024, 1024, false);
      let calls = 0;
      const mockFetch = async () => {
        calls += 1;
        // First call simulates transient 503; second succeeds.
        if (calls === 1) {
          return {
            ok: false,
            status: 503,
            text: async () => JSON.stringify({ success: false, errors: [{ code: 503, message: 'busy' }] }),
            headers: { get: () => '0' },
          };
        }
        return {
          ok: true,
          status: 200,
          text: async () =>
            JSON.stringify({
              success: true,
              result: { image: validPng.toString('base64') },
            }),
        };
      };

      const provider = createCloudflareProvider({
        accountId: 'test-acct',
        apiToken: 'test-tok',
        steps: 4,
        fetchImpl: mockFetch,
      });

      const session = new ImageGenSession({
        provider,
        cacheDir: tmpCache,
        maxImages: 1,
        maxNeurons: 500,
        format: 'jpeg',
      });

      const prompt = 'Professional e-commerce product photograph of a test camera';
      const r1 = await session.generateProcessedSlot({
        productId: 'seed_test_01',
        viewIndex: 0,
        basePrompt: prompt,
      });
      assert.strictEqual(r1.ok, true);
      assert.strictEqual(r1.fromCache, false);
      assert.strictEqual(calls, 2); // 1 transient 503 + 1 success
      assert.strictEqual(session.stats.apiGenerated, 1);

      // Same prompt -> must hit cache, 0 extra API calls
      const r2 = await session.generateProcessedSlot({
        productId: 'seed_test_01',
        viewIndex: 0,
        basePrompt: prompt,
      });
      assert.strictEqual(r2.ok, true);
      assert.strictEqual(r2.fromCache, true);
      assert.strictEqual(calls, 2);
      assert.strictEqual(session.stats.cacheHits, 1);

      // Different slot -> must hit --max-images=1 cap BEFORE calling API
      await assert.rejects(
        () =>
          session.generateProcessedSlot({
            productId: 'seed_test_01',
            viewIndex: 1,
            basePrompt: `${prompt} side view`,
          }),
        /max-images/i,
      );
      assert.strictEqual(calls, 2);

      // Daily quota 4006 -> must throw QuotaExhaustedError immediately
      const quotaProvider = createCloudflareProvider({
        accountId: 'test-acct',
        apiToken: 'test-tok',
        steps: 4,
        fetchImpl: async () => ({
          ok: false,
          status: 429,
          text: async () =>
            JSON.stringify({
              success: false,
              errors: [{ code: 4006, message: 'daily free allocation exhausted' }],
            }),
        }),
      });
      const qSession = new ImageGenSession({ provider: quotaProvider, cacheDir: tmpCache });
      await assert.rejects(
        () => qSession.generateProcessedSlot({ productId: 'seed_test_99', viewIndex: 0, basePrompt: 'other item' }),
        /daily free neuron limit/i,
      );
    } finally {
      fs.rmSync(tmpCache, { recursive: true, force: true });
    }
  });

  await test('deterministic seeds and cache keys are stable', () => {
    const s1 = hashToSeed('seed_a|v0|a0|');
    const s2 = hashToSeed('seed_a|v0|a0|');
    assert.strictEqual(s1, s2);
    assert.ok(s1 >= 0);

    const k1 = buildCacheKey({
      provider: 'cloudflare',
      model: 'm',
      prompt: 'p',
      width: 1024,
      height: 1024,
      steps: 4,
      seed: s1,
    });
    const k2 = buildCacheKey({
      provider: 'cloudflare',
      model: 'm',
      prompt: 'p',
      width: 1024,
      height: 1024,
      steps: 4,
      seed: s1,
    });
    assert.strictEqual(k1, k2);
  });

  console.log(`\nAll ${passed} tests passed!`);
}

run().catch((err) => {
  console.error('\nTEST FAILED:', err);
  process.exit(1);
});
