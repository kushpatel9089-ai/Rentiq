from datetime import timedelta
import re
import uuid
from urllib.parse import quote
from typing import Dict
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from pydantic import BaseModel, Field

from app.core.config import get_settings
from app.core.security import ALLOWED_ADMIN_ROLES, require_roles, verify_admin_token, verify_user_token
from app.services.cloudinary_service import (
    delete_image,
    extract_public_id_from_url,
    generate_signed_kyc_url,
    upload_image_bytes,
)
from app.services.store import store

router = APIRouter(prefix="/storage", tags=["Storage"])

MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 MB cap per compressed image
_ALLOWED_ROOTS = {"avatars", "categories", "banners", "impact", "products", "returns", "kyc"}
_FOLDER_RE = re.compile(r"^[a-zA-Z0-9_\-/]{1,160}$")
_IMAGE_EXTS = {"jpg", "jpeg", "png", "webp", "gif", "heic"}


class DeleteImageRequest(BaseModel):
    url: str = Field(..., min_length=4, max_length=600)


def _is_admin(user: Dict) -> bool:
    role = str(user.get("role", "")).lower()
    staff_role = str(user.get("staffRole", "")).lower()
    return bool(user.get("admin")) or role in ALLOWED_ADMIN_ROLES or staff_role in ALLOWED_ADMIN_ROLES


def _is_provider(user: Dict) -> bool:
    if str(user.get("role", "")).lower() == "provider":
        return True
    uid = str(user.get("uid", ""))
    user_doc = store.get_doc("users", uid) or {}
    if str(user_doc.get("role", "")).lower() == "provider":
        return True
    return store.get_doc("providers", uid) is not None


def _looks_like_image(file: UploadFile, content: bytes) -> bool:
    ctype = (file.content_type or "").lower()
    if ctype.startswith("image/"):
        return True
    if len(content) >= 8:
        if content[:3] == b"\xff\xd8\xff":
            return True
        if content[:8] == b"\x89PNG\r\n\x1a\n":
            return True
        if content[:4] in {b"GIF8", b"RIFF"}:
            return True
    ext = (file.filename or "").rsplit(".", 1)[-1].lower() if "." in (file.filename or "") else ""
    return ext in _IMAGE_EXTS and len(content) >= 8


@router.post("/upload")
async def upload_image(
    folder: str = "products",
    file: UploadFile = File(...),
    user: Dict = Depends(verify_user_token),
):
    clean_folder = folder.strip().strip("/")
    if not clean_folder or ".." in clean_folder or not _FOLDER_RE.match(clean_folder):
        raise HTTPException(status_code=400, detail="Invalid upload folder path")

    parts = clean_folder.split("/")
    root = parts[0]
    if root not in _ALLOWED_ROOTS:
        raise HTTPException(status_code=400, detail="Unsupported storage folder")

    uid = str(user.get("uid", ""))
    admin = _is_admin(user)
    if not admin:
        if root in {"categories", "banners", "impact"}:
            raise HTTPException(status_code=403, detail="Only admins can upload CMS assets")
        if root in {"avatars", "kyc"}:
            if len(parts) != 2 or parts[1] != uid:
                raise HTTPException(status_code=403, detail="You may only upload inside your own user folder")
        elif root == "products":
            if len(parts) != 2 or parts[1] != uid or not _is_provider(user):
                raise HTTPException(status_code=403, detail="Only the owning provider can upload listing photos")
        elif root == "returns":
            if len(parts) != 2:
                raise HTTPException(status_code=400, detail="Invalid returns upload path")
            booking_ref = parts[1].removeprefix("review_")
            booking = store.get_doc("bookings", booking_ref)
            if booking is None:
                raise HTTPException(status_code=404, detail="Booking not found for return upload")
            renter_id = booking.get("renterId") or booking.get("userId")
            if uid not in {renter_id, booking.get("providerId")}:
                raise HTTPException(status_code=403, detail="Not authorized for this booking upload")

    content = await file.read()
    if not content:
        raise HTTPException(status_code=400, detail="Uploaded file is empty")
    if len(content) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image exceeds 8 MB limit")
    if not _looks_like_image(file, content):
        raise HTTPException(status_code=400, detail="Only image uploads are allowed")

    result = upload_image_bytes(
        content=content,
        folder=clean_folder,
        private_kyc=(root == "kyc"),
    )
    if file.filename and "filename" not in result:
        result["filename"] = file.filename
    return result


@router.post("/delete")
def remove_image(
    payload: DeleteImageRequest,
    user: Dict = Depends(verify_user_token),
):
    public_id = extract_public_id_from_url(payload.url)
    if not public_id:
        return {"deleted": False}

    uid = str(user.get("uid", ""))
    if not _is_admin(user):
        allowed_prefixes = (f"products/{uid}/", f"avatars/{uid}/")
        if not public_id.startswith(allowed_prefixes):
            raise HTTPException(status_code=403, detail="Not permitted to delete this image")

    deleted = delete_image(public_id)
    return {"deleted": deleted, "publicId": public_id}


@router.get("/signed-url")
def get_signed_url(
    path: str = Query(..., min_length=3),
    admin: Dict = Depends(require_roles(["kyc_officer"])),
):
    """Generate a signed URL for private KYC/document assets via Cloudinary (kyc_officer/super_admin, audited)."""
    clean_path = path.strip().strip("/")
    if not clean_path or ".." in clean_path or clean_path.split("/")[0] not in _ALLOWED_ROOTS:
        raise HTTPException(status_code=400, detail="Invalid storage path")
    settings = get_settings()
    store.add_audit(f"Admin {admin.get('email', admin.get('uid', 'admin'))} signed asset {clean_path}")
    if settings.demo_mode:
        return {"url": "../assets/images/products/macbook.svg", "path": clean_path, "expiresInSeconds": 900}

    url = generate_signed_kyc_url(clean_path)
    if not url:
        raise HTTPException(status_code=404, detail="Document file could not be signed or storage is unconfigured")
    return {"url": url, "path": clean_path, "expiresInSeconds": 900}


@router.delete("/file")
def delete_storage_file(
    path: str = Query(..., min_length=3),
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    """Delete an obsolete image asset from Cloudinary (super_admin only, audited)."""
    clean_path = path.strip().strip("/")
    if not clean_path or ".." in clean_path or clean_path.split("/")[0] not in _ALLOWED_ROOTS:
        raise HTTPException(status_code=400, detail="Invalid storage path")
    settings = get_settings()
    store.add_audit(f"Admin {admin.get('email', admin.get('uid', 'admin'))} deleted asset {clean_path}")
    if settings.demo_mode:
        return {"deleted": True, "path": clean_path}

    deleted = delete_image(clean_path)
    return {"deleted": deleted, "path": clean_path}
