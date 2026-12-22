'use strict';

/**
 * Rentiq AI Image Generation Module (CLI seed-tooling only — never bundled in Flutter).
 *
 * Default provider: Cloudflare Workers AI (`@cf/black-forest-labs/flux-1-schnell`)
 *   - 10,000 free Neurons/day (resets 00:00 UTC; no credit card required).
 *   - Billing formula (Cloudflare docs):
 *       4.80 Neurons per 512x512 tile + 9.60 Neurons per tile per inference step.
 *       At 1024x1024 (4 tiles) and 4 steps => 172.8 Neurons/image (~55 free/day).
 *       At 1024x1024 (4 tiles) and 6 steps => 249.6 Neurons/image (~38 free/day).
 *       Paid overage reference rate: $0.011 / 1,000 Neurons.
 *
 * Zero secrets are hardcoded or logged. Credentials come from backend/.env or shell env.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const DEFAULT_PROVIDER = 'cloudflare';
const DEFAULT_CLOUDFLARE_MODEL = '@cf/black-forest-labs/flux-1-schnell';
const DEFAULT_STEPS = 4;
const DEFAULT_GEN_SIZE = 1024;
const DEFAULT_OUTPUT_SIZE = 1600;
const DEFAULT_INNER_CONTENT_SIZE = 1420; // Clean uniform margin on 1600x1600 square canvas
const DEFAULT_STUDIO_BG = '#F2F3F5';
const DEFAULT_DAILY_NEURON_BUDGET = 9500; // Leaves 500-neuron buffer below 10,000/day free cap
const IMAGE_PROMPT_VERSION = 'v1.0-cf-flux-studio';
const DEFAULT_CACHE_DIR = path.resolve(__dirname, '..', '.image-cache');
const MIN_RAW_BYTES = 15 * 1024;
const MIN_RAW_DIMENSION = 512;
const MAX_PROMPT_ATTEMPTS = 3;
const MAX_HTTP_RETRIES = 4;
const OVERAGE_USD_PER_1K_NEURONS = 0.011;

const VIEW_DEFINITIONS = [
  {
    key: 'hero',
    label: 'front/hero studio view',
    framing: 'straight-on front hero angle showing the complete product cleanly',
  },
  {
    key: 'three_quarter',
    label: '3/4 side angle',
    framing: 'clean three-quarter side angle showing body depth, profile, and controls',
  },
  {
    key: 'detail',
    label: 'close-up detail view',
    framing: 'sharp close-up macro detail highlighting surface finish, materials, lens or precision controls',
  },
  {
    key: 'in_box',
    label: "what's in the box flat-lay",
    framing: 'tidy overhead flat-lay showing the main product centered with its generic matching accessories neatly spaced around it',
  },
];

// Terms that could induce brand logos, text overlays, or copyrighted silhouettes.
const BRAND_STRIP_RULES = [
  [/\bmacbook\s*pro\b/gi, 'silver aluminum pro laptop'],
  [/\bmacbook\b/gi, 'slim aluminum ultrabook'],
  [/\biphone\b/gi, 'sleek smartphone'],
  [/\bipad\b/gi, 'thin pro tablet'],
  [/\bplaystation|ps5|ps4\b/gi, 'modern living-room game console'],
  [/\bxbox\b/gi, 'compact home game console'],
  [/\bnintendo\s*switch\b/gi, 'hybrid handheld game console'],
  [/\bpelican-style\b/gi, 'weather-sealed hard equipment'],
  [/\bmag-?style|mag-?ring\b/gi, 'magnetic'],
  [/\bs-style\b/gi, 'precision'],
  [/\brtx\s*\d{3,4}\b/gi, 'high-performance'],
  [/\bm-series\b/gi, 'modern'],
  [/\bintel\s*core\s*i\d\b/gi, 'business'],
  [/\b\d+(?:gb|tb|mah|w|hz|fps|mp|mm|cm|ft|kg|g)\b/gi, ''],
  [/\b(?:f\/[\d.]+|4k|5\.3k|8k|1080p|1440p|5g|uhd|hdr10?|ip68|mil-std|oled|amoled|ips|wi-?fi|poe|usb-?c|hdmi|xlr|nvme|ssd|ddr\d|lpddr\d|srgb)\b/gi, ''],
  [/\b(?:starter\s+kit|party\s+pack|combo|bundle|pack)\b/gi, 'set'],
  [/\([^)]*\)/g, ''],
  [/\s{2,}/g, ' '],
];

// ---------------------------------------------------------------------------
// Custom errors
// ---------------------------------------------------------------------------
class QuotaExhaustedError extends Error {
  constructor(message) {
    super(message);
    this.name = 'QuotaExhaustedError';
    this.isQuotaExhausted = true;
  }
}

class SafetyBlockedError extends Error {
  constructor(message) {
    super(message);
    this.name = 'SafetyBlockedError';
    this.isSafetyBlocked = true;
  }
}

class BudgetCapError extends Error {
  constructor(message) {
    super(message);
    this.name = 'BudgetCapError';
    this.isBudgetCap = true;
  }
}

class QualityCheckError extends Error {
  constructor(message) {
    super(message);
    this.name = 'QualityCheckError';
    this.isQualityFailure = true;
  }
}

// ---------------------------------------------------------------------------
// Lightweight zero-dependency .env loader (never overwrites shell env or logs secrets)
// ---------------------------------------------------------------------------
function loadEnvFile(envPath = path.resolve(__dirname, '..', '..', '.env')) {
  if (!fs.existsSync(envPath)) return { loaded: false, path: envPath, keysCount: 0 };
  const raw = fs.readFileSync(envPath, 'utf8');
  let keysCount = 0;
  for (const line of raw.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    const key = trimmed.slice(0, eq).trim();
    let val = trimmed.slice(eq + 1).trim();
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1);
    }
    if (process.env[key] === undefined || process.env[key] === '') {
      process.env[key] = val;
      keysCount += 1;
    }
  }
  return { loaded: true, path: envPath, keysCount };
}

// ---------------------------------------------------------------------------
// Cost / Neuron math (verified from Cloudflare Workers AI docs)
// ---------------------------------------------------------------------------
function estimateCloudflareNeurons({
  width = DEFAULT_GEN_SIZE,
  height = DEFAULT_GEN_SIZE,
  steps = DEFAULT_STEPS,
} = {}) {
  const tiles = Math.ceil(width / 512) * Math.ceil(height / 512);
  const clampedSteps = Math.max(1, Math.min(8, Math.round(steps)));
  const neurons = Number((4.8 * tiles + 9.6 * tiles * clampedSteps).toFixed(2));
  const overageUsd = Number(((neurons / 1000) * OVERAGE_USD_PER_1K_NEURONS).toFixed(5));
  return { tiles, steps: clampedSteps, neurons, overageUsd };
}

// ---------------------------------------------------------------------------
// Prompt builder (generic, unbranded, studio-consistent across all 100 items)
// ---------------------------------------------------------------------------
function sanitizeDescriptor(text) {
  let out = String(text || '');
  for (const [pattern, replacement] of BRAND_STRIP_RULES) {
    out = out.replace(pattern, replacement);
  }
  return out
    .replace(/\+/g, 'with')
    .replace(/["'`]/g, '')
    .replace(/\s{2,}/g, ' ')
    .replace(/^[,.\-\s]+|[,.\-\s]+$/g, '')
    .trim();
}

function extractColorAndBuildHint(specs = {}) {
  const parts = [];
  for (const [k, v] of Object.entries(specs || {})) {
    const lk = k.toLowerCase();
    if (/color|finish|material|build|frame|surface/.test(lk)) {
      const cleaned = sanitizeDescriptor(v);
      if (cleaned && cleaned.length <= 45) parts.push(cleaned);
    }
  }
  return parts.join(', ');
}

function extractAccessoryHint(specs = {}) {
  const accKeys = Object.entries(specs || {}).filter(([k]) =>
    /included|accessories|extras|bag|case|charger|dock|cable|stands|modifier|collar|cover/i.test(k),
  );
  const items = accKeys
    .map(([, v]) => sanitizeDescriptor(v))
    .filter((s) => s && s.length <= 40)
    .slice(0, 3);
  return items.length > 0 ? items.join(', ') : 'generic protective case and charging cable';
}

function buildProductImagePrompts(product, categoryName, count = 3) {
  const total = Math.max(1, Math.min(4, Number(count) || 3));
  const subject = sanitizeDescriptor(product.title || product.shortName || 'rental product');
  const subType = sanitizeDescriptor(product.subType || '');
  const cleanCat = sanitizeDescriptor(categoryName || '');
  const buildHint = extractColorAndBuildHint(product.specifications);
  const accessoryHint = extractAccessoryHint(product.specifications);
  const conditionText =
    /like new/i.test(product.condition || '')
      ? 'pristine matte finish'
      : 'clean well-maintained finish';

  const descriptorParts = [subject];
  if (subType && !subject.toLowerCase().includes(subType.toLowerCase())) {
    descriptorParts.push(`(${subType})`);
  }
  if (buildHint) descriptorParts.push(buildHint);
  descriptorParts.push(conditionText);
  if (cleanCat) descriptorParts.push(`from ${cleanCat} gear`);

  const baseDescriptor = descriptorParts.join(', ');
  const styleTail =
    'centered, clean neutral light-grey seamless studio background (#F2F3F5), ' +
    'soft even diffused studio lighting, subtle natural contact shadow, ' +
    'realistic materials, sharp focus, high detail, ' +
    'no text, no logos, no brand marks, no watermark, no labels, no people, no hands.';

  return VIEW_DEFINITIONS.slice(0, total).map((view, idx) => {
    const viewSubject =
      view.key === 'in_box'
        ? `${baseDescriptor}, neatly accompanied by ${accessoryHint}`
        : baseDescriptor;
    const prompt = `Professional e-commerce product photograph of ${viewSubject}, ${view.framing}, ${styleTail}`;
    return {
      viewIndex: idx,
      viewKey: view.key,
      viewLabel: view.label,
      prompt,
      promptVersion: IMAGE_PROMPT_VERSION,
    };
  });
}

function modifyPromptForAttempt(basePrompt, attemptIndex) {
  if (attemptIndex <= 0) return basePrompt;
  if (attemptIndex === 1) {
    return `${basePrompt} Strictly unbranded generic industrial design, single clean object centered with generous studio margin, crisp exposure.`;
  }
  return `Minimalist studio catalog photo of one isolated unbranded product. ${basePrompt} Perfectly blank light-grey sweep background, zero printed words anywhere.`;
}

// ---------------------------------------------------------------------------
// Deterministic seed & cache key
// ---------------------------------------------------------------------------
function hashToSeed(input) {
  const digest = crypto.createHash('sha256').update(String(input)).digest();
  // Positive 31-bit integer (Cloudflare accepts integer seeds cleanly).
  return digest.readUInt32BE(0) & 0x7fffffff;
}

function buildCacheKey({ provider, model, prompt, width, height, steps, seed }) {
  return crypto
    .createHash('sha256')
    .update(JSON.stringify({ provider, model, prompt, width, height, steps, seed }))
    .digest('hex')
    .slice(0, 32);
}

// ---------------------------------------------------------------------------
// Lazy sharp loader
// ---------------------------------------------------------------------------
function loadSharp() {
  try {
    return require('sharp');
  } catch (_) {
    throw new Error(
      'Missing dependency "sharp". Install it once with:\n  npm --prefix backend/tools install sharp',
    );
  }
}

// ---------------------------------------------------------------------------
// Sleep helper
// ---------------------------------------------------------------------------
function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// ---------------------------------------------------------------------------
// Cloudflare Workers AI provider implementation
// ---------------------------------------------------------------------------
function getCloudflareConfig() {
  const accountId = (process.env.CLOUDFLARE_ACCOUNT_ID || '').trim();
  const apiToken = (process.env.CLOUDFLARE_API_TOKEN || '').trim();
  const model = (process.env.CLOUDFLARE_IMAGE_MODEL || DEFAULT_CLOUDFLARE_MODEL).trim();
  const steps = Math.max(1, Math.min(8, Number(process.env.CLOUDFLARE_IMAGE_STEPS || DEFAULT_STEPS)));
  return { accountId, apiToken, model, steps };
}

function createCloudflareProvider(overrides = {}) {
  const cfg = { ...getCloudflareConfig(), ...overrides };
  const fetchImpl = overrides.fetchImpl || global.fetch;

  return {
    name: 'cloudflare',
    model: cfg.model,
    defaultSteps: cfg.steps,
    isConfigured() {
      return Boolean(cfg.accountId && cfg.apiToken);
    },
    estimateUsage({ width = DEFAULT_GEN_SIZE, height = DEFAULT_GEN_SIZE, steps = cfg.steps } = {}) {
      return estimateCloudflareNeurons({ width, height, steps });
    },
    async generateImage({
      prompt,
      aspectRatio = '1:1',
      seed,
      width = DEFAULT_GEN_SIZE,
      height = DEFAULT_GEN_SIZE,
      steps = cfg.steps,
    }) {
      if (!cfg.accountId || !cfg.apiToken) {
        throw new Error(
          'Cloudflare credentials missing. Set CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN in backend/.env or your shell.',
        );
      }

      const clampedSteps = Math.max(1, Math.min(8, Math.round(steps || cfg.steps)));
      let targetW = width;
      let targetH = height;
      if (aspectRatio === '1:1' && targetW !== targetH) {
        targetH = targetW;
      }

      const endpoint = `https://api.cloudflare.com/client/v4/accounts/${encodeURIComponent(cfg.accountId)}/ai/run/${cfg.model}`;
      const bodyPayload = JSON.stringify({
        prompt: String(prompt || '').slice(0, 2048),
        steps: clampedSteps,
        width: targetW,
        height: targetH,
        ...(Number.isInteger(seed) ? { seed } : {}),
      });

      let lastErr;
      for (let retry = 0; retry < MAX_HTTP_RETRIES; retry += 1) {
        let res;
        try {
          res = await fetchImpl(endpoint, {
            method: 'POST',
            headers: {
              Authorization: `Bearer ${cfg.apiToken}`,
              'Content-Type': 'application/json',
            },
            body: bodyPayload,
          });
        } catch (netErr) {
          lastErr = new Error(`Cloudflare network error: ${netErr.message}`);
          await sleep(1500 * 2 ** retry + Math.floor(Math.random() * 500));
          continue;
        }

        const rawText = await res.text();
        let parsed = null;
        try {
          parsed = JSON.parse(rawText);
        } catch (_) {
          parsed = null;
        }

        const errMessages = (parsed?.errors || []).map((e) => `${e.code || ''}: ${e.message || ''}`).join(' | ');
        const combinedMsg = (errMessages || rawText.slice(0, 300)).toLowerCase();

        if (res.ok && parsed?.success && parsed?.result?.image) {
          const buf = Buffer.from(parsed.result.image, 'base64');
          const usage = estimateCloudflareNeurons({
            width: targetW,
            height: targetH,
            steps: clampedSteps,
          });
          return {
            buffer: buf,
            model: cfg.model,
            provider: 'cloudflare',
            neuronsUsed: usage.neurons,
            overageUsd: usage.overageUsd,
            steps: clampedSteps,
          };
        }

        // Daily free neuron allocation reached -> stop cleanly instead of retrying.
        if (
          combinedMsg.includes('daily free allocation') ||
          combinedMsg.includes('4006') ||
          (res.status === 429 && combinedMsg.includes('neuron'))
        ) {
          throw new QuotaExhaustedError(
            `Cloudflare Workers AI daily free neuron limit reached (${errMessages || res.status}). Progress is saved; resume after 00:00 UTC.`,
          );
        }

        // Safety / moderation / policy blocks -> signal prompt retry.
        if (
          combinedMsg.includes('nsfw') ||
          combinedMsg.includes('safety') ||
          combinedMsg.includes('flagged') ||
          combinedMsg.includes('content policy') ||
          combinedMsg.includes('blocked')
        ) {
          throw new SafetyBlockedError(`Cloudflare safety filter triggered: ${errMessages || res.status}`);
        }

        // Transient rate limits & 5xx errors -> exponential backoff.
        if (res.status === 429 || res.status >= 500) {
          const retryAfterSec = Number(res.headers?.get?.('retry-after') || 0);
          const waitMs =
            retryAfterSec > 0 && retryAfterSec <= 60
              ? retryAfterSec * 1000
              : 1500 * 2 ** retry + Math.floor(Math.random() * 500);
          lastErr = new Error(`Cloudflare HTTP ${res.status}: ${errMessages || rawText.slice(0, 180)}`);
          await sleep(waitMs);
          continue;
        }

        // Non-retryable client error (e.g. 401/403 bad token or model typo).
        throw new Error(`Cloudflare Workers AI error (${res.status}): ${errMessages || rawText.slice(0, 220)}`);
      }

      throw lastErr || new Error('Cloudflare Workers AI failed after maximum retries.');
    },
  };
}

// ---------------------------------------------------------------------------
// Provider registry (switchable via IMAGE_GEN_PROVIDER)
// ---------------------------------------------------------------------------
function getProvider(providerName, overrides = {}) {
  const name = String(providerName || process.env.IMAGE_GEN_PROVIDER || DEFAULT_PROVIDER)
    .trim()
    .toLowerCase();
  if (name === 'cloudflare' || name === 'cf') {
    return createCloudflareProvider(overrides);
  }
  throw new Error(
    `Unsupported IMAGE_GEN_PROVIDER "${name}". Supported free provider: "cloudflare".`,
  );
}

// ---------------------------------------------------------------------------
// Quality checks + sharp post-processing (auto-trim, pad 1:1, upscale 1600px, q85)
// ---------------------------------------------------------------------------
async function validateRawImageBuffer(buffer, sharp) {
  if (!Buffer.isBuffer(buffer) || buffer.length < MIN_RAW_BYTES) {
    throw new QualityCheckError(
      `Image buffer too small (${buffer ? buffer.length : 0} bytes < ${MIN_RAW_BYTES}).`,
    );
  }

  let meta;
  try {
    meta = await sharp(buffer).metadata();
  } catch (err) {
    throw new QualityCheckError(`Unreadable image data: ${err.message}`);
  }

  if (!meta.width || !meta.height) {
    throw new QualityCheckError('Image metadata missing width/height.');
  }
  if (meta.width < MIN_RAW_DIMENSION || meta.height < MIN_RAW_DIMENSION) {
    throw new QualityCheckError(
      `Image dimensions too small (${meta.width}x${meta.height} < ${MIN_RAW_DIMENSION}px).`,
    );
  }

  // Blank / nearly blank detection via channel standard deviation
  const stats = await sharp(buffer).stats();
  const rgbChannels = stats.channels.slice(0, 3);
  const meanStdev =
    rgbChannels.reduce((acc, c) => acc + c.stdev, 0) / Math.max(1, rgbChannels.length);
  const maxStdev = Math.max(...rgbChannels.map((c) => c.stdev));
  if (meanStdev < 5.0 || maxStdev < 6.0) {
    throw new QualityCheckError(
      `Image appears blank or nearly flat (mean stdev=${meanStdev.toFixed(2)}).`,
    );
  }

  // Check central 60% crop to ensure the main subject isn't an empty studio backdrop
  const cropW = Math.max(32, Math.floor(meta.width * 0.6));
  const cropH = Math.max(32, Math.floor(meta.height * 0.6));
  const cropLeft = Math.floor((meta.width - cropW) / 2);
  const cropTop = Math.floor((meta.height - cropH) / 2);
  const centerStats = await sharp(buffer)
    .extract({ left: cropLeft, top: cropTop, width: cropW, height: cropH })
    .stats();
  const centerRgb = centerStats.channels.slice(0, 3);
  const centerMeanStdev =
    centerRgb.reduce((acc, c) => acc + c.stdev, 0) / Math.max(1, centerRgb.length);
  if (centerMeanStdev < 4.0) {
    throw new QualityCheckError(
      `Center frame appears empty (center stdev=${centerMeanStdev.toFixed(2)}).`,
    );
  }

  return meta;
}

async function postProcessImage(
  rawBuffer,
  {
    outputSize = DEFAULT_OUTPUT_SIZE,
    innerSize = DEFAULT_INNER_CONTENT_SIZE,
    background = DEFAULT_STUDIO_BG,
    format = 'jpeg',
    quality = 85,
  } = {},
) {
  const sharp = loadSharp();
  const meta = await validateRawImageBuffer(rawBuffer, sharp);
  const outFormat = format === 'webp' ? 'webp' : 'jpeg';
  const upscaled = meta.width < outputSize || meta.height < outputSize;

  // Attempt safe auto-trim of flat studio margins; ignore trim if it removes >65% of the subject.
  let workingBuffer = rawBuffer;
  try {
    const trimmed = await sharp(rawBuffer)
      .rotate()
      .flatten({ background })
      .trim({ threshold: 10 })
      .toBuffer({ resolveWithObject: true });
    if (
      trimmed.info.width >= meta.width * 0.35 &&
      trimmed.info.height >= meta.height * 0.35
    ) {
      workingBuffer = trimmed.data;
    }
  } catch (_) {
    workingBuffer = rawBuffer;
  }

  // Fit trimmed subject cleanly inside innerSize x innerSize, then extend/pad to exact 1600x1600 square.
  const padTotal = Math.max(0, outputSize - innerSize);
  const padA = Math.floor(padTotal / 2);
  const padB = padTotal - padA;

  let pipeline = sharp(workingBuffer)
    .rotate()
    .flatten({ background })
    .resize({
      width: innerSize,
      height: innerSize,
      fit: 'contain',
      kernel: sharp.kernel.lanczos3,
      background,
    })
    .extend({
      top: padA,
      bottom: padB,
      left: padA,
      right: padB,
      background,
    });

  // Deliberately omit .withMetadata() so EXIF/IPTC/XMP metadata is stripped cleanly.
  if (outFormat === 'webp') {
    pipeline = pipeline.webp({ quality, effort: 5 });
  } else {
    pipeline = pipeline.jpeg({ quality, mozjpeg: true, chromaSubsampling: '4:2:0' });
  }

  const outBuf = await pipeline.toBuffer();
  const outMeta = await sharp(outBuf).metadata();

  return {
    buffer: outBuf,
    format: outFormat,
    extension: outFormat === 'webp' ? 'webp' : 'jpg',
    mimeType: outFormat === 'webp' ? 'image/webp' : 'image/jpeg',
    width: outMeta.width || outputSize,
    height: outMeta.height || outputSize,
    originalWidth: meta.width,
    originalHeight: meta.height,
    upscaled,
    bytes: outBuf.length,
  };
}

// ---------------------------------------------------------------------------
// High-level cached, budget-capped generator for a single product image slot
// ---------------------------------------------------------------------------
class ImageGenSession {
  constructor({
    provider,
    cacheDir = DEFAULT_CACHE_DIR,
    maxImages = Infinity,
    maxNeurons = DEFAULT_DAILY_NEURON_BUDGET,
    format = 'jpeg',
    quality = 85,
    outputSize = DEFAULT_OUTPUT_SIZE,
    genSize = DEFAULT_GEN_SIZE,
    steps,
    bypassCache = false,
    seedSalt = '',
  }) {
    this.provider = provider || getProvider();
    this.cacheDir = cacheDir;
    this.maxImages = Number.isFinite(maxImages) ? Math.max(0, Math.floor(maxImages)) : Infinity;
    this.maxNeurons = Number.isFinite(maxNeurons) ? Math.max(0, maxNeurons) : DEFAULT_DAILY_NEURON_BUDGET;
    this.format = format === 'webp' ? 'webp' : 'jpeg';
    this.quality = quality;
    this.outputSize = outputSize;
    this.genSize = genSize;
    this.steps = steps || this.provider.defaultSteps || DEFAULT_STEPS;
    this.bypassCache = Boolean(bypassCache);
    this.seedSalt = String(seedSalt || '');

    this.stats = {
      apiGenerated: 0,
      cacheHits: 0,
      failedSlots: 0,
      upscaledCount: 0,
      totalAttempts: 0,
      neuronsUsed: 0,
      overageUsdEquiv: 0,
      stoppedBy: null,
    };

    fs.mkdirSync(this.cacheDir, { recursive: true });
  }

  _cachePath(key) {
    return path.join(this.cacheDir, `${key}.png`);
  }

  async _saveRawToCache(cacheKey, rawBuffer) {
    const filePath = this._cachePath(cacheKey);
    try {
      const sharp = loadSharp();
      const pngBuf = await sharp(rawBuffer).png().toBuffer();
      fs.writeFileSync(filePath, pngBuf);
    } catch (_) {
      fs.writeFileSync(filePath, rawBuffer);
    }
    return filePath;
  }

  async generateProcessedSlot({ productId, viewIndex, basePrompt }) {
    const sharp = loadSharp();
    const perImgUsage = this.provider.estimateUsage({
      width: this.genSize,
      height: this.genSize,
      steps: this.steps,
    });

    let lastError = null;
    for (let attempt = 0; attempt < MAX_PROMPT_ATTEMPTS; attempt += 1) {
      const prompt = modifyPromptForAttempt(basePrompt, attempt);
      const seed = hashToSeed(`${productId}|v${viewIndex}|a${attempt}|${this.seedSalt}`);
      const cacheKey = buildCacheKey({
        provider: this.provider.name,
        model: this.provider.model,
        prompt,
        width: this.genSize,
        height: this.genSize,
        steps: this.steps,
        seed,
      });
      const cachedFile = this._cachePath(cacheKey);

      // 1) Cache hit -> zero API calls, zero neuron cost
      if (!this.bypassCache && fs.existsSync(cachedFile)) {
        try {
          const cachedRaw = fs.readFileSync(cachedFile);
          const processed = await postProcessImage(cachedRaw, {
            outputSize: this.outputSize,
            format: this.format,
            quality: this.quality,
          });
          this.stats.cacheHits += 1;
          if (processed.upscaled) this.stats.upscaledCount += 1;
          return {
            ok: true,
            fromCache: true,
            model: this.provider.model,
            promptVersion: IMAGE_PROMPT_VERSION,
            processed,
            cacheKey,
            attempt: attempt + 1,
          };
        } catch (cacheErr) {
          // Corrupted or low-quality cache entry -> remove and retry cleanly
          try { fs.unlinkSync(cachedFile); } catch (_) {}
          lastError = cacheErr;
          continue;
        }
      }

      // 2) Enforce hard caps BEFORE making any paid/quota API call
      if (this.stats.apiGenerated >= this.maxImages) {
        this.stats.stoppedBy = `max-images (${this.maxImages})`;
        throw new BudgetCapError(`Reached --max-images cap (${this.maxImages}).`);
      }
      if (this.stats.neuronsUsed + perImgUsage.neurons > this.maxNeurons) {
        this.stats.stoppedBy = `daily-neuron-budget (${this.maxNeurons})`;
        throw new BudgetCapError(
          `Reached daily neuron cap (${this.stats.neuronsUsed.toFixed(1)} + ${perImgUsage.neurons.toFixed(1)} > ${this.maxNeurons}). Safe stop to stay inside Cloudflare free tier.`,
        );
      }

      // 3) Call provider API
      this.stats.totalAttempts += 1;
      try {
        const res = await this.provider.generateImage({
          prompt,
          aspectRatio: '1:1',
          seed,
          width: this.genSize,
          height: this.genSize,
          steps: this.steps,
        });
        this.stats.apiGenerated += 1;
        this.stats.neuronsUsed += res.neuronsUsed || perImgUsage.neurons;
        this.stats.overageUsdEquiv += res.overageUsd || perImgUsage.overageUsd;

        // Validate & post-process before trusting or caching permanently
        await validateRawImageBuffer(res.buffer, sharp);
        await this._saveRawToCache(cacheKey, res.buffer);

        const processed = await postProcessImage(res.buffer, {
          outputSize: this.outputSize,
          format: this.format,
          quality: this.quality,
        });
        if (processed.upscaled) this.stats.upscaledCount += 1;

        return {
          ok: true,
          fromCache: false,
          model: res.model || this.provider.model,
          promptVersion: IMAGE_PROMPT_VERSION,
          processed,
          cacheKey,
          attempt: attempt + 1,
        };
      } catch (err) {
        if (err.isQuotaExhausted || err.isBudgetCap) {
          this.stats.stoppedBy = err.isQuotaExhausted ? 'cloudflare-daily-quota' : 'budget-cap';
          throw err;
        }
        lastError = err;
        // Safety blocks and quality failures retry with modified prompt variant.
        if (err.isSafetyBlocked || err.isQualityFailure) {
          continue;
        }
        // Non-recoverable config errors (401/403/etc.) abort immediately.
        throw err;
      }
    }

    this.stats.failedSlots += 1;
    return {
      ok: false,
      error: lastError ? lastError.message : 'Failed quality checks after 3 attempts',
      model: this.provider.model,
      promptVersion: IMAGE_PROMPT_VERSION,
    };
  }
}

module.exports = {
  IMAGE_PROMPT_VERSION,
  DEFAULT_CLOUDFLARE_MODEL,
  DEFAULT_STEPS,
  DEFAULT_GEN_SIZE,
  DEFAULT_OUTPUT_SIZE,
  DEFAULT_DAILY_NEURON_BUDGET,
  DEFAULT_CACHE_DIR,
  MAX_PROMPT_ATTEMPTS,
  QuotaExhaustedError,
  SafetyBlockedError,
  BudgetCapError,
  QualityCheckError,
  loadEnvFile,
  estimateCloudflareNeurons,
  sanitizeDescriptor,
  buildProductImagePrompts,
  modifyPromptForAttempt,
  hashToSeed,
  buildCacheKey,
  getCloudflareConfig,
  createCloudflareProvider,
  getProvider,
  validateRawImageBuffer,
  postProcessImage,
  ImageGenSession,
};
