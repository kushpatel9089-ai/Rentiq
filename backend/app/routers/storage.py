import uuid
from typing import Dict
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile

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
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="Only image uploads are allowed")

    settings = get_settings()
    if settings.demo_mode:
        return {
            "url": "../assets/images/products/macbook.svg",
            "filename": file.filename,
            "demo": True,
        }

    ext = (file.filename or "img.png").split(".")[-1]
    blob_name = f"{folder}/{uuid.uuid4().hex}.{ext}"
    bucket = get_bucket()
    blob = bucket.blob(blob_name)
    content = await file.read()
    blob.upload_from_string(content, content_type=file.content_type)
    blob.make_public()
    return {"url": blob.public_url, "path": blob_name}
