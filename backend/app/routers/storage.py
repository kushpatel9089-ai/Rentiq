from datetime import timedelta
import uuid
from urllib.parse import quote
from typing import Dict
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile

from app.core.config import get_settings
from app.core.firebase import get_bucket
from app.core.security import verify_admin_token

router = APIRouter(prefix="/storage", tags=["Storage"])


@router.post("/upload")
async def upload_image(
    folder: str = "products",
    file: UploadFile = File(...),
    _admin: Dict = Depends(verify_admin_token),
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

    ext = (file.filename or "img.png").split(".")[-1]
    blob_name = f"{folder}/{uuid.uuid4().hex}.{ext}"
    download_token = str(uuid.uuid4())
    bucket = get_bucket()
    blob = bucket.blob(blob_name)
    blob.metadata = {"firebaseStorageDownloadTokens": download_token}
    content = await file.read()
    blob.upload_from_string(content, content_type=file.content_type)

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
