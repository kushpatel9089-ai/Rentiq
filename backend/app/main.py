from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import JSONResponse
from slowapi import Limiter, _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded
from slowapi.util import get_remote_address

from app.core.config import get_settings
from app.routers import (
    auth,
    bookings,
    dashboard,
    disputes,
    finance,
    products,
    providers,
    settings as settings_router,
    storage,
    users,
)

settings = get_settings()
limiter = Limiter(key_func=get_remote_address)

app = FastAPI(
    title=settings.app_name,
    version="1.0.0",
    docs_url="/docs",
    redoc_url="/redoc",
)

app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

app.add_middleware(GZipMiddleware, minimum_size=500)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(Exception)
async def global_exception_handler(_request: Request, exc: Exception):
    return JSONResponse(
        status_code=500,
        content={"detail": "Internal server error", "error": str(exc)},
    )


@app.get("/health")
def health_check():
    import os
    has_json = bool((settings.firebase_service_account_json or os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "")).strip())
    has_file = bool(settings.firebase_service_account_path and os.path.exists(settings.firebase_service_account_path))
    return {
        "status": "ok",
        "service": "rentlux-admin-api",
        "demo_mode": settings.demo_mode,
        "firebase_configured": has_json or has_file,
    }


prefix = settings.api_v1_prefix
app.include_router(auth.router, prefix=prefix)
app.include_router(dashboard.router, prefix=prefix)
app.include_router(users.router, prefix=prefix)
app.include_router(providers.router, prefix=prefix)
app.include_router(products.router, prefix=prefix)
app.include_router(bookings.router, prefix=prefix)
app.include_router(finance.router, prefix=prefix)
app.include_router(disputes.router, prefix=prefix)
app.include_router(settings_router.router, prefix=prefix)
app.include_router(storage.router, prefix=prefix)
