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
| `UNSPLASH_ACCESS_KEY` *(optional)* | Real stock images | Official Unsplash API (saves photographer attribution in `imageCredits`) |
| `PEXELS_API_KEY` *(optional)* | Real stock images | Official Pexels API fallback if Unsplash key is unset |

Optional compression: run `npm install sharp` inside `backend/tools/` to auto-resize images to max **1600px** / **JPEG quality 85**.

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
