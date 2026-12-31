from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import (
    AdminProductApproveRequest,
    BulkProductAction,
    CategoryCreate,
    CategoryUpdate,
    ProductCreate,
    ProductUpdate,
)
from app.services.notifications_service import create_and_push_notification
from app.services.pricing_service import build_search_keywords
from app.services.store import now_iso, paginate_items, store

router = APIRouter(tags=["Listings & Categories"])


@router.get("/products")
def list_products(
    category: str = Query(default="all"),
    provider: str = Query(default="all"),
    status: str = Query(default="all"),
    search: str = Query(default=""),
    sort: str = Query(default="recent"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=12, ge=1, le=100),
    _admin: Dict = Depends(verify_admin_token),
):
    cols = store.list_collections_parallel(["products", "categories", "providers"])
    all_products = cols["products"]
    categories = cols["categories"]
    providers_map = {p.get("id"): p for p in cols["providers"]}

    # Enrich each product with provider details in one batched lookup (no N+1)
    items = []
    for p in all_products:
        prov = providers_map.get(p.get("providerId"), {})
        items.append({
            **p,
            "providerName": p.get("providerName") or prov.get("businessName", "Unknown Provider"),
            "providerEmail": prov.get("email", ""),
            "providerPhone": prov.get("phone", ""),
        })

    if category != "all":
        items = [
            p for p in items
            if p.get("categoryName", "").lower() == category.lower() or p.get("categoryId") == category
        ]
    if provider != "all":
        items = [p for p in items if p.get("providerId") == provider]
    if status == "available":
        items = [
            p for p in items
            if p.get("available") is not False
            and int(p.get("stock", 1) if p.get("stock") is not None else 1) > 0
            and str(p.get("status", "live")).lower() not in ("paused", "taken_down")
        ]
    elif status == "not_available":
        items = [
            p for p in items
            if p.get("available") is False
            or int(p.get("stock", 1) if p.get("stock") is not None else 1) <= 0
            or str(p.get("status", "")).lower() in ("paused", "taken_down")
        ]
    elif status == "pending_review":
        items = [p for p in items if str(p.get("status", "")).lower() in ("pending_review", "flagged")]
    elif status != "all":
        items = [p for p in items if p.get("status") == status]
    if search:
        q = search.lower()
        items = [
            p for p in items
            if q in p.get("title", "").lower()
            or q in p.get("sku", "").lower()
            or q in p.get("providerName", "").lower()
            or q in p.get("categoryName", "").lower()
        ]

    if sort == "price_asc":
        items.sort(key=lambda p: int(p.get("pricePerDay", 0)))
    elif sort == "price_desc":
        items.sort(key=lambda p: int(p.get("pricePerDay", 0)), reverse=True)
    elif sort == "rating":
        items.sort(key=lambda p: float(p.get("rating", 0)), reverse=True)
    else:
        items.sort(key=lambda p: str(p.get("createdAt", "")), reverse=True)

    live_products = [p for p in all_products if p.get("status") == "live"]
    avg_rate = int(sum(int(p.get("pricePerDay", 0)) for p in all_products) / max(1, len(all_products)))
    settings_doc = store.get_doc("settings", "global") or {}
    comm = settings_doc.get("financialRules", {}).get("defaultCommission", 12)

    paged = paginate_items(items, page=page, limit=limit)
    return {
        **paged,
        "categories": categories,
        "providers": [{"id": p.get("id"), "businessName": p.get("businessName")} for p in cols["providers"]],
        "stats": {
            "totalActive": len(live_products),
            "totalAll": len(all_products),
            "avgDailyRate": avg_rate,
            "globalEscrow": f"{comm}%",
        },
    }


@router.post("/products")
def create_product(payload: ProductCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    data = payload.model_dump()
    qty = data.get("quantity") if data.get("quantity") is not None else data.get("stock", 1)
    data["stock"] = max(0, int(qty if qty is not None else 1))
    data["quantity"] = data["stock"]
    if not data.get("imageUrl") and data.get("images"):
        data["imageUrl"] = data["images"][0]
    data["searchKeywords"] = build_search_keywords(
        data.get("title", ""),
        data.get("categoryName", ""),
        data.get("providerName", ""),
    )
    product = store.create_doc("products", data)
    store.add_audit(f"Added product {product['title']}")
    return product


@router.patch("/products/{product_id}")
def update_product(product_id: str, payload: ProductUpdate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    if "quantity" in updates and "stock" not in updates:
        updates["stock"] = max(0, int(updates["quantity"]))
    elif "stock" in updates:
        updates["quantity"] = max(0, int(updates["stock"]))
    if "images" in updates and updates["images"] and not updates.get("imageUrl"):
        updates["imageUrl"] = updates["images"][0]
    if "title" in updates or "categoryName" in updates:
        existing = store.get_doc("products", product_id) or {}
        updates["searchKeywords"] = build_search_keywords(
            updates.get("title", existing.get("title", "")),
            updates.get("categoryName", existing.get("categoryName", "")),
            updates.get("providerName", existing.get("providerName", "")),
        )
    updated = store.update_doc("products", product_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="Product not found")
    store.add_audit(f"Updated listing {updated['title']}")
    return updated


@router.patch("/admin/products/{product_id}/approve")
def approve_or_reject_product(
    product_id: str,
    payload: AdminProductApproveRequest,
    admin: Dict = Depends(require_roles(["kyc_officer"])),
):
    """Approve or reject a pending provider listing and notify the provider via FCM."""
    existing = store.get_doc("products", product_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Product not found")
    prev_status = str(existing.get("status", "pending_review"))
    status_val = "live" if payload.approved else "taken_down"
    updates: Dict = {
        "status": status_val,
        "available": payload.approved,
        "updatedAt": now_iso(),
    }
    if not payload.approved:
        updates["flagReason"] = payload.flagReason or "Policy or quality review failed"
    else:
        updates["flagReason"] = ""

    updated = store.update_doc("products", product_id, updates)
    actor = str(admin.get("email") or admin.get("uid") or "admin")

    create_and_push_notification(
        recipient_uid=str(updated.get("providerId", "")),
        target_role="provider",
        category="productApproved",
        title="Product Approved & Live!" if payload.approved else "Listing Needs Changes",
        body=(
            f"Your listing '{updated['title']}' is now visible to renters."
            if payload.approved
            else f"'{updated['title']}' was not approved: {updates['flagReason']}"
        ),
        target_route="/listings",
        ref_id=product_id,
    )
    store.add_audit(
        f"{actor} {'approved' if payload.approved else 'rejected'} product '{updated['title']}'",
        admin_id=str(admin.get("uid") or actor),
        action="listing_approve" if payload.approved else "listing_reject",
        collection="products",
        doc_id=product_id,
        previous_status=prev_status,
        new_status=status_val,
    )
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
def list_categories(
    search: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    _admin: Dict = Depends(verify_admin_token),
):
    cols = store.list_collections_parallel(["categories", "products"])
    cats = cols["categories"]
    products = cols["products"]

    # Compute live product count per category
    enriched = []
    for c in cats:
        cid = c.get("id")
        cname = str(c.get("name", "")).lower()
        prod_count = sum(
            1 for p in products
            if p.get("categoryId") == cid or str(p.get("categoryName", "")).lower() == cname
        )
        enriched.append({
            **c,
            "productCount": prod_count,
            "status": c.get("status", "active"),
        })

    if search:
        q = search.lower()
        enriched = [c for c in enriched if q in str(c.get("name", "")).lower()]

    # Automatic sorting: active first, then name A–Z (ignores legacy sortOrder)
    enriched.sort(key=lambda c: (0 if c.get("status", "active") == "active" else 1, str(c.get("name", "")).lower()))
    return paginate_items(enriched, page=page, limit=limit)


@router.post("/categories")
def create_category(payload: CategoryCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    existing = store.list_collection("categories")
    data = payload.model_dump()
    data.pop("sortOrder", None)
    clean_name = str(data.get("name", "")).strip()
    if any(str(c.get("name", "")).strip().lower() == clean_name.lower() for c in existing):
        raise HTTPException(status_code=409, detail=f"Category '{clean_name}' already exists")
    data["name"] = clean_name
    cat = store.create_doc("categories", {**data, "count": 0})
    store.add_audit(f"Created category {cat['name']}")
    return cat


@router.patch("/categories/{category_id}")
def update_category(category_id: str, payload: CategoryUpdate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    updated = store.update_doc("categories", category_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="Category not found")
    store.add_audit(f"Updated category {updated.get('name', category_id)}")
    return updated


@router.delete("/categories/{category_id}")
def delete_category(category_id: str, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    cat = store.get_doc("categories", category_id)
    if not cat:
        raise HTTPException(status_code=404, detail="Category not found")

    products = store.list_collection("products")
    cname = str(cat.get("name", "")).lower()
    in_use = sum(
        1 for p in products
        if p.get("categoryId") == category_id or str(p.get("categoryName", "")).lower() == cname
    )
    if in_use > 0:
        raise HTTPException(
            status_code=409,
            detail=f"Cannot delete '{cat.get('name')}' because {in_use} product(s) still use this category. Reassign or delete those products first.",
        )

    store.delete_doc("categories", category_id)
    store.add_audit(f"Deleted category {cat.get('name', category_id)}")
    return {"deleted": True, "id": category_id}
