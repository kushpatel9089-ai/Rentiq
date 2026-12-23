#!/usr/bin/env node
'use strict';

/**
 * Safely updates ONLY title, shortName, description, specifications, specs,
 * tags, searchKeywords, and updatedAt on existing seeded Firestore products
 * (seedBatchId == "products-seed-2026-12").
 *
 * Preserves images, imageSource, imagePublicIds, pricing, stock, ratings, and bookings.
 *
 * Usage:
 *   node backend/tools/rename-seeded-products.js --dry-run
 *   node backend/tools/rename-seeded-products.js --env prod --commit --confirm-prod
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');
const { CATALOG_BY_CATEGORY_KEY } = require('./seed-products-data');
const { loadEnvFile } = require('./lib/imageGen');

const SEED_BATCH_ID = 'products-seed-2026-12';
const SEED_PROVIDER_NAME = 'Rentiq Official';
const DEFAULT_PROD_PROJECT_ID = 'rentiq-8220f';

function slugify(raw) {
  return String(raw || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .replace(/_+/g, '_');
}

function formatSpecsString(specsMap) {
  if (!specsMap || typeof specsMap !== 'object') return '';
  return Object.entries(specsMap)
    .map(([k, v]) => `${k}: ${v}`)
    .join(', ');
}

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

function parseArgs(argv) {
  const opts = { env: 'prod', commit: false, confirmProd: false };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === '--commit') opts.commit = true;
    else if (a === '--dry-run') opts.commit = false;
    else if (a === '--confirm-prod') opts.confirmProd = true;
    else if (a === '--env' && argv[i + 1]) opts.env = String(argv[++i]).toLowerCase();
  }
  return opts;
}

function resolveServiceAccountPath(env) {
  const raw =
    (env === 'prod'
      ? process.env.FIREBASE_PROD_SERVICE_ACCOUNT_PATH
      : process.env.FIREBASE_DEV_SERVICE_ACCOUNT_PATH) ||
    process.env.FIREBASE_SERVICE_ACCOUNT_PATH ||
    process.env.GOOGLE_APPLICATION_CREDENTIALS ||
    '';
  const cleaned = raw.trim().replace(/^["']|["']$/g, '');
  return cleaned ? path.resolve(cleaned) : '';
}

function decodeRestValue(val) {
  if (!val || typeof val !== 'object') return null;
  if ('stringValue' in val) return val.stringValue;
  if ('integerValue' in val) return Number(val.integerValue);
  if ('doubleValue' in val) return Number(val.doubleValue);
  if ('booleanValue' in val) return Boolean(val.booleanValue);
  if ('arrayValue' in val) return (val.arrayValue.values || []).map(decodeRestValue);
  if ('mapValue' in val) {
    const out = {};
    for (const [k, v] of Object.entries(val.mapValue.fields || {})) out[k] = decodeRestValue(v);
    return out;
  }
  return null;
}

async function fetchPublicSeededDocs(projectId) {
  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents:runQuery`;
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'products' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'seedBatchId' },
            op: 'EQUAL',
            value: { stringValue: SEED_BATCH_ID },
          },
        },
      },
    }),
  });
  if (!res.ok) throw new Error(`Public REST query failed (${res.status})`);
  const rows = await res.json();
  return rows
    .filter((r) => r.document)
    .map((r) => {
      const id = r.document.name.split('/').pop();
      const obj = { id };
      for (const [k, v] of Object.entries(r.document.fields || {})) obj[k] = decodeRestValue(v);
      return obj;
    });
}

function buildLookup() {
  const map = new Map();
  for (const [catKey, items] of Object.entries(CATALOG_BY_CATEGORY_KEY)) {
    items.forEach((item, idx) => {
      const nn = String(idx + 1).padStart(2, '0');
      map.set(`seed_${catKey}_${nn}`, { catKey, item });
    });
  }
  return map;
}

async function main() {
  loadEnvFile();
  const opts = parseArgs(process.argv.slice(2));
  console.log(`Rentiq Seeded Product Renamer | batch="${SEED_BATCH_ID}" | mode=${opts.commit ? 'COMMIT' : 'DRY-RUN'}`);

  if (opts.commit && opts.env === 'prod' && !opts.confirmProd) {
    throw new Error('Safety guard: pass --confirm-prod alongside --env prod --commit.');
  }

  let docs = [];
  let db = null;

  const saPath = resolveServiceAccountPath(opts.env);
  if (opts.commit || (saPath && fs.existsSync(saPath))) {
    if (!saPath || !fs.existsSync(saPath)) {
      throw new Error(`Service account file not found: ${saPath || '(unset)'}`);
    }
    const sa = JSON.parse(fs.readFileSync(saPath, 'utf8'));
    admin.initializeApp({ credential: admin.credential.cert(sa) });
    db = admin.firestore();
    const snap = await db.collection('products').where('seedBatchId', '==', SEED_BATCH_ID).get();
    docs = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
  } else {
    docs = await fetchPublicSeededDocs(process.env.FIREBASE_PROJECT_ID || DEFAULT_PROD_PROJECT_ID);
  }

  const lookup = buildLookup();
  const updates = [];
  const unmatched = [];

  for (const doc of docs.sort((a, b) => a.id.localeCompare(b.id))) {
    const entry = lookup.get(doc.id);
    if (!entry) {
      unmatched.push(doc.id);
      continue;
    }
    const { item } = entry;
    const categoryName = doc.categoryName || '';
    const city = doc.ownerLocation || '';
    const tags = [categoryName, SEED_PROVIDER_NAME, city, item.subType].filter(Boolean);
    const searchKeywords = buildSearchKeywords(item.title, categoryName, SEED_PROVIDER_NAME, [
      city,
      item.subType,
      ...Object.values(item.specifications || {}),
    ]);
    updates.push({
      id: doc.id,
      oldTitle: doc.title,
      newTitle: item.title,
      newShortName: item.shortName,
      description: item.description,
      specifications: item.specifications,
      specs: formatSpecsString(item.specifications),
      tags,
      searchKeywords,
    });
  }

  console.log(`Found ${docs.length} seeded doc(s) | Matched: ${updates.length} | Unmatched: ${unmatched.length}`);
  if (unmatched.length) console.log('Unmatched IDs:', unmatched.join(', '));

  console.table(
    updates.map((u) => ({
      id: u.id,
      oldTitle: u.oldTitle,
      newTitle: u.newTitle,
      shortName: u.newShortName,
    })),
  );

  if (!opts.commit) {
    console.log('\n[DRY-RUN COMPLETE] Zero Firestore writes were made.');
    console.log('To apply these 100 renames to live Firestore, run:');
    console.log('  node backend/tools/rename-seeded-products.js --env prod --commit --confirm-prod');
    return;
  }

  const nowIso = new Date().toISOString();
  const batch = db.batch();
  for (const u of updates) {
    batch.update(db.collection('products').doc(u.id), {
      title: u.newTitle,
      shortName: u.newShortName,
      description: u.description,
      specifications: u.specifications,
      specs: u.specs,
      tags: u.tags,
      searchKeywords: u.searchKeywords,
      updatedAt: nowIso,
    });
  }
  await batch.commit();
  console.log(`\n[COMMIT COMPLETE] Updated title, shortName, description, specifications, specs, tags & searchKeywords on ${updates.length} product(s). Images & pricing were untouched.`);
}

main().catch((err) => {
  console.error('\n[FAILED]', err.message || err);
  process.exit(1);
});
