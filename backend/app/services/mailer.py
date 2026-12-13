import logging
import smtplib
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText

import httpx

from app.core.config import get_settings

logger = logging.getLogger("rentiq.mailer")


def _otp_html(otp_code: str, role_label: str, expiry_minutes: int) -> str:
    return f"""
<div style="font-family: Arial, sans-serif; color: #1A1B1E; max-width: 480px; margin: 0 auto; padding: 24px; border: 1px solid #EAEAEA; border-radius: 16px;">
  <h2 style="margin: 0 0 8px 0; color: #1B1C20;">Rentiq Verification</h2>
  <p style="margin: 0 0 18px 0; color: #686868; font-size: 14px;">
    Use the 5-digit verification code below to sign in to your {role_label} account.
  </p>
  <div style="background: #D8F2E9; color: #356157; font-size: 28px; font-weight: 700; letter-spacing: 8px; text-align: center; padding: 16px; border-radius: 12px; margin-bottom: 18px;">
    {otp_code}
  </div>
  <p style="margin: 0; color: #8E8E8E; font-size: 12px;">
    This code expires in {expiry_minutes} minutes. Do not share it with anyone.
  </p>
</div>
"""


def send_otp_email(*, recipient_email: str, otp_code: str, role: str) -> str:
    """Send 5-digit OTP email via Resend or Gmail SMTP using Render environment secrets."""
    settings = get_settings()
    role_label = "Provider" if role == "provider" else "Customer"
    expiry_minutes = max(1, settings.otp_expiry_seconds // 60)
    subject = f"Your Rentiq Verification Code: {otp_code}"
    html = _otp_html(otp_code, role_label, expiry_minutes)
    text_body = (
        f"Your Rentiq ({role_label}) OTP code is {otp_code}.\n"
        f"It expires in {expiry_minutes} minutes.\n"
        "If you did not request this code, please ignore this email."
    )

    if settings.demo_mode:
        logger.info("DEMO_MODE OTP for %s (%s): %s", recipient_email, role_label, otp_code)
        return "demo"

    if settings.resend_api_key.strip():
        resp = httpx.post(
            "https://api.resend.com/emails",
            headers={"Authorization": f"Bearer {settings.resend_api_key.strip()}"},
            json={
                "from": settings.resend_from_email,
                "to": [recipient_email],
                "subject": subject,
                "html": html,
                "text": text_body,
            },
            timeout=15.0,
        )
        if resp.status_code >= 400:
            raise RuntimeError(f"Resend email delivery failed ({resp.status_code}): {resp.text}")
        return "resend"

    smtp_user = settings.rentiq_smtp_email.strip()
    smtp_pass = settings.rentiq_smtp_app_key.replace(" ", "").strip()
    if smtp_user and smtp_pass:
        msg = MIMEMultipart("alternative")
        msg["Subject"] = subject
        msg["From"] = f"Rentiq <{smtp_user}>"
        msg["To"] = recipient_email
        msg.attach(MIMEText(text_body, "plain"))
        msg.attach(MIMEText(html, "html"))
        with smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, timeout=15) as server:
            server.login(smtp_user, smtp_pass)
            server.sendmail(smtp_user, [recipient_email], msg.as_string())
        return "smtp"

    raise RuntimeError(
        "No mail provider configured on server. Set RESEND_API_KEY or RENTIQ_SMTP_EMAIL & RENTIQ_SMTP_APP_KEY in Render env."
    )
