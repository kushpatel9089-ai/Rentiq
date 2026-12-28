import hmac
from fastapi import APIRouter, Header, HTTPException

from app.core.config import get_settings
from app.services.tracking_service import advance_all_active_bookings

router = APIRouter(prefix="/jobs", tags=["Scheduled Jobs"])


@router.post("/tick")
def run_scheduled_tick(
    x_cron_secret: str | None = Header(default=None),
):
    """Idempotent secured tick endpoint for external free schedulers (GitHub Actions / cron-job.org).

    Protected by `X-Cron-Secret` header matching `CRON_SECRET` env var (fail-closed).
    Advances active tracking timelines and sends deduped return reminders.
    """
    expected = get_settings().cron_secret.strip()
    if not expected or not hmac.compare_digest((x_cron_secret or "").strip(), expected):
        raise HTTPException(status_code=403, detail="Invalid or unconfigured cron secret")
    return advance_all_active_bookings()
