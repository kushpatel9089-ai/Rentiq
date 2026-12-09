from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import BulkProductAction, CategoryCreate, ProductCreate, ProductUpdate
from app.services.store import store

router = APIRouter(tags=["Listings & Categories"])


@router.get("/products")
def list_products(
    category: str = Query(default="all"),
    status: str = Query(default="all"),
    search: str = Query(default=""),
    _admin: Dict = Depends(verify_admin_token),
):
    items = store.list_collection("products")
    if category != "all":
        items = [p for p in items if p.get("categoryName", "").lower() == category.lower() or p.get("categoryId") == category]
    if status != "all":
        items = [p for p in items if p.get("status") == status]
    if search:
        q = search.lower()
        items = [
            p for p in items
            if q in p.get("title", "").lower()
            or q in p.get("sku", "").lower()
            or q in p.get("providerName", "").lower()
        ]
    categories = store.list_collection("categories")
    return {
        "items": items,
        "categories": categories,
        "stats": {"totalActive": 4218, "avgDailyRate": 1840, "globalEscrow": "12%"},
    }


@router.post("/products")
def create_product(payload: ProductCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    product = store.create_doc("products", payload.model_dump())
    store.add_audit(f"Added listing {product['title']}")
    return product


@router.patch("/products/{product_id}")
def update_product(product_id: str, payload: ProductUpdate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    updated = store.update_doc("products", product_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="Product not found")
    store.add_audit(f"Updated listing {updated['title']}")
    return updated


@router.post("/products/bulk-action")
def bulk_product_action(payload: BulkProductAction, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    new_status = "live" if payload.action == "approve" else "taken_down"
    count = 0
    for pid in payload.productIds:
        if store.update_doc("products", pid, {"status": new_status}):
            count += 1
    store.add_audit(f"Bulk {payload.action} on {count} listings")
    return {"updated": count, "status": new_status}


@router.delete("/products/{product_id}")
def delete_product(product_id: str, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    if not store.delete_doc("products", product_id):
        raise HTTPException(status_code=404, detail="Product not found")
    store.add_audit(f"Removed listing {product_id}")
    return {"deleted": True, "id": product_id}


@router.get("/categories")
def list_categories(_admin: Dict = Depends(verify_admin_token)):
    return {"items": store.list_collection("categories")}


@router.post("/categories")
def create_category(payload: CategoryCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    cat = store.create_doc("categories", {**payload.model_dump(), "count": 0})
    store.add_audit(f"Created category {cat['name']}")
    return cat
