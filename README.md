# RentLux Admin Panel

Full-stack web admin panel for **RentLux**, built with **HTML5 / CSS3 / Vanilla ES Modules** on the frontend and **Python FastAPI + Firebase Admin SDK** on the backend.

## Project Structure

```text
Admin_rentiq/
├── frontend/
│   ├── index.html                 # Admin Login (Firebase Auth + Local Demo Mode)
│   ├── pages/
│   │   ├── dashboard.html         # Executive Overview Dashboard (Chart.js + KPIs)
│   │   ├── users.html             # User Management & Control
│   │   ├── providers.html         # Provider Management & KYC Control
│   │   ├── listings.html          # Listings & Catalog Moderation
│   │   ├── orders.html            # Live Orders & Delivery Control
│   │   ├── finance.html           # Finance, Escrow & Payout Control
│   │   ├── disputes.html          # Disputes & Claims Resolution
│   │   └── settings.html          # System Control, Roles, Promos & Broadcast
│   ├── css/
│   │   ├── variables.css          # Exact RentLux color & typography tokens
│   │   └── global.css             # Shared layout, cards, tables, badges, responsive rules
│   ├── js/
│   │   ├── components/            # sidebar.js, header.js, modal.js, toast.js
│   │   ├── services/              # config.js, api.js
│   │   ├── utils/                 # format.js
│   │   └── pages/                 # Page controllers
│   └── assets/                    # Logo, favicon, product & avatar SVGs, route map
├── backend/
│   ├── app/
│   │   ├── core/                  # config.py, firebase.py, security.py
│   │   ├── models/                # Pydantic schemas
│   │   ├── routers/               # /api/v1 REST endpoints
│   │   ├── services/              # Firestore / Demo DataStore
│   │   └── main.py                # FastAPI entrypoint + CORS + rate limiting
│   ├── tests/test_api.py          # Pytest API test suite
│   ├── seed.py                    # Firestore & admin custom-claim seeder
│   ├── requirements.txt
│   └── .env.example
├── firebase.json
├── firestore.rules
├── firestore.indexes.json
└── storage.rules
```

## Run Locally

### 1. Backend (FastAPI)

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
```

- For **live Firebase**, set `DEMO_MODE=false`, `FIREBASE_PROJECT_ID`, `FIREBASE_STORAGE_BUCKET`, and `FIREBASE_SERVICE_ACCOUNT_PATH=./service-account.json` in `backend/.env`.
- For **local preview without Firebase keys**, set `DEMO_MODE=true` in `backend/.env`.

Start the API server:

```bash
uvicorn app.main:app --reload --port 8000
```

### 2. Seed Firestore & Grant Admin Role

```bash
cd backend
python seed.py --admin-email your-admin@rentlux.in
```

### 3. Frontend

Serve `frontend/` on port `5500` (e.g. VS Code Live Server or Python):

```bash
cd frontend
python -m http.server 5500
```

Open `http://127.0.0.1:5500/index.html`.

## Run Tests

```bash
cd backend
pytest -v
```

## Deploy Live

1. **Firestore Rules, Indexes, Storage Rules & Frontend (Firebase Hosting):**
   ```bash
   firebase use <your-firebase-project-id>
   firebase deploy --only firestore:rules,firestore:indexes,storage,hosting
   ```
2. **Backend (Google Cloud Run):**
   ```bash
   cd backend
   gcloud run deploy rentlux-admin-api --source . --region asia-south1 --allow-unauthenticated
   ```
   Set `DEMO_MODE=false`, `FIREBASE_PROJECT_ID`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_SERVICE_ACCOUNT_JSON`, and `CORS_ORIGINS=https://<your-project-id>.web.app` as Cloud Run environment variables, then update `apiBaseUrl` in `frontend/js/services/config.js` to your Cloud Run URL.
