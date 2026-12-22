#!/usr/bin/env node
'use strict';

/**
 * Rentiq Product Seeder — reads live categories from Firestore and seeds
 * 10 realistic rental products per active category.
 *
 * SAFETY DEFAULTS:
 *   - --dry-run is ON by default (writes NOTHING to Firestore or Storage).
 *   - Refuses to write unless --commit is explicitly passed.
 *   - Refuses to run --commit on --env prod unless --confirm-prod is also passed.
 *   - Deterministic IDs: seed_<categorySlug>_<01..10> (idempotent re-runs).
 *   - Every created document carries:
 *       seedBatchId: "products-seed-2026-12"
 *       isSeed: true
 *       isDemo: true
 *       createdBy: "seed-script"
 *   - --cleanup deletes ONLY docs matching seedBatchId == "products-seed-2026-12"
 *     plus any Cloudinary/Storage assets recorded in `imagePublicIds`.
 *
 * Zero secrets live in this file. Configure credentials via environment variables
 * (see backend/tools/README.md).
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const admin = require('firebase-admin');
const {
  CITIES,
  CATALOG_BY_CATEGORY_KEY,
  generateFallbackProducts,
} = require('./seed-products-data');
const {
  IMAGE_PROMPT_VERSION,
  DEFAULT_DAILY_NEURON_BUDGET,
  DEFAULT_GEN_SIZE,
  DEFAULT_OUTPUT_SIZE,
  loadEnvFile,
  buildProductImagePrompts,
  hashToSeed,
  buildCacheKey,
  modifyPromptForAttempt,
  getProvider,
  ImageGenSession,
} = require('./lib/imageGen');

const SEED_BATCH_ID = 'products-seed-2026-12';
const SEED_CREATED_BY = 'seed-script';
const SEED_PROVIDER_ID = 'PRV-SEED-RENTIQ';
const SEED_PROVIDER_NAME = 'Rentiq Official';
const SEED_PROVIDER_EMAIL = 'official-catalog@rentiq.in';
const DEFAULT_PROD_PROJECT_ID = 'rentiq-8220f';
const MAX_BATCH_OPS = 450; // Stay comfortably under Firestore's 500-op hard limit.
const PRODUCTS_PER_CATEGORY = 10;

// ---------------------------------------------------------------------------
// CLI argument parsing
// ---------------------------------------------------------------------------
function parseArgs(argv) {
  const opts = {
    env: 'dev',
    dryRun: true,
    commit: false,
    cleanup: false,
    confirmProd: false,
    skipImageVerify: false,
    generateImages: false,
    maxImages: Infinity,
    maxNeurons: Number(process.env.DAILY_NEURON_BUDGET || DEFAULT_DAILY_NEURON_BUDGET),
    onlyCategory: '',
    regenerate: '',
    concurrency: 2,
    imagesPerProduct: 3,
    imageFormat: 'jpeg',
    samplePerCat: 0,
    categoriesFile: '',
    serviceAccountPath: '',
    assetsDir: path.resolve(__dirname, 'seed-assets'),
  };

  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === '--dry-run') {
      opts.dryRun = true;
      opts.commit = false;
    } else if (a === '--commit') {
      opts.commit = true;
      opts.dryRun = false;
    } else if (a === '--cleanup') {
      opts.cleanup = true;
      opts.dryRun = false;
    } else if (a === '--confirm-prod') {
      opts.confirmProd = true;
    } else if (a === '--skip-image-verify') {
      opts.skipImageVerify = true;
    } else if (a === '--generate-images') {
      opts.generateImages = true;
    } else if (a === '--max-images' && argv[i + 1]) {
      opts.maxImages = Number(argv[++i]);
    } else if (a.startsWith('--max-images=')) {
      opts.maxImages = Number(a.slice('--max-images='.length));
    } else if (a === '--max-neurons' && argv[i + 1]) {
      opts.maxNeurons = Number(argv[++i]);
    } else if (a.startsWith('--max-neurons=')) {
      opts.maxNeurons = Number(a.slice('--max-neurons='.length));
    } else if (a === '--only-category' && argv[i + 1]) {
      opts.onlyCategory = String(argv[++i]).trim();
    } else if (a.startsWith('--only-category=')) {
      opts.onlyCategory = a.slice('--only-category='.length).trim();
    } else if (a === '--regenerate' && argv[i + 1]) {
      opts.regenerate = String(argv[++i]).trim();
    } else if (a.startsWith('--regenerate=')) {
      opts.regenerate = a.slice('--regenerate='.length).trim();
    } else if (a === '--concurrency' && argv[i + 1]) {
      opts.concurrency = Math.max(1, Math.min(6, Math.round(Number(argv[++i]) || 2)));
    } else if (a.startsWith('--concurrency=')) {
      opts.concurrency = Math.max(1, Math.min(6, Math.round(Number(a.slice('--concurrency='.length)) || 2)));
    } else if (a === '--images-per-product' && argv[i + 1]) {
      opts.imagesPerProduct = Math.max(1, Math.min(4, Math.round(Number(argv[++i]) || 3)));
    } else if (a.startsWith('--images-per-product=')) {
      opts.imagesPerProduct = Math.max(1, Math.min(4, Math.round(Number(a.slice('--images-per-product='.length)) || 3)));
    } else if (a === '--image-format' && argv[i + 1]) {
      opts.imageFormat = String(argv[++i]).trim().toLowerCase();
    } else if (a.startsWith('--image-format=')) {
      opts.imageFormat = a.slice('--image-format='.length).trim().toLowerCase();
    } else if (a === '--sample-per-cat' && argv[i + 1]) {
      opts.samplePerCat = Math.max(0, Math.round(Number(argv[++i]) || 0));
    } else if (a.startsWith('--sample-per-cat=')) {
      opts.samplePerCat = Math.max(0, Math.round(Number(a.slice('--sample-per-cat='.length)) || 0));
    } else if (a === '--env' && argv[i + 1]) {
      opts.env = String(argv[++i]).toLowerCase();
    } else if (a.startsWith('--env=')) {
      opts.env = a.slice('--env='.length).toLowerCase();
    } else if (a === '--categories-file' && argv[i + 1]) {
      opts.categoriesFile = path.resolve(argv[++i]);
    } else if (a === '--service-account' && argv[i + 1]) {
      opts.serviceAccountPath = path.resolve(argv[++i]);
    } else if (a === '--assets-dir' && argv[i + 1]) {
      opts.assetsDir = path.resolve(argv[++i]);
    } else if (a === '--help' || a === '-h') {
      console.log(`
Usage: node backend/tools/seed-products.js [options]

Options:
  --dry-run                  Preview all documents/prompts without writing (default)
  --env dev|prod             Target environment (default: dev)
  --commit                   Actually write provider, images, products & counts
  --confirm-prod             Required alongside --env prod --commit / --cleanup
  --cleanup                  Delete ONLY docs & uploaded images from ${SEED_BATCH_ID}
  --generate-images          Generate AI product images (Cloudflare Workers AI free tier)
  --max-images <N>           Hard cap on new AI API image calls for this run
  --max-neurons <N>          Daily neuron safety cap (default: ${DEFAULT_DAILY_NEURON_BUDGET})
  --only-category <slug|id>  Limit run to a single category slug or Firestore ID
  --regenerate <productId>   Force-regenerate images for one specific product ID
  --concurrency <N>          Parallel product workers for AI generation (default: 2, max: 6)
  --images-per-product <3|4> Number of view angles per product (default: 3)
  --image-format <jpeg|webp> Post-processed output format (default: jpeg)
  --sample-per-cat <N>       Only process first N products per category (e.g. 3 for review)
  --categories-file <path>   Read categories from local JSON snapshot (dry-run)
  --service-account <path>   Explicit Firebase service account JSON path
  --assets-dir <path>        Local images dir (default: backend/tools/seed-assets)
  --skip-image-verify        Skip HTTP 200 content-type verification pass
`);
      process.exit(0);
    }
  }

  if (!['dev', 'prod'].includes(opts.env)) {
    throw new Error(`Invalid --env "${opts.env}". Use "dev" or "prod".`);
  }
  if (!['jpeg', 'webp'].includes(opts.imageFormat)) {
    throw new Error(`Invalid --image-format "${opts.imageFormat}". Use "jpeg" or "webp".`);
  }
  if (opts.maxImages !== Infinity && (!Number.isFinite(opts.maxImages) || opts.maxImages < 0)) {
    throw new Error(`Invalid --max-images "${opts.maxImages}". Provide a non-negative integer.`);
  }
  if (!Number.isFinite(opts.maxNeurons) || opts.maxNeurons < 0) {
    throw new Error(`Invalid --max-neurons "${opts.maxNeurons}". Provide a non-negative number.`);
  }
  return opts;
}

// ---------------------------------------------------------------------------
// Helpers matching backend/app/services/pricing_service.py EXACTLY
// ---------------------------------------------------------------------------
function slugify(raw) {
  return String(raw || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .replace(/_+/g, '_');
}

function skuCode(slug, index1Based) {
  const short = slug.replace(/_/g, '').toUpperCase().slice(0, 6) || 'ITEM';
  return `SEED-${short}-${String(index1Based).padStart(2, '0')}`;
}

/**
 * Exact port of backend/app/services/pricing_service.py -> build_search_keywords().
 */
function buildSearchKeywords(title, categoryName = '', providerName = '', tags = []) {
  const rawParts = [title, categoryName, providerName, ...(tags || [])];
  const tokens = new Set();
  for (const part of rawParts) {
    const words = String(part || '').toLowerCase().replace(/-/g, ' ').split(/\s+/);
    for (const word of words) {
      const cleaned = word.replace(/[^a-z0-9]/g, '');
      if (cleaned.length >= 2) {
        const maxLen = Math.min(cleaned.length, 15);
        for (let end = 2; end <= maxLen; end += 1) {
          tokens.add(cleaned.slice(0, end));
        }
      }
    }
  }
  return Array.from(tokens).sort().slice(0, 80);
}

function formatSpecsString(specsMap) {
  if (!specsMap || typeof specsMap !== 'object') return '';
  return Object.entries(specsMap)
    .map(([k, v]) => `${k}: ${v}`)
    .join(', ');
}

function resolveCatalogItemsForCategory(cat) {
  const key = slugify(cat.name);
  if (CATALOG_BY_CATEGORY_KEY[key]) {
    return {
      key,
      source: 'curated',
      items: CATALOG_BY_CATEGORY_KEY[key].slice(0, PRODUCTS_PER_CATEGORY),
    };
  }
  // Fuzzy match common variants (e.g. extra spaces, singular/plural)
  for (const [candidateKey, items] of Object.entries(CATALOG_BY_CATEGORY_KEY)) {
    if (key.includes(candidateKey) || candidateKey.includes(key)) {
      return {
        key,
        source: `curated-fuzzy(${candidateKey})`,
        items: items.slice(0, PRODUCTS_PER_CATEGORY),
      };
    }
  }
  return {
    key,
    source: 'fallback-generic',
    items: generateFallbackProducts(cat.name, cat.maxDailyRate, cat.minDepositMultiplier),
  };
}

function validatePricing(item, cat) {
  const errors = [];
  if (!Number.isInteger(item.pricePerDay) || item.pricePerDay < 1) {
    errors.push(`pricePerDay must be integer >= 1 (got ${item.pricePerDay})`);
  }
  if (!Number.isInteger(item.pricePerWeek) || item.pricePerWeek >= 7 * item.pricePerDay) {
    errors.push(`pricePerWeek (${item.pricePerWeek}) must be < 7 * pricePerDay (${7 * item.pricePerDay})`);
  }
  if (!Number.isInteger(item.pricePerMonth) || item.pricePerMonth >= 4 * item.pricePerWeek) {
    errors.push(`pricePerMonth (${item.pricePerMonth}) must be < 4 * pricePerWeek (${4 * item.pricePerWeek})`);
  }
  if (!Number.isInteger(item.depositAmount) || item.depositAmount < 0) {
    errors.push(`depositAmount must be integer >= 0 (got ${item.depositAmount})`);
  }
  if (cat.maxDailyRate && Number(cat.maxDailyRate) > 0 && item.pricePerDay > Number(cat.maxDailyRate)) {
    errors.push(`pricePerDay (${item.pricePerDay}) exceeds category maxDailyRate (${cat.maxDailyRate})`);
  }
  return errors;
}

// ---------------------------------------------------------------------------
// Firebase initialization (Admin SDK for commits/cleanup; public REST fallback for dry-run)
// ---------------------------------------------------------------------------
function resolveServiceAccountPath(opts) {
  const envVar =
    opts.env === 'prod'
      ? process.env.FIREBASE_PROD_SERVICE_ACCOUNT_PATH
      : process.env.FIREBASE_DEV_SERVICE_ACCOUNT_PATH;
  const raw =
    opts.serviceAccountPath ||
    envVar ||
    process.env.FIREBASE_SERVICE_ACCOUNT_PATH ||
    process.env.GOOGLE_APPLICATION_CREDENTIALS ||
    '';
  const cleaned = raw.trim().replace(/^["']|["']$/g, '');
  return cleaned ? path.resolve(cleaned) : '';
}

function tryInitAdmin(opts) {
  if (process.env.FIRESTORE_EMULATOR_HOST) {
    const projectId =
      process.env.FIREBASE_PROJECT_ID ||
      (opts.env === 'dev' ? 'demo-rentiq' : DEFAULT_PROD_PROJECT_ID);
    admin.initializeApp({ projectId });
    return { db: admin.firestore(), projectId, mode: `emulator(${process.env.FIRESTORE_EMULATOR_HOST})` };
  }

  const rawJsonEnv =
    opts.env === 'prod'
      ? process.env.FIREBASE_PROD_SERVICE_ACCOUNT_JSON
      : process.env.FIREBASE_DEV_SERVICE_ACCOUNT_JSON;
  const rawJson = rawJsonEnv || process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '';
  if (rawJson.trim()) {
    const sa = JSON.parse(rawJson);
    admin.initializeApp({ credential: admin.credential.cert(sa) });
    return { db: admin.firestore(), projectId: sa.project_id, mode: `service-account-env(${sa.client_email})` };
  }

  const saPath = resolveServiceAccountPath(opts);
  if (saPath) {
    if (!fs.existsSync(saPath)) {
      throw new Error(`Service account file not found: ${saPath}`);
    }
    const sa = JSON.parse(fs.readFileSync(saPath, 'utf8'));
    if (!sa.client_email || !sa.private_key) {
      throw new Error(`Invalid service account JSON at ${saPath}`);
    }
    admin.initializeApp({ credential: admin.credential.cert(sa) });
    return { db: admin.firestore(), projectId: sa.project_id, mode: `service-account-file(${sa.client_email})` };
  }

  return null;
}

function decodeFirestoreRestValue(val) {
  if (!val || typeof val !== 'object') return null;
  if ('stringValue' in val) return val.stringValue;
  if ('integerValue' in val) return Number(val.integerValue);
  if ('doubleValue' in val) return Number(val.doubleValue);
  if ('booleanValue' in val) return Boolean(val.booleanValue);
  if ('nullValue' in val) return null;
  if ('arrayValue' in val) return (val.arrayValue.values || []).map(decodeFirestoreRestValue);
  if ('mapValue' in val) {
    const out = {};
    for (const [k, v] of Object.entries(val.mapValue.fields || {})) {
      out[k] = decodeFirestoreRestValue(v);
    }
    return out;
  }
  return null;
}

async function fetchPublicCategoriesViaRest(projectId) {
  const docs = [];
  let pageToken = '';
  do {
    const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/categories?pageSize=100${pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : ''}`;
    const res = await fetch(url);
    if (!res.ok) {
      throw new Error(`Public Firestore REST read failed (${res.status}) for ${projectId}/categories`);
    }
    const json = await res.json();
    for (const d of json.documents || []) {
      const id = d.name.split('/').pop();
      const obj = { id };
      for (const [k, v] of Object.entries(d.fields || {})) {
        obj[k] = decodeFirestoreRestValue(v);
      }
      docs.push(obj);
    }
    pageToken = json.nextPageToken || '';
  } while (pageToken);
  return docs;
}

async function countPublicLiveProductsViaRest(projectId) {
  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents:runQuery`;
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'products' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'status' },
            op: 'EQUAL',
            value: { stringValue: 'live' },
          },
        },
        select: { fields: [{ fieldPath: 'categoryId' }, { fieldPath: 'categoryName' }] },
      },
    }),
  });
  if (!res.ok) return {};
  const rows = await res.json();
  const counts = {};
  for (const r of rows) {
    if (!r.document) continue;
    const catId = decodeFirestoreRestValue(r.document.fields?.categoryId);
    if (catId) counts[catId] = (counts[catId] || 0) + 1;
  }
  return counts;
}

// ---------------------------------------------------------------------------
// Image pipeline: Local folder -> Unsplash/Pexels API -> Neutral Placeholder
// Uploaded to Cloudinary (matching backend/app/services/cloudinary_service.py)
// ---------------------------------------------------------------------------
function getCloudinaryConfig() {
  const cloudName = (process.env.CLOUDINARY_CLOUD_NAME || '').trim();
  const apiKey = (process.env.CLOUDINARY_API_KEY || '').trim();
  const apiSecret = (process.env.CLOUDINARY_API_SECRET || '').trim();
  if (!cloudName || !apiKey || !apiSecret) return null;
  return { cloudName, apiKey, apiSecret };
}

function buildNeutralPlaceholderSvg(title, categoryName, variantIndex) {
  const palettes = [
    ['#EEF2FF', '#1945E6', '#0B1F5C'],
    ['#E9D9FD', '#8A2BE1', '#283C80'],
    ['#E0F8EA', '#169150', '#041034'],
    ['#FFE1D9', '#FF5733', '#041034'],
  ];
  const [bg, accent, ink] = palettes[variantIndex % palettes.length];
  const safeTitle = String(title).replace(/[&<>'"]/g, '').slice(0, 38);
  const safeCat = String(categoryName).replace(/[&<>'"]/g, '').slice(0, 30);
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="900" viewBox="0 0 1200 900">
  <rect width="1200" height="900" fill="${bg}"/>
  <circle cx="600" cy="390" r="190" fill="#FFFFFF" opacity="0.72"/>
  <circle cx="600" cy="390" r="120" fill="${accent}" opacity="0.14"/>
  <rect x="520" y="330" width="160" height="120" rx="22" fill="none" stroke="${accent}" stroke-width="10"/>
  <circle cx="600" cy="390" r="24" fill="${accent}" opacity="0.85"/>
  <text x="600" y="650" text-anchor="middle" font-family="Inter, Arial, sans-serif" font-size="38" font-weight="700" fill="${ink}">${safeTitle}</text>
  <text x="600" y="704" text-anchor="middle" font-family="Inter, Arial, sans-serif" font-size="24" font-weight="500" fill="${accent}">${safeCat} • Photo ${variantIndex + 1} (Placeholder)</text>
</svg>`;
}

async function fetchOptionalApiImages(queries, desiredCount) {
  const unsplashKey = (process.env.UNSPLASH_ACCESS_KEY || '').trim();
  const pexelsKey = (process.env.PEXELS_API_KEY || '').trim();
  const results = [];
  const seen = new Set();

  if (unsplashKey) {
    for (const q of queries) {
      if (results.length >= desiredCount) break;
      const url = `https://api.unsplash.com/search/photos?query=${encodeURIComponent(q)}&per_page=2&orientation=landscape`;
      try {
        const res = await fetch(url, {
          headers: { Authorization: `Client-ID ${unsplashKey}` },
        });
        if (!res.ok) continue;
        const json = await res.json();
        for (const p of json.results || []) {
          if (results.length >= desiredCount || seen.has(p.id)) continue;
          seen.add(p.id);
          const rawUrl = `${p.urls?.raw || p.urls?.regular}&w=1600&q=85&fm=jpg&fit=max`;
          results.push({
            source: 'unsplash',
            remoteUrl: rawUrl,
            credit: {
              source: 'unsplash',
              photoId: p.id,
              photographer: p.user?.name || 'Unsplash Creator',
              profileUrl: p.user?.links?.html || 'https://unsplash.com',
              photoUrl: p.links?.html || 'https://unsplash.com',
            },
          });
        }
      } catch (_) {}
    }
  } else if (pexelsKey) {
    for (const q of queries) {
      if (results.length >= desiredCount) break;
      const url = `https://api.pexels.com/v1/search?query=${encodeURIComponent(q)}&per_page=2&orientation=landscape`;
      try {
        const res = await fetch(url, {
          headers: { Authorization: pexelsKey },
        });
        if (!res.ok) continue;
        const json = await res.json();
        for (const p of json.photos || []) {
          if (results.length >= desiredCount || seen.has(p.id)) continue;
          seen.add(p.id);
          results.push({
            source: 'pexels',
            remoteUrl: p.src?.large2x || p.src?.large,
            credit: {
              source: 'pexels',
              photoId: String(p.id),
              photographer: p.photographer || 'Pexels Creator',
              profileUrl: p.photographer_url || 'https://www.pexels.com',
              photoUrl: p.url || 'https://www.pexels.com',
            },
          });
        }
      } catch (_) {}
    }
  }
  return results;
}

async function maybeResizeBuffer(buf) {
  try {
    // Optional dependency: if user ran `npm install sharp` inside backend/tools
    const sharp = require('sharp');
    return await sharp(buf)
      .rotate()
      .resize({ width: 1600, height: 1600, fit: 'inside', withoutEnlargement: true })
      .jpeg({ quality: 85, mozjpeg: true })
      .toBuffer();
  } catch (_) {
    return buf;
  }
}

async function uploadBufferToCloudinary(buffer, filename, folder, cloudCfg) {
  const timestamp = Math.floor(Date.now() / 1000);
  const publicIdBase = filename.replace(/\.[^.]+$/, '');
  const paramsToSign = `folder=${folder}&overwrite=true&public_id=${publicIdBase}&timestamp=${timestamp}${cloudCfg.apiSecret}`;
  const signature = crypto.createHash('sha1').update(paramsToSign).digest('hex');

  const form = new FormData();
  const mimeType = filename.endsWith('.svg')
    ? 'image/svg+xml'
    : filename.endsWith('.webp')
      ? 'image/webp'
      : 'image/jpeg';
  form.append('file', new Blob([buffer], { type: mimeType }), filename);
  form.append('api_key', cloudCfg.apiKey);
  form.append('timestamp', String(timestamp));
  form.append('folder', folder);
  form.append('public_id', publicIdBase);
  form.append('overwrite', 'true');
  form.append('signature', signature);

  const res = await fetch(`https://api.cloudinary.com/v1_1/${cloudCfg.cloudName}/image/upload`, {
    method: 'POST',
    body: form,
  });
  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Cloudinary upload failed (${res.status}): ${errText.slice(0, 200)}`);
  }
  const data = await res.json();
  return { url: data.secure_url, publicId: data.public_id };
}

async function deleteCloudinaryPublicId(publicId, cloudCfg) {
  const timestamp = Math.floor(Date.now() / 1000);
  const paramsToSign = `invalidate=true&public_id=${publicId}&timestamp=${timestamp}${cloudCfg.apiSecret}`;
  const signature = crypto.createHash('sha1').update(paramsToSign).digest('hex');

  const form = new FormData();
  form.append('public_id', publicId);
  form.append('invalidate', 'true');
  form.append('api_key', cloudCfg.apiKey);
  form.append('timestamp', String(timestamp));
  form.append('signature', signature);

  const res = await fetch(`https://api.cloudinary.com/v1_1/${cloudCfg.cloudName}/image/destroy`, {
    method: 'POST',
    body: form,
  });
  return res.ok;
}

async function verifyImageUrl(url) {
  try {
    const res = await fetch(url, { method: 'HEAD' });
    const ct = (res.headers.get('content-type') || '').toLowerCase();
    return res.ok && ct.startsWith('image/');
  } catch (_) {
    return false;
  }
}

async function resolveProductImages({
  productId,
  categorySlug,
  productSlug,
  item,
  categoryName,
  assetsDir,
  cloudCfg,
  commit,
  skipVerify,
}) {
  const folder = `products/${SEED_PROVIDER_ID}`;
  const localDir = path.join(assetsDir, categorySlug, productSlug);
  const localFiles = fs.existsSync(localDir)
    ? fs
        .readdirSync(localDir)
        .filter((f) => /\.(jpe?g|png|webp)$/i.test(f))
        .sort()
        .slice(0, 4)
    : [];

  const urls = [];
  const publicIds = [];
  const credits = [];
  let placeholderCount = 0;

  // 1) Local owned assets
  if (localFiles.length > 0) {
    for (let i = 0; i < localFiles.length; i += 1) {
      const fPath = path.join(localDir, localFiles[i]);
      if (commit && cloudCfg) {
        const raw = fs.readFileSync(fPath);
        const compressed = await maybeResizeBuffer(raw);
        const uploaded = await uploadBufferToCloudinary(
          compressed,
          `${productId}_${i + 1}.jpg`,
          folder,
          cloudCfg,
        );
        urls.push(uploaded.url);
        publicIds.push(uploaded.publicId);
      } else {
        urls.push(`local://${path.relative(process.cwd(), fPath)}`);
      }
      credits.push({ source: 'local-asset', file: localFiles[i] });
    }
  }

  // 2) Official Unsplash / Pexels API for remaining slots (up to 3 total)
  const desiredTotal = Math.max(3, localFiles.length);
  if (urls.length < desiredTotal && (process.env.UNSPLASH_ACCESS_KEY || process.env.PEXELS_API_KEY)) {
    const apiMatches = await fetchOptionalApiImages(item.imageQueries || [], desiredTotal - urls.length);
    for (let i = 0; i < apiMatches.length; i += 1) {
      const match = apiMatches[i];
      if (commit && cloudCfg) {
        const dl = await fetch(match.remoteUrl);
        if (!dl.ok) continue;
        const arr = Buffer.from(await dl.arrayBuffer());
        const compressed = await maybeResizeBuffer(arr);
        const uploaded = await uploadBufferToCloudinary(
          compressed,
          `${productId}_${urls.length + 1}.jpg`,
          folder,
          cloudCfg,
        );
        urls.push(uploaded.url);
        publicIds.push(uploaded.publicId);
      } else {
        urls.push(match.remoteUrl);
      }
      credits.push(match.credit);
    }
  }

  // 3) Neutral clean SVG placeholders for any missing slots (to reach 3 images)
  while (urls.length < 3) {
    const idx = urls.length;
    placeholderCount += 1;
    if (commit && cloudCfg) {
      const svg = buildNeutralPlaceholderSvg(item.title, categoryName, idx);
      const uploaded = await uploadBufferToCloudinary(
        Buffer.from(svg, 'utf8'),
        `${productId}_placeholder_${idx + 1}.svg`,
        folder,
        cloudCfg,
      );
      urls.push(uploaded.url);
      publicIds.push(uploaded.publicId);
    } else {
      urls.push(`placeholder://${categorySlug}/${productSlug}_${idx + 1}.svg`);
    }
    credits.push({ source: 'placeholder-svg', note: 'Replace with owned product photo' });
  }

  // Verify HTTP 200 + image/* on real HTTPS URLs when committing
  if (commit && !skipVerify) {
    for (const u of urls) {
      if (!u.startsWith('https://')) continue;
      const ok = await verifyImageUrl(u);
      if (!ok) {
        console.warn(`  [WARN] Image verification failed for ${productId}: ${u}`);
      }
    }
  }

  return { urls, publicIds, credits, placeholderCount };
}

// ---------------------------------------------------------------------------
// Batched Firestore helper (<= 450 ops per batch)
// ---------------------------------------------------------------------------
async function commitOpsInBatches(db, ops) {
  let done = 0;
  for (let i = 0; i < ops.length; i += MAX_BATCH_OPS) {
    const slice = ops.slice(i, i + MAX_BATCH_OPS);
    const batch = db.batch();
    for (const op of slice) {
      if (op.type === 'set') batch.set(op.ref, op.data, op.options || {});
      else if (op.type === 'update') batch.update(op.ref, op.data);
      else if (op.type === 'delete') batch.delete(op.ref);
    }
    await batch.commit();
    done += slice.length;
    console.log(`  Committed batch: ${done}/${ops.length} operations`);
  }
}

// ---------------------------------------------------------------------------
// Cleanup mode: removes ONLY docs & images created by this seedBatchId
// ---------------------------------------------------------------------------
async function runCleanup(opts, adminCtx) {
  if (opts.env === 'prod' && !opts.confirmProd) {
    throw new Error('Refusing --cleanup on --env prod without --confirm-prod.');
  }
  if (!adminCtx) {
    throw new Error('Admin SDK credentials (or FIRESTORE_EMULATOR_HOST) are required for --cleanup.');
  }

  const { db, projectId, mode } = adminCtx;
  console.log(`\n[CLEANUP] Target: ${projectId} (${mode}), batchId="${SEED_BATCH_ID}"`);

  const prodSnap = await db.collection('products').where('seedBatchId', '==', SEED_BATCH_ID).get();
  const provSnap = await db.collection('providers').where('seedBatchId', '==', SEED_BATCH_ID).get();

  const cloudCfg = getCloudinaryConfig();
  const ops = [];
  let deletedImages = 0;
  const affectedCategoryIds = new Set();

  for (const doc of prodSnap.docs) {
    const data = doc.data();
    if (data.categoryId) affectedCategoryIds.add(data.categoryId);
    for (const pubId of data.imagePublicIds || []) {
      if (cloudCfg) {
        const ok = await deleteCloudinaryPublicId(pubId, cloudCfg);
        if (ok) deletedImages += 1;
      }
    }
    ops.push({ type: 'delete', ref: doc.ref });
  }

  for (const doc of provSnap.docs) {
    ops.push({ type: 'delete', ref: doc.ref });
  }

  console.log(`Found ${prodSnap.size} seeded products and ${provSnap.size} seeded provider(s) to remove.`);
  if (ops.length === 0) {
    console.log('Nothing to clean up.');
    return;
  }

  await commitOpsInBatches(db, ops);

  // Recompute `count` on affected categories cleanly
  if (affectedCategoryIds.size > 0) {
    const countOps = [];
    for (const catId of affectedCategoryIds) {
      const remaining = await db.collection('products').where('categoryId', '==', catId).get();
      countOps.push({
        type: 'update',
        ref: db.collection('categories').doc(catId),
        data: { count: remaining.size, updatedAt: new Date().toISOString() },
      });
    }
    await commitOpsInBatches(db, countOps);
  }

  console.log(
    `Cleanup complete: deleted ${prodSnap.size} products, ${provSnap.size} provider(s), and ${deletedImages} Cloudinary asset(s).`,
  );
  if (!cloudCfg) {
    console.log('  Note: CLOUDINARY_* env vars not set; skipped remote Cloudinary image deletion.');
  }
}

// ---------------------------------------------------------------------------
// Bounded concurrency runner + AI image generation workflow
// ---------------------------------------------------------------------------
async function runWithConcurrency(items, concurrency, workerFn, shouldStop) {
  let cursor = 0;
  async function worker() {
    while (cursor < items.length) {
      if (shouldStop && shouldStop()) return;
      const idx = cursor;
      cursor += 1;
      await workerFn(items[idx], idx);
    }
  }
  const workers = Array.from({ length: Math.min(concurrency, items.length || 1) }, () => worker());
  await Promise.all(workers);
}

function hasValidAiImages(existingDoc, minCount) {
  if (!existingDoc || existingDoc.imageSource !== 'ai-generated') return false;
  const imgs = Array.isArray(existingDoc.images) ? existingDoc.images : [];
  if (imgs.length < minCount) return false;
  return imgs.every((u) => typeof u === 'string' && u.startsWith('https://') && !/\.svg(\?|$)/i.test(u));
}

async function runAiImageWorkflow({ opts, activeCategories, adminCtx, cloudCfg, providerDoc, nowIso }) {
  const provider = getProvider();
  const perImg = provider.estimateUsage({
    width: DEFAULT_GEN_SIZE,
    height: DEFAULT_GEN_SIZE,
    steps: provider.defaultSteps,
  });

  // Load existing seeded docs (only when Admin SDK is available) for resumable skipping
  const existingDocsById = {};
  if (adminCtx) {
    const snap = await adminCtx.db.collection('products').where('seedBatchId', '==', SEED_BATCH_ID).get();
    for (const d of snap.docs) {
      existingDocsById[d.id] = d.data();
    }
  }

  // Build target task list honoring --only-category, --sample-per-cat, and --regenerate
  const targets = [];
  for (let cIdx = 0; cIdx < activeCategories.length; cIdx += 1) {
    const cat = activeCategories[cIdx];
    const catSlug = slugify(cat.name) || cat.id.toLowerCase();
    const { items } = resolveCatalogItemsForCategory(cat);
    const limit = opts.samplePerCat > 0 ? Math.min(opts.samplePerCat, items.length) : items.length;

    for (let i = 0; i < limit; i += 1) {
      const item = items[i];
      const nn = String(i + 1).padStart(2, '0');
      const productId = `seed_${catSlug}_${nn}`;
      if (opts.regenerate && productId !== opts.regenerate) continue;

      const prompts = buildProductImagePrompts(item, cat.name, opts.imagesPerProduct);
      const city = CITIES[(cIdx * 3 + i) % CITIES.length];
      targets.push({
        productId,
        cat,
        catSlug,
        item,
        city,
        indexInCat: i,
        prompts,
        existing: existingDocsById[productId] || null,
      });
    }
  }

  if (opts.regenerate && targets.length === 0) {
    throw new Error(`Product "${opts.regenerate}" not found in selected categories.`);
  }

  const skippedAlreadyAi = [];
  const pending = [];
  for (const t of targets) {
    if (!opts.regenerate && hasValidAiImages(t.existing, opts.imagesPerProduct)) {
      skippedAlreadyAi.push(t.productId);
    } else {
      pending.push(t);
    }
  }

  console.log('--- AI IMAGE GENERATION PLAN ---');
  console.log(`Provider: ${provider.name} | Model: ${provider.model} | Steps: ${perImg.steps}`);
  console.log(`Output: ${DEFAULT_GEN_SIZE}x${DEFAULT_GEN_SIZE} -> sharp upscale/pad to ${DEFAULT_OUTPUT_SIZE}x${DEFAULT_OUTPUT_SIZE} ${opts.imageFormat.toUpperCase()} (q85)`);
  console.log(`Images/product: ${opts.imagesPerProduct} | Concurrency: ${opts.concurrency} | Prompt version: ${IMAGE_PROMPT_VERSION}`);
  console.log(`Targets matched: ${targets.length} | Already AI-generated (skipped): ${skippedAlreadyAi.length} | Pending: ${pending.length}`);
  console.log(`Per-image neurons: ${perImg.neurons} (ref overage: $${perImg.overageUsd.toFixed(5)}) | Daily free cap: 10,000 Neurons (script buffer cap: ${opts.maxNeurons})`);

  const totalPendingImages = pending.length * opts.imagesPerProduct;
  const estMaxApiImages = Math.min(totalPendingImages, opts.maxImages);
  const estTotalNeurons = totalPendingImages * perImg.neurons;
  const estFreeDays = opts.maxNeurons > 0 ? Math.ceil(estTotalNeurons / opts.maxNeurons) : 1;
  const estOverageUsd = (estTotalNeurons / 1000) * 0.011;

  console.log(`Total pending image slots: ${totalPendingImages} | Run --max-images cap: ${opts.maxImages === Infinity ? 'none' : opts.maxImages}`);
  console.log(`Estimated full run: ${estTotalNeurons.toFixed(1)} Neurons (~${estFreeDays} free daily run(s) at ${opts.maxNeurons}/day) | Free tier cost: $0.00 (paid overage equiv: $${estOverageUsd.toFixed(2)})\n`);

  // DRY-RUN: print exact prompt for every pending image and generate NOTHING
  if (!opts.commit) {
    const cacheDir = path.resolve(__dirname, '.image-cache');
    let cachedCount = 0;
    console.log('--- EXACT PROMPTS (DRY-RUN — NO IMAGES GENERATED) ---');
    for (const t of pending) {
      console.log(`\n[${t.productId}] ${t.item.title} (${t.cat.name})`);
      for (const p of t.prompts) {
        const seed = hashToSeed(`${t.productId}|v${p.viewIndex}|a0|`);
        const promptAttempt0 = modifyPromptForAttempt(p.prompt, 0);
        const key = buildCacheKey({
          provider: provider.name,
          model: provider.model,
          prompt: promptAttempt0,
          width: DEFAULT_GEN_SIZE,
          height: DEFAULT_GEN_SIZE,
          steps: perImg.steps,
          seed,
        });
        const hit = !opts.regenerate && fs.existsSync(path.join(cacheDir, `${key}.png`));
        if (hit) cachedCount += 1;
        console.log(`  (${p.viewIndex + 1}) [${p.viewKey}]${hit ? ' [CACHE HIT]' : ''} seed=${seed}`);
        console.log(`      ${p.prompt}`);
      }
    }
    console.log(`\n[DRY-RUN COMPLETE] Cached locally: ${cachedCount}/${totalPendingImages} | Would call API for up to: ${Math.max(0, Math.min(totalPendingImages - cachedCount, estMaxApiImages))} image(s).`);
    console.log('Zero writes were made to Cloudflare, Cloudinary, or Firestore.');
    return;
  }

  // COMMIT: verify credentials & sharp upfront before spending any quota
  if (!provider.isConfigured()) {
    throw new Error(
      'Missing Cloudflare credentials. Set CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN in backend/.env or your shell.',
    );
  }
  if (!cloudCfg) {
    throw new Error(
      'Missing Cloudinary credentials (CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY, CLOUDINARY_API_SECRET).',
    );
  }
  if (pending.length === 0) {
    console.log('\nAll targeted products already have valid AI-generated images. Nothing to do.');
    return;
  }

  // Ensure Rentiq Official provider doc exists when seeding fresh items
  const hasNewProducts = pending.some((t) => !t.existing);
  if (hasNewProducts) {
    await adminCtx.db.collection('providers').doc(SEED_PROVIDER_ID).set(providerDoc, { merge: true });
  }

  const session = new ImageGenSession({
    provider,
    maxImages: opts.maxImages,
    maxNeurons: opts.maxNeurons,
    format: opts.imageFormat,
    quality: 85,
    outputSize: DEFAULT_OUTPUT_SIZE,
    genSize: DEFAULT_GEN_SIZE,
    steps: perImg.steps,
    bypassCache: Boolean(opts.regenerate),
    seedSalt: opts.regenerate ? String(Date.now()) : '',
  });

  const folder = `products/${SEED_PROVIDER_ID}`;
  const updatedProducts = [];
  const reviewProducts = [];
  const upscaledProducts = [];
  const verifyFailures = [];
  let stopRequested = false;
  let fatalError = null;
  let deletedOldAssets = 0;

  await runWithConcurrency(
    pending,
    opts.concurrency,
    async (t) => {
      if (stopRequested) return;
      const urls = [];
      const publicIds = [];
      const credits = [];
      let needsReview = false;
      let productUpscaled = false;

      for (const p of t.prompts) {
        if (stopRequested) return;
        let slotRes;
        try {
          slotRes = await session.generateProcessedSlot({
            productId: t.productId,
            viewIndex: p.viewIndex,
            basePrompt: p.prompt,
          });
        } catch (err) {
          if (err.isQuotaExhausted || err.isBudgetCap) {
            stopRequested = true;
            console.log(`\n[STOP] ${err.message}`);
            return;
          }
          fatalError = err;
          stopRequested = true;
          return;
        }

        if (!slotRes.ok) {
          needsReview = true;
          console.warn(`  [REVIEW] ${t.productId} view=${p.viewKey} failed after retries: ${slotRes.error}`);
          continue;
        }

        if (slotRes.processed.upscaled) productUpscaled = true;

        const filename = `${t.productId}_${p.viewIndex + 1}.${slotRes.processed.extension}`;
        const uploaded = await uploadBufferToCloudinary(
          slotRes.processed.buffer,
          filename,
          folder,
          cloudCfg,
        );

        if (!opts.skipImageVerify) {
          const ok = await verifyImageUrl(uploaded.url);
          if (!ok) {
            verifyFailures.push(`${t.productId}: ${uploaded.url}`);
            console.warn(`  [WARN] HTTP 200 image verify failed: ${t.productId} -> ${uploaded.url}`);
          }
        }

        urls.push(uploaded.url);
        publicIds.push(uploaded.publicId);
        credits.push({
          source: 'ai-generated',
          view: p.viewKey,
          model: slotRes.model,
          fromCache: slotRes.fromCache,
        });
        console.log(
          `  [OK] ${t.productId} [${p.viewKey}] ${slotRes.processed.originalWidth}x${slotRes.processed.originalHeight}` +
            ` -> ${slotRes.processed.width}x${slotRes.processed.height} ${slotRes.processed.format.toUpperCase()}` +
            ` (${Math.round(slotRes.processed.bytes / 1024)}KB)${slotRes.fromCache ? ' [cache]' : ''}`,
        );
      }

      if (urls.length === 0) {
        if (!stopRequested) {
          reviewProducts.push(t.productId);
          await adminCtx.db.collection('products').doc(t.productId).set(
            { imageNeedsReview: true, updatedAt: new Date().toISOString() },
            { merge: true },
          );
        }
        return;
      }

      if (productUpscaled) upscaledProducts.push(t.productId);
      if (needsReview || urls.length < t.prompts.length) {
        needsReview = true;
        reviewProducts.push(t.productId);
      }

      const generatedAt = new Date().toISOString();
      const imagePatch = {
        images: urls,
        imageUrl: urls[0],
        imagePublicIds: publicIds,
        imageCredits: credits,
        imageSource: 'ai-generated',
        imageModel: provider.model,
        imageGeneratedAt: generatedAt,
        imagePromptVersion: IMAGE_PROMPT_VERSION,
        imageNeedsReview: needsReview,
        updatedAt: generatedAt,
      };

      if (t.existing) {
        await adminCtx.db.collection('products').doc(t.productId).set(imagePatch, { merge: true });
      } else {
        const tags = [t.cat.name, SEED_PROVIDER_NAME, t.city, t.item.subType].filter(Boolean);
        const keywords = buildSearchKeywords(t.item.title, t.cat.name, SEED_PROVIDER_NAME, [
          t.city,
          t.item.subType,
          ...Object.values(t.item.specifications || {}),
        ]);
        await adminCtx.db.collection('products').doc(t.productId).set(
          {
            id: t.productId,
            title: t.item.title,
            shortName: t.item.shortName,
            sku: skuCode(t.catSlug, t.indexInCat + 1),
            description: t.item.description,
            categoryId: t.cat.id,
            categoryName: t.cat.name,
            providerId: SEED_PROVIDER_ID,
            providerName: SEED_PROVIDER_NAME,
            providerStatus: 'live',
            ownerLocation: t.city,
            condition: t.item.condition,
            specifications: t.item.specifications,
            specs: formatSpecsString(t.item.specifications),
            pricePerDay: t.item.pricePerDay,
            pricePerWeek: t.item.pricePerWeek,
            pricePerMonth: t.item.pricePerMonth,
            depositAmount: t.item.depositAmount,
            stock: t.item.stock,
            available: true,
            instantBooking: true,
            status: 'live',
            featured: false,
            rating: 0,
            reviewCount: 0,
            bookingCount: 0,
            isFlashSale: false,
            isTopValueDeal: false,
            blockedDates: [],
            bookedDates: [],
            tags,
            searchKeywords: keywords,
            ...imagePatch,
            isSeed: true,
            isDemo: true,
            seedBatchId: SEED_BATCH_ID,
            createdBy: SEED_CREATED_BY,
            createdAt: nowIso,
          },
          { merge: true },
        );
      }

      // Clean up replaced old placeholder SVG assets so Cloudinary stays tidy
      const oldPubIds = Array.isArray(t.existing?.imagePublicIds) ? t.existing.imagePublicIds : [];
      const newSet = new Set(publicIds);
      for (const oldId of oldPubIds) {
        if (!newSet.has(oldId)) {
          const ok = await deleteCloudinaryPublicId(oldId, cloudCfg);
          if (ok) deletedOldAssets += 1;
        }
      }

      updatedProducts.push(t.productId);
    },
    () => stopRequested,
  );

  // Refresh category counts if any brand-new product docs were created
  if (hasNewProducts && updatedProducts.length > 0) {
    const countOps = [];
    for (const cat of activeCategories) {
      const snap = await adminCtx.db.collection('products').where('categoryId', '==', cat.id).get();
      countOps.push({
        type: 'update',
        ref: adminCtx.db.collection('categories').doc(cat.id),
        data: { count: snap.size, updatedAt: new Date().toISOString() },
      });
    }
    await commitOpsInBatches(adminCtx.db, countOps);
  }

  console.log('\n--- AI IMAGE RUN SUMMARY ---');
  console.log(`Products updated: ${updatedProducts.length}`);
  console.log(`Products skipped (already AI): ${skippedAlreadyAi.length}`);
  console.log(`Products needing review: ${reviewProducts.length}${reviewProducts.length ? ` (${reviewProducts.join(', ')})` : ''}`);
  console.log(`Products upscaled (${DEFAULT_GEN_SIZE} -> ${DEFAULT_OUTPUT_SIZE}): ${upscaledProducts.length}`);
  console.log(`API images generated: ${session.stats.apiGenerated} | Cache hits: ${session.stats.cacheHits} | Failed slots: ${session.stats.failedSlots}`);
  console.log(`Old Cloudinary assets cleaned: ${deletedOldAssets} | HTTP verify failures: ${verifyFailures.length}`);
  console.log(`Estimated Neurons used: ${session.stats.neuronsUsed.toFixed(1)} | Free tier cost: $0.00 (overage equiv: $${session.stats.overageUsdEquiv.toFixed(4)})`);
  if (session.stats.stoppedBy) {
    console.log(`Stopped safely by: ${session.stats.stoppedBy}. Re-run the exact same command tomorrow after 00:00 UTC to resume!`);
  }
  if (fatalError) {
    throw fatalError;
  }
}

// ---------------------------------------------------------------------------
// Main seed / dry-run flow
// ---------------------------------------------------------------------------
async function main() {
  const envInfo = loadEnvFile();
  const opts = parseArgs(process.argv.slice(2));

  console.log('===================================================================');
  console.log(`Rentiq Product Seeder | batch="${SEED_BATCH_ID}" | env=${opts.env}`);
  console.log(`Mode: ${opts.cleanup ? 'CLEANUP' : opts.commit ? 'COMMIT (WRITES ENABLED)' : 'DRY-RUN (NO WRITES)'}${opts.generateImages ? ' + AI IMAGES' : ''}`);
  if (envInfo.loaded) {
    console.log(`Loaded .env: backend/.env (${envInfo.keysCount} unset var(s) populated)`);
  }
  console.log('REMINDER: Back up Firestore before running --commit on production:');
  console.log('  gcloud firestore export gs://<your-backup-bucket>/pre-seed-2026-12');
  console.log('===================================================================\n');

  if (opts.commit && opts.env === 'prod' && !opts.confirmProd) {
    throw new Error('Safety guard: pass --confirm-prod alongside --env prod --commit.');
  }

  const adminCtx = tryInitAdmin(opts);

  if (opts.cleanup) {
    await runCleanup(opts, adminCtx);
    return;
  }

  if (opts.commit && !adminCtx) {
    throw new Error(
      'Missing Firebase Admin credentials for --commit.\nSet FIREBASE_SERVICE_ACCOUNT_PATH or FIRESTORE_EMULATOR_HOST.',
    );
  }

  // Load categories from the real database (or snapshot file for offline dry-run)
  let rawCategories = [];
  let existingCountsByCat = {};
  let targetLabel = '';

  if (opts.categoriesFile) {
    rawCategories = JSON.parse(fs.readFileSync(opts.categoriesFile, 'utf8'));
    targetLabel = `local-file(${opts.categoriesFile})`;
  } else if (adminCtx) {
    const snap = await adminCtx.db.collection('categories').get();
    rawCategories = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
    const prodSnap = await adminCtx.db.collection('products').get();
    for (const p of prodSnap.docs) {
      const cid = p.data().categoryId;
      if (cid) existingCountsByCat[cid] = (existingCountsByCat[cid] || 0) + 1;
    }
    targetLabel = `${adminCtx.projectId} via ${adminCtx.mode}`;
  } else {
    const projectId = process.env.FIREBASE_PROJECT_ID || DEFAULT_PROD_PROJECT_ID;
    console.log(`No Admin credentials found; reading public categories from ${projectId} (read-only REST)...`);
    rawCategories = await fetchPublicCategoriesViaRest(projectId);
    existingCountsByCat = await countPublicLiveProductsViaRest(projectId);
    targetLabel = `${projectId} (read-only public REST)`;
  }

  rawCategories.sort((a, b) => Number(a.sortOrder ?? 999) - Number(b.sortOrder ?? 999));

  let activeCategories = rawCategories.filter((c) => (c.status || 'active') === 'active');
  const inactiveCategories = rawCategories.filter((c) => (c.status || 'active') !== 'active');

  if (opts.onlyCategory) {
    const filterKey = slugify(opts.onlyCategory);
    const matched = activeCategories.filter(
      (c) =>
        slugify(c.name) === filterKey ||
        String(c.id || '').toLowerCase() === opts.onlyCategory.toLowerCase(),
    );
    if (matched.length === 0) {
      const avail = activeCategories.map((c) => `${slugify(c.name)} (${c.id})`).join(', ');
      throw new Error(`No active category matched --only-category "${opts.onlyCategory}". Available: ${avail}`);
    }
    activeCategories = matched;
  }

  console.log(`Target: ${targetLabel}`);
  console.log(`Categories found: ${rawCategories.length} total (${activeCategories.length} selected active, ${inactiveCategories.length} inactive)`);
  if (inactiveCategories.length > 0) {
    console.log('Skipped inactive categories:', inactiveCategories.map((c) => `${c.name} (${c.id}, status=${c.status})`).join(', '));
  }
  const customCategories = activeCategories.filter((c) => /other|custom|misc/i.test(String(c.name || '')));
  if (customCategories.length > 0) {
    console.log('Custom/"Other" categories included:', customCategories.map((c) => `${c.name} (${c.id})`).join(', '));
  }

  const cloudCfg = getCloudinaryConfig();
  const nowIso = new Date().toISOString();
  const providerDoc = {
    id: SEED_PROVIDER_ID,
    ownerUid: SEED_PROVIDER_ID,
    businessName: SEED_PROVIDER_NAME,
    ownerName: 'Rentiq Catalog Team',
    email: SEED_PROVIDER_EMAIL,
    phone: '',
    category: 'Multi-Category',
    gstin: '24AAACR0000A1Z0',
    kycStatus: 'gstin_verified',
    status: 'live',
    rating: null,
    reviewCount: 0,
    listingsCount: activeCategories.length * PRODUCTS_PER_CATEGORY,
    totalOrders: 0,
    pickupZone: 'Pan-India (Demo Catalog)',
    serviceRadiusKm: 25,
    sameDayHandoff: false,
    commissionRate: 12,
    controls: {
      storefrontLive: true,
      autoApproveListings: false,
      featuredPartner: false,
      payoutsEnabled: false, // Safety: demo provider cannot request payouts
    },
    docs: { gstinCert: true, panCard: true, bankProof: false },
    bankAccount: {},
    isSeed: true,
    isDemo: true,
    seedBatchId: SEED_BATCH_ID,
    createdBy: SEED_CREATED_BY,
    createdAt: nowIso,
    updatedAt: nowIso,
  };

  if (opts.generateImages) {
    await runAiImageWorkflow({ opts, activeCategories, adminCtx, cloudCfg, providerDoc, nowIso });
    return;
  }

  const hasImageApi = Boolean(process.env.UNSPLASH_ACCESS_KEY || process.env.PEXELS_API_KEY);
  console.log(
    `Image pipeline: local(${fs.existsSync(opts.assetsDir) ? 'present' : 'missing'}) -> api(${
      process.env.UNSPLASH_ACCESS_KEY ? 'unsplash' : process.env.PEXELS_API_KEY ? 'pexels' : 'none'
    }) -> neutral SVG placeholders | Cloudinary upload: ${cloudCfg ? 'configured' : 'NOT configured'}\n`,
  );

  if (opts.commit && !cloudCfg) {
    throw new Error(
      'CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY, and CLOUDINARY_API_SECRET are required for --commit so images upload cleanly (matching Rentiq StorageService).',
    );
  }

  const plannedDocs = [];
  const summaryRows = [];
  const placeholderProducts = [];
  const validationErrors = [];

  for (let cIdx = 0; cIdx < activeCategories.length; cIdx += 1) {
    const cat = activeCategories[cIdx];
    const catSlug = slugify(cat.name) || cat.id.toLowerCase();
    const { source, items } = resolveCatalogItemsForCategory(cat);
    const beforeCount = existingCountsByCat[cat.id] || 0;

    if (items.length !== PRODUCTS_PER_CATEGORY) {
      validationErrors.push(`Category "${cat.name}" resolved ${items.length} products (expected ${PRODUCTS_PER_CATEGORY}).`);
    }

    for (let i = 0; i < items.length; i += 1) {
      const item = items[i];
      const nn = String(i + 1).padStart(2, '0');
      const productId = `seed_${catSlug}_${nn}`;
      const productSlug = slugify(item.shortName || item.title);
      const city = CITIES[(cIdx * 3 + i) % CITIES.length];

      const priceErrs = validatePricing(item, cat);
      for (const e of priceErrs) validationErrors.push(`${productId}: ${e}`);

      const imgRes = await resolveProductImages({
        productId,
        categorySlug: catSlug,
        productSlug,
        item,
        categoryName: cat.name,
        assetsDir: opts.assetsDir,
        cloudCfg,
        commit: opts.commit,
        skipVerify: opts.skipImageVerify,
      });

      if (imgRes.placeholderCount > 0) {
        placeholderProducts.push({
          id: productId,
          category: cat.name,
          title: item.title,
          placeholders: `${imgRes.placeholderCount}/${imgRes.urls.length}`,
        });
      }

      const tags = [cat.name, SEED_PROVIDER_NAME, city, item.subType].filter(Boolean);
      const keywords = buildSearchKeywords(item.title, cat.name, SEED_PROVIDER_NAME, [
        city,
        item.subType,
        ...Object.values(item.specifications || {}),
      ]);

      const docData = {
        id: productId,
        title: item.title,
        shortName: item.shortName,
        sku: skuCode(catSlug, i + 1),
        description: item.description,
        categoryId: cat.id,
        categoryName: cat.name,
        providerId: SEED_PROVIDER_ID,
        providerName: SEED_PROVIDER_NAME,
        providerStatus: 'live',
        ownerLocation: city,
        condition: item.condition,
        specifications: item.specifications,
        specs: formatSpecsString(item.specifications),
        pricePerDay: item.pricePerDay,
        pricePerWeek: item.pricePerWeek,
        pricePerMonth: item.pricePerMonth,
        depositAmount: item.depositAmount,
        stock: item.stock,
        available: true,
        instantBooking: true,
        status: 'live', // Required by firestore.rules & Flutter CatalogRepository
        featured: false,
        rating: 0, // Zero fake ratings
        reviewCount: 0,
        bookingCount: 0,
        isFlashSale: false,
        isTopValueDeal: false,
        blockedDates: [],
        bookedDates: [],
        tags,
        searchKeywords: keywords,
        images: imgRes.urls,
        imageUrl: imgRes.urls[0],
        imagePublicIds: imgRes.publicIds,
        imageCredits: imgRes.credits,
        isSeed: true,
        isDemo: true,
        seedBatchId: SEED_BATCH_ID,
        createdBy: SEED_CREATED_BY,
        // Note: Rentiq stores createdAt/updatedAt as ISO UTC strings across backend/admin
        // so Firestore orderBy('createdAt', desc) stays homogeneous with existing docs.
        createdAt: nowIso,
        updatedAt: nowIso,
      };

      plannedDocs.push({ id: productId, cat, data: docData });
    }

    summaryRows.push({
      categoryId: cat.id,
      category: cat.name,
      source,
      before: beforeCount,
      added: items.length,
      after: beforeCount + items.length,
      ok: items.length === PRODUCTS_PER_CATEGORY ? 'YES' : 'NO',
    });
  }

  if (validationErrors.length > 0) {
    console.error('\n[VALIDATION ERRORS]');
    for (const err of validationErrors) console.error(`  - ${err}`);
    throw new Error(`Aborting: ${validationErrors.length} validation error(s) found.`);
  }

  // Print summary table
  console.log('--- SUMMARY PER CATEGORY ---');
  console.table(summaryRows);

  // Print full product list for review
  console.log('\n--- FULL PRODUCT LIST ---');
  for (const cat of activeCategories) {
    const group = plannedDocs.filter((p) => p.cat.id === cat.id);
    console.log(`\n[${cat.name}] (${cat.id}, maxDay=₹${cat.maxDailyRate ?? 'n/a'}, minDep=₹${cat.minDepositMultiplier ?? 'n/a'})`);
    console.table(
      group.map((g) => ({
        id: g.id,
        title: g.data.title,
        city: g.data.ownerLocation,
        day: `₹${g.data.pricePerDay}`,
        week: `₹${g.data.pricePerWeek}`,
        month: `₹${g.data.pricePerMonth}`,
        deposit: `₹${g.data.depositAmount}`,
        stock: g.data.stock,
        cond: g.data.condition,
      })),
    );
  }

  console.log(`\nTotal products prepared: ${plannedDocs.length}`);
  console.log(`Products using placeholders: ${placeholderProducts.length}/${plannedDocs.length}`);
  if (!hasImageApi && placeholderProducts.length > 0) {
    console.log('  (Set UNSPLASH_ACCESS_KEY or PEXELS_API_KEY, or place photos under backend/tools/seed-assets/<cat>/<product>/ to replace placeholders.)');
  }

  if (!opts.commit) {
    console.log('\n[DRY-RUN COMPLETE] Zero writes were made to Firestore or Cloudinary.');
    console.log('When ready on dev/emulator, re-run with: --env dev --commit');
    return;
  }

  // Commit provider + products + category counts in Firestore batches
  const { db } = adminCtx;
  const ops = [
    {
      type: 'set',
      ref: db.collection('providers').doc(SEED_PROVIDER_ID),
      data: providerDoc,
      options: { merge: true },
    },
    ...plannedDocs.map((p) => ({
      type: 'set',
      ref: db.collection('products').doc(p.id),
      data: p.data,
      options: { merge: true },
    })),
  ];

  console.log(`\nWriting ${ops.length} documents (1 provider + ${plannedDocs.length} products) in batches...`);
  await commitOpsInBatches(db, ops);

  // Recalculate exact denormalized `count` on every active category
  const countOps = [];
  for (const cat of activeCategories) {
    const snap = await db.collection('products').where('categoryId', '==', cat.id).get();
    countOps.push({
      type: 'update',
      ref: db.collection('categories').doc(cat.id),
      data: { count: snap.size, updatedAt: new Date().toISOString() },
    });
  }
  await commitOpsInBatches(db, countOps);

  console.log('\n[COMMIT COMPLETE] Seed finished cleanly and idempotently.');
}

main().catch((err) => {
  console.error('\n[FAILED]', err.message || err);
  process.exit(1);
});
