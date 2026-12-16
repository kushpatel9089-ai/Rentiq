from datetime import timedelta
import uuid
from urllib.parse import quote
from typing import Dict
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile

from fastapi import APIRouter, Depends, HTTPException, UploadFile, File
from pydantic import BaseModel, Field

from app.core.security import ALLOWED_ADMIN_ROLES, verify_user_token
from app.services.cloudinary_service import (
    delete_image,
    extract_public_id_from_url,
    upload_image_bytes,
)
from app.services.store import store

router = APIRouter(prefix="/storage", tags=["Storage"])

MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 MB cap per compressed image
_ALLOWED_ROOTS = {"avatars", "categories", "banners", "products", "returns", "kyc"}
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
    if not file.content_type or not (file.content_type.startswith("image/") or file.content_type == "application/pdf"):
        raise HTTPException(status_code=400, detail="Only image or PDF uploads are allowed")

    settings = get_settings()
    if settings.demo_mode:
        return {
            "url": "../assets/images/products/macbook.svg",
            "path": f"{folder}/demo.svg",
            "filename": file.filename,
            "demo": True,
        }


    encoded_path = quote(blob_name, safe="")
    url = f"https://firebasestorage.googleapis.com/v0/b/{bucket.name}/o/{encoded_path}?alt=media&token={download_token}"
    return {"url": url, "path": blob_name}


@router.get("/signed-url")
def get_signed_url(
    path: str = Query(..., min_length=3),
    _admin: Dict = Depends(verify_admin_token),
):
    """Generate a short-lived (15 min) signed URL for private KYC documents (admin-only)."""
    settings = get_settings()
    if settings.demo_mode:
        return {"url": "../assets/images/products/macbook.svg", "path": path, "expiresInSeconds": 900}

    bucket = get_bucket()
    blob = bucket.blob(path)
    if not blob.exists():
        raise HTTPException(status_code=404, detail="Document file not found in Storage")
    url = blob.generate_signed_url(version="v4", expiration=timedelta(minutes=15), method="GET")
    return {"url": url, "path": path, "expiresInSeconds": 900}


@router.delete("/file")
def delete_storage_file(
    path: str = Query(..., min_length=3),
    _admin: Dict = Depends(verify_admin_token),
):
    """Delete an obsolete file from Firebase Storage (e.g., replaced category/product image)."""
    settings = get_settings()
    if settings.demo_mode:
        return {"deleted": True, "path": path}

    bucket = get_bucket()
    blob = bucket.blob(path)
    if blob.exists():
        blob.delete()
    return {"deleted": True, "path": path}
