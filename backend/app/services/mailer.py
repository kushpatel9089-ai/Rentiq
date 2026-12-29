import logging
import smtplib
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from typing import List

import httpx

from app.core.config import Settings, get_settings

logger = logging.getLogger("rentiq.mailer")

_RESEND_SANDBOX_FROM = "Rentiq <onboarding@resend.dev>"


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


def _send_via_resend(
    *,
    settings: Settings,
    recipient_email: str,
    subject: str,
    html: str,
    text_body: str,
) -> str:
    api_key = settings.resend_api_key.strip()
    configured_from = settings.resend_from_email.strip() or _RESEND_SANDBOX_FROM
    candidates: List[str] = [configured_from]
    if configured_from.lower() != _RESEND_SANDBOX_FROM.lower():
        candidates.append(_RESEND_SANDBOX_FROM)

    last_err = ""
    for idx, sender in enumerate(candidates):
        resp = httpx.post(
            "https://api.resend.com/emails",
            headers={"Authorization": f"Bearer {api_key}"},
            json={
                "from": sender,
                "to": [recipient_email],
                "subject": subject,
                "html": html,
                "text": text_body,
            },
            timeout=12.0,
        )
        if resp.status_code < 400:
            return "resend"
        last_err = f"Resend email delivery failed ({resp.status_code}): {resp.text}"
        logger.warning("Resend attempt %d (%s) failed: %s", idx + 1, sender, last_err)
        # Only fall back to onboarding@resend.dev when the custom domain isn't verified.
        body_lower = resp.text.lower()
        if resp.status_code == 403 and ("not verified" in body_lower or "domain" in body_lower):
            continue
        break

    raise RuntimeError(last_err)


def _send_via_smtp(
    *,
    settings: Settings,
    recipient_email: str,
    subject: str,
    html: str,
    text_body: str,
) -> str:
    smtp_user = settings.rentiq_smtp_email.strip()
    smtp_pass = settings.rentiq_smtp_app_key.replace(" ", "").strip()
    msg = MIMEMultipart("alternative")
    msg["Subject"] = subject
    msg["From"] = f"Rentiq <{smtp_user}>"
    msg["To"] = recipient_email
    msg.attach(MIMEText(text_body, "plain"))
    msg.attach(MIMEText(html, "html"))
    payload = msg.as_string()

    try:
        with smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, timeout=5) as server:
            server.login(smtp_user, smtp_pass)
            server.sendmail(smtp_user, [recipient_email], payload)
        return "smtp"
    except Exception as ssl_exc:
        logger.warning(
            "SMTP_SSL (%s:%s) failed (%s); trying STARTTLS on port 587.",
            settings.smtp_host,
            settings.smtp_port,
            ssl_exc,
        )
        with smtplib.SMTP(settings.smtp_host, 587, timeout=5) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(smtp_user, smtp_pass)
            server.sendmail(smtp_user, [recipient_email], payload)
        return "smtp"


def _send_via_brevo(
    *,
    settings: Settings,
    recipient_email: str,
    subject: str,
    html: str,
    text_body: str,
) -> str:
    api_key = settings.brevo_api_key.strip()
    sender_email = (
        settings.brevo_sender_email.strip()
        or settings.rentiq_smtp_email.strip()
        or "rentiqadmin@gmail.com"
    )
    resp = httpx.post(
        "https://api.brevo.com/v3/smtp/email",
        headers={
            "api-key": api_key,
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        json={
            "sender": {"name": "Rentiq", "email": sender_email},
            "to": [{"email": recipient_email}],
            "subject": subject,
            "htmlContent": html,
            "textContent": text_body,
        },
        timeout=12.0,
    )
    if resp.status_code >= 400:
        raise RuntimeError(f"Brevo email delivery failed ({resp.status_code}): {resp.text}")
    return "brevo"


def send_otp_email(*, recipient_email: str, otp_code: str, role: str) -> str:
    """Send 5-digit OTP email via Resend or Gmail SMTP with automatic fallback."""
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

    has_brevo = bool(settings.brevo_api_key.strip())
    has_resend = bool(settings.resend_api_key.strip())
    has_smtp = bool(
        settings.rentiq_smtp_email.strip() and settings.rentiq_smtp_app_key.strip()
    )
    if not has_brevo and not has_resend and not has_smtp:
        raise RuntimeError(
            "No mail provider configured on server. Set BREVO_API_KEY, RESEND_API_KEY, or RENTIQ_SMTP_EMAIL & RENTIQ_SMTP_APP_KEY in Render env."
        )

    # Prefer Brevo HTTPS API first when configured (works on Render free tier for any recipient without domain DNS).
    # Otherwise try Resend (with onboarding@resend.dev fallback), then Gmail SMTP.
    prefer_smtp_first = (
        has_smtp
        and not has_brevo
        and has_resend
        and "rentiq.in" in settings.resend_from_email.lower()
    )
    providers = (
        ["brevo", "smtp", "resend"]
        if prefer_smtp_first
        else ["brevo", "resend", "smtp"]
    )

    errors: List[str] = []
    for name in providers:
        if name == "brevo" and not has_brevo:
            continue
        if name == "resend" and not has_resend:
            continue
        if name == "smtp" and not has_smtp:
            continue
        try:
            if name == "brevo":
                return _send_via_brevo(
                    settings=settings,
                    recipient_email=recipient_email,
                    subject=subject,
                    html=html,
                    text_body=text_body,
                )
            if name == "resend":
                return _send_via_resend(
                    settings=settings,
                    recipient_email=recipient_email,
                    subject=subject,
                    html=html,
                    text_body=text_body,
                )
            return _send_via_smtp(
                settings=settings,
                recipient_email=recipient_email,
                subject=subject,
                html=html,
                text_body=text_body,
            )
        except Exception as exc:
            logger.error("Mail provider '%s' failed for %s: %s", name, recipient_email, exc)
            errors.append(str(exc))

    raise RuntimeError(" | ".join(errors))


def send_announcement_email(
    *,
    recipient_emails: List[str],
    title: str,
    body: str,
) -> int:
    """Send an announcement email to unique recipients using configured mail providers.

    Returns the real count of emails accepted by the mail provider (0 in demo mode if skipped).
    """
    settings = get_settings()
    unique_emails = list(dict.fromkeys([e.strip() for e in recipient_emails if e and "@" in e]))[:200]
    if not unique_emails:
        return 0
    if settings.demo_mode:
        logger.info("DEMO_MODE announcement '%s' queued for %d recipients", title, len(unique_emails))
        return len(unique_emails)

    has_brevo = bool(settings.brevo_api_key.strip())
    has_resend = bool(settings.resend_api_key.strip())
    has_smtp = bool(settings.rentiq_smtp_email.strip() and settings.rentiq_smtp_app_key.strip())
    if not has_brevo and not has_resend and not has_smtp:
        return 0

    safe_title = title.replace("<", "&lt;").replace(">", "&gt;")
    safe_body = body.replace("<", "&lt;").replace(">", "&gt;").replace("\n", "<br>")
    html = (
        '<div style="font-family:Arial,sans-serif;color:#1A1B1E;max-width:540px;margin:0 auto;'
        'padding:24px;border:1px solid #EAEAEA;border-radius:16px;">'
        f'<h2 style="margin:0 0 10px 0;color:#080B35;">{safe_title}</h2>'
        f'<p style="margin:0;color:#374151;font-size:14px;line-height:1.55;">{safe_body}</p>'
        '<p style="margin:18px 0 0 0;color:#6B7280;font-size:11.5px;">Rentiq Announcements</p>'
        '</div>'
    )
    sent = 0
    providers = ["brevo", "resend", "smtp"]
    for addr in unique_emails:
        for name in providers:
            if name == "brevo" and not has_brevo:
                continue
            if name == "resend" and not has_resend:
                continue
            if name == "smtp" and not has_smtp:
                continue
            try:
                if name == "brevo":
                    _send_via_brevo(settings=settings, recipient_email=addr, subject=title, html=html, text_body=body)
                elif name == "resend":
                    _send_via_resend(settings=settings, recipient_email=addr, subject=title, html=html, text_body=body)
                else:
                    _send_via_smtp(settings=settings, recipient_email=addr, subject=title, html=html, text_body=body)
                sent += 1
                break
            except Exception as exc:
                logger.warning("Announcement email failed (%s) for %s: %s", name, addr, exc)
    return sent
