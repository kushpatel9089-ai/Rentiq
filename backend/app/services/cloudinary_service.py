import io
import re
from typing import Dict
import uuid

import cloudinary
import cloudinary.uploader
import cloudinary.utils
from fastapi import HTTPException

from app.core.config import get_settings


def _configure_cloudinary() -> None:
    settings = get_settings()
    if not settings.cloudinary_configured:
        raise HTTPException(
            status_code=503,
            detail=(
                "Image storage is not configured on the backend. "
                "Set CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY, and CLOUDINARY_API_SECRET on Render."
            ),
        )
    cloudinary.config(
        cloud_name=settings.cloudinary_cloud_name.strip(),
        api_key=settings.cloudinary_api_key.strip(),
        api_secret=settings.cloudinary_api_secret.strip(),
        secure=True,
    )


def extract_public_id_from_url(url_or_id: str) -> str:
    """Extract the Cloudinary public_id (without extension) from a CDN URL or raw path."""
    raw = str(url_or_id or "").strip()
    if not raw:
        return ""
    if not raw.startswith("http"):
        return raw.rsplit(".", 1)[0] if "." in raw else raw

    match = re.search(
        r"/image/(?:upload|authenticated|private)/(?:s--[^/]+--/)?(?:v\d+/)?(.+?)(?:\.[a-zA-Z0-9]+)?(?:\?.*)?$",
        raw,
    )
    return match.group(1) if match else ""


def upload_image_bytes(
    *,
    content: bytes,
    folder: str,
    private_kyc: bool = False,
) -> Dict[str, str]:
    """Upload image bytes to Cloudinary (authenticated delivery for private KYC docs)."""
    settings = get_settings()
    clean_folder = folder.strip("/")
    file_id = uuid.uuid4().hex
    public_id = f"{clean_folder}/{file_id}"

    if settings.demo_mode:
        if private_kyc:
            return {
                "url": "",
                "path": f"{public_id}.jpg",
                "publicId": public_id,
                "demo": True,
            }
        return {
            "url": f"https://res.cloudinary.com/demo/image/upload/v1/{public_id}.jpg",
            "path": f"{public_id}.jpg",
            "publicId": public_id,
            "demo": True,
        }

    _configure_cloudinary()
    upload_kwargs = {
        "public_id": file_id,
        "folder": clean_folder,
        "resource_type": "image",
        "overwrite": True,
    }
    if private_kyc:
        upload_kwargs["type"] = "authenticated"
        upload_kwargs["access_mode"] = "authenticated"

    result = cloudinary.uploader.upload(io.BytesIO(content), **upload_kwargs)
    uploaded_public_id = str(result.get("public_id") or public_id)
    fmt = str(result.get("format") or "jpg")
    path_with_ext = f"{uploaded_public_id}.{fmt}"
    if private_kyc:
        return {
            "url": "",
            "path": path_with_ext,
            "publicId": uploaded_public_id,
        }
    return {
        "url": str(result.get("secure_url") or ""),
        "path": path_with_ext,
        "publicId": uploaded_public_id,
    }


def generate_signed_kyc_url(path_or_public_id: str) -> str:
    """Return a signed Cloudinary authenticated URL for private KYC review."""
    raw = str(path_or_public_id or "").strip()
    if not raw:
        return ""

    settings = get_settings()
    if settings.demo_mode:
        return raw if raw.startswith("http") else f"https://res.cloudinary.com/demo/image/authenticated/s--demo--/{raw}"

    if not settings.cloudinary_configured:
        return ""

    _configure_cloudinary()
    if raw.startswith("http"):
        public_id = extract_public_id_from_url(raw)
        fmt = "jpg"
    elif "." in raw:
        public_id, ext = raw.rsplit(".", 1)
        fmt = ext or "jpg"
    else:
        public_id = raw
        fmt = "jpg"

    if not public_id:
        return ""

    url, _ = cloudinary.utils.cloudinary_url(
        public_id,
        cloud_name=settings.cloudinary_cloud_name.strip(),
        api_key=settings.cloudinary_api_key.strip(),
        api_secret=settings.cloudinary_api_secret.strip(),
        resource_type="image",
        type="authenticated",
        sign_url=True,
        secure=True,
        format=fmt,
    )
    return url


def delete_image(url_or_id: str) -> bool:
    """Delete a non-KYC image from Cloudinary if configured."""
    settings = get_settings()
    public_id = extract_public_id_from_url(url_or_id)
    if not public_id:
        return False
    if settings.demo_mode or not settings.cloudinary_configured:
        return True

    _configure_cloudinary()
    res = cloudinary.uploader.destroy(
        public_id,
        resource_type="image",
        invalidate=True,
    )
    return str(res.get("result", "")) in {"ok", "not found"}
