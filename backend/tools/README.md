# Rentiq Product Seeder (`seed-products.js`)

Seeds **10 distinct, realistic rental products** into every active category in Firestore using deterministic IDs (`seed_<categorySlug>_<01..10>`), batch markers (`seedBatchId: "products-seed-2026-12"`, `isSeed: true`, `isDemo: true`, `createdBy: "seed-script"`), zero fake ratings/reviews/bookings, and full rollback via `--cleanup`.

## Prerequisites & Environment Variables

Never commit keys or `.env` files to git. Pass secrets via shell environment variables:

| Variable | Required For | Notes |
| --- | --- | --- |
| `FIRESTORE_EMULATOR_HOST` | Emulator dev runs | e.g. `127.0.0.1:8080` |
| `FIREBASE_DEV_SERVICE_ACCOUNT_PATH` | Dev project `--commit`/`--cleanup` | Path to dev Firebase service account JSON |
| `FIREBASE_PROD_SERVICE_ACCOUNT_PATH` | Prod `--commit`/`--cleanup` | Path to prod Firebase service account JSON (`rentiq-8220f`) |
| `FIREBASE_PROJECT_ID` | Optional override | Defaults to `rentiq-8220f` (prod/REST) or `demo-rentiq` (emulator) |
| `CLOUDINARY_CLOUD_NAME` | `--commit` | Required for product image uploads (Rentiq uses Cloudinary Free Tier, not Firebase Storage) |
| `CLOUDINARY_API_KEY` | `--commit` | Same Cloudinary project as Render backend |
| `CLOUDINARY_API_SECRET` | `--commit` | Used to sign uploads & delete assets on `--cleanup` |
| `IMAGE_GEN_PROVIDER` *(optional)* | `--generate-images` | Default `cloudflare` (free daily tier) |
| `CLOUDFLARE_ACCOUNT_ID` | `--generate-images --commit` | Cloudflare dashboard → Workers & Pages → Account ID |
| `CLOUDFLARE_API_TOKEN` | `--generate-images --commit` | Token with **Workers AI: Read** permission (no card needed) |
| `CLOUDFLARE_IMAGE_MODEL` *(optional)* | `--generate-images` | Default `@cf/black-forest-labs/flux-1-schnell` |
| `CLOUDFLARE_IMAGE_STEPS` *(optional)* | `--generate-images` | `1..8`, default `4` (~172.8 Neurons/img → ~55 free/day) |
| `DAILY_NEURON_BUDGET` *(optional)* | `--generate-images` | Default `9500` (500-neuron buffer under 10,000/day free limit) |
| `UNSPLASH_ACCESS_KEY` *(optional)* | Real stock images | Official Unsplash API (demo: 50 req/hr free) |

Put these in `backend/.env` (gitignored!) so you don't need to retype them in PowerShell. The script loads `backend/.env` automatically without overriding shell variables or printing secrets.

Install `sharp` once inside `backend/tools/` for auto-trim, 1:1 padding (`#F2F3F5`), `1024→1600` lanczos3 upscaling, EXIF stripping, and JPEG/WebP quality 85 compression:

```powershell
npm --prefix backend/tools install sharp
```

## AI Image Generation (`--generate-images`, 100% Free Tier)

Uses **Cloudflare Workers AI (`@cf/black-forest-labs/flux-1-schnell`)** — **10,000 free Neurons/day** (resets `00:00 UTC`, no credit card required).

- At `4` steps (`1024×1024`), each image uses `172.8` Neurons → **~55 free images/day** inside the `9,500` safety budget.
- Every original image is cached under `backend/tools/.image-cache/<hash>.png` (gitignored), so re-runs never burn quota twice.
- Products already saved with `imageSource: "ai-generated"` are automatically skipped on subsequent daily runs — making it 100% resumable across days.
- Old SVG placeholders on Cloudinary are deleted automatically after replacement succeeds.

### AI Workflow Commands

```powershell
# 1. Dry-run: print exact prompts, cache hits, neurons & free daily runs (writes NOTHING)
node backend/tools/seed-products.js --dry-run --generate-images --sample-per-cat 3

# 2. Sample run (first 3 products of one category, hard-capped at 9 images)
node backend/tools/seed-products.js --env prod --commit --confirm-prod --generate-images --only-category gaming_devices --max-images 9

# 3. Full resumable daily run (stops safely at 9,500 Neurons; re-run tomorrow after 00:00 UTC)
node backend/tools/seed-products.js --env prod --commit --confirm-prod --generate-images --concurrency 2

# 4. Regenerate one specific product with fresh seeds
node backend/tools/seed-products.js --env prod --commit --confirm-prod --generate-images --regenerate seed_gaming_devices_01

# 5. Optional WebP output or 4 images/product
node backend/tools/seed-products.js --env prod --commit --confirm-prod --generate-images --images-per-product 4 --image-format webp
```

Provenance fields written to each updated product (no API keys or raw prompts stored):
`imageSource: "ai-generated"`, `imageModel`, `imageGeneratedAt`, `imagePromptVersion`, `imageNeedsReview`.

*(Note: Without `--generate-images`, the script behaves identically to before.)*

## Image Precedence Order

1. **Local owned photos** placed in `backend/tools/seed-assets/<categorySlug>/<productSlug>/` (`.jpg`/`.png`/`.webp`, sorted alphabetically, max 4).
2. **Official APIs**: Unsplash (`UNSPLASH_ACCESS_KEY`) or Pexels (`PEXELS_API_KEY`) — photographer credits saved in `imageCredits`.
3. **Neutral SVG placeholders** (generated locally, uploaded to `products/PRV-SEED-RENTIQ/...`, listed in the run summary so you can replace them later).

## Commands

Run from repo root (`c:\Users\kushp\Desktop\Rentiq`):

```powershell
# 1. Dry-run (default — writes NOTHING; reads live categories via Admin SDK or public REST)
node backend/tools/seed-products.js --dry-run --env dev

# 2. Commit to local Firestore emulator / dev project
$env:FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080"
$env:CLOUDINARY_CLOUD_NAME = "<your-dev-cloud>"
$env:CLOUDINARY_API_KEY = "<your-dev-key>"
$env:CLOUDINARY_API_SECRET = "<your-dev-secret>"
node backend/tools/seed-products.js --env dev --commit

# 3. Verify cleanup on dev (deletes ONLY products-seed-2026-12 docs & uploaded Cloudinary assets)
node backend/tools/seed-products.js --env dev --cleanup

# 4. Production backup FIRST, then commit (ONLY after reviewing dev!)
gcloud firestore export gs://<your-backup-bucket>/pre-seed-2026-12
$env:FIREBASE_PROD_SERVICE_ACCOUNT_PATH = "C:\secure\rentiq-prod-sa.json"
node backend/tools/seed-products.js --env prod --commit --confirm-prod

# 5. Rollback production seeded catalog safely
node backend/tools/seed-products.js --env prod --cleanup --confirm-prod
```

## Managing / Hiding Seeded Products Later

- **Owner account created:** `providers/PRV-SEED-RENTIQ` (`"Rentiq Official"`, `kycStatus: "gstin_verified"`, `status: "live"`, **`payoutsEnabled: false`** so demo bookings cannot trigger payouts).
- **Hide/pause all seeded items at once:** filter `isDemo == true` (or `seedBatchId == "products-seed-2026-12"`) and set `status: "draft"` / `available: false`, or remove them entirely with `--cleanup`.
- **Switch to a real provider later:** update `providerId`, `providerName`, and `ownerLocation` on those product documents (or edit them in the Admin Panel).
