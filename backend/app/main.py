import logging
import os
import time

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import JSONResponse
from slowapi import Limiter, _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded
from slowapi.util import get_remote_address

from app.core.config import get_settings
from app.routers import (
    admin_cms,
    ai,
    analytics,
    auth,
    bookings,
    chats_support,
    dashboard,
    disputes,
    finance,
    geo,
    invoices,
    jobs,
    kyc,
    payments,
    products,
    provider_ops,
    providers,
    reviews,
    settings as settings_router,
    storage,
    users,
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("rentiq.api")

settings = get_settings()
limiter = Limiter(key_func=get_remote_address)

app = FastAPI(
    title=settings.app_name,
    version="1.1.0",
    docs_url="/docs" if settings.app_env != "production" else None,
    redoc_url="/redoc" if settings.app_env != "production" else None,
)

app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

app.add_middleware(GZipMiddleware, minimum_size=500)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def security_and_logging_middleware(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)
    elapsed_ms = (time.perf_counter() - start) * 1000.0
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"] = "geolocation=(), microphone=(), camera=()"
    if request.url.path.startswith(settings.api_v1_prefix):
        response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, max-age=0"
        response.headers["Pragma"] = "no-cache"
    if settings.app_env == "production":
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    logger.info("%s %s -> %s (%.1fms)", request.method, request.url.path, response.status_code, elapsed_ms)
    return response


@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    err_text = str(exc)
    is_quota = (
        "FirestoreQuotaExceededError" in type(exc).__name__
        or "ResourceExhausted" in type(exc).__name__
        or "Quota exceeded" in err_text
        or "429" in err_text
    )
    headers = {}
    if is_quota:
        retry_after = int(getattr(exc, "retry_after_seconds", 0) or 120)
        logger.warning("Firestore quota exhausted (429); returning 503 Retry-After=%ss", retry_after)
        content = {"detail": "Firestore daily free-tier quota exceeded (429). Wait for quota reset or upgrade to Blaze plan."}
        headers["Retry-After"] = str(retry_after)
        status_code = 503
    else:
        logger.exception("Unhandled exception: %s", exc)
        content = {"detail": "Internal server error"}
        if settings.app_env != "production":
            content["error"] = err_text
        status_code = 500
    origin = request.headers.get("origin", "")
    if origin and (
        origin in settings.cors_origin_list
        or origin.startswith("http://localhost:")
        or origin.startswith("http://127.0.0.1:")
        or origin in ("http://localhost", "http://127.0.0.1")
    ):
        headers["Access-Control-Allow-Origin"] = origin
        headers["Access-Control-Allow-Credentials"] = "true"
    return JSONResponse(status_code=status_code, content=content, headers=headers)


@app.get("/health")
def health_check():
    has_json = bool(
        (settings.firebase_service_account_json or os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "")).strip()
    )
    has_file = bool(
        settings.firebase_service_account_path
        and os.path.exists(settings.firebase_service_account_path)
    )
    return {
        "status": "ok",
        "service": "rentiq-api",
        "demo_mode": settings.demo_mode,
        "firebase_configured": has_json or has_file,
        "mail_configured": settings.mail_configured,
        "razorpay_configured": settings.razorpay_configured,
        "cloudinary_configured": settings.cloudinary_configured,
    }


prefix = settings.api_v1_prefix
for r in (
    auth.router,
    dashboard.router,
    analytics.router,
    users.router,
    kyc.router,
    providers.router,
    products.router,
    provider_ops.router,
    bookings.router,
    payments.router,
    invoices.router,
    jobs.router,
    reviews.router,
    finance.router,
    disputes.router,
    chats_support.router,
    admin_cms.router,
    geo.router,
    ai.router,
    settings_router.router,
    storage.router,
):
    app.include_router(r, prefix=prefix)
