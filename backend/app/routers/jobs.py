import hmac
from fastapi import APIRouter, Header, HTTPException

from app.core.config import get_settings
from app.services.tracking_service import advance_all_active_bookings
from app.routers.settings import dispatch_due_scheduled_broadcasts
from app.routers.finance import auto_release_due_deposits
from app.services.analytics_service import refresh_stock_alerts

router = APIRouter(prefix="/jobs", tags=["Scheduled Jobs"])


@router.post("/tick")
def run_scheduled_tick(
    x_cron_secret: str | None = Header(default=None),
):
    """Idempotent secured tick endpoint for external free schedulers (GitHub Actions / cron-job.org).

    Protected by `X-Cron-Secret` header matching `CRON_SECRET` env var (fail-closed).
    Advances active tracking timelines, dispatches due scheduled broadcasts, and auto-releases due deposits.
    """
    expected = get_settings().cron_secret.strip()
    if not expected or not hmac.compare_digest((x_cron_secret or "").strip(), expected):
        raise HTTPException(status_code=403, detail="Invalid or unconfigured cron secret")
    tracking_res = advance_all_active_bookings()
    broadcasts_res = dispatch_due_scheduled_broadcasts()
    deposits_res = auto_release_due_deposits()
    alerts_res = refresh_stock_alerts(only_once_per_day=True)
    return {
        "tracking": tracking_res,
        "scheduledBroadcasts": broadcasts_res,
        "autoReleasedDeposits": deposits_res,
        "stockAlerts": alerts_res,
    }
