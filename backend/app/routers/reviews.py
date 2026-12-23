from typing import Dict

from fastapi import APIRouter, Depends, HTTPException

from app.core.security import require_roles, verify_user_token
from app.models.schemas import ReviewCreateRequest
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, store

router = APIRouter(tags=["Reviews"])


def _recompute_product_and_provider_ratings(product_id: str, provider_id: str) -> None:
    published = [
        r for r in store.list_collection("reviews")
        if r.get("status") == "published"
    ]
    prod_reviews = [r for r in published if r.get("productId") == product_id]
    avg_prod = (
        round(sum(float(r.get("rating", 0)) for r in prod_reviews) / len(prod_reviews), 1)
        if prod_reviews
        else 0.0
    )
    store.update_doc("products", product_id, {"rating": avg_prod, "reviewCount": len(prod_reviews)})

    prov_reviews = [r for r in published if r.get("providerId") == provider_id]
    avg_prov = (
        round(sum(float(r.get("rating", 0)) for r in prov_reviews) / len(prov_reviews), 1)
        if prov_reviews
        else 0.0
    )
    store.update_doc("providers", provider_id, {"rating": avg_prov, "reviewCount": len(prov_reviews)})


@router.post("/reviews")
def submit_review(payload: ReviewCreateRequest, user: Dict = Depends(verify_user_token)):
    """Create verified review for a completed rental and recalculate product/provider ratings."""
    booking = store.get_doc("bookings", payload.bookingId)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    if booking.get("userId") != user["uid"]:
        raise HTTPException(status_code=403, detail="Only the renter can review this booking")
    if booking.get("stage") not in ("completed", "returned"):
        raise HTTPException(status_code=400, detail="You can review only after rental return is completed.")
    if booking.get("hasReviewed"):
        raise HTTPException(status_code=409, detail="This booking has already been reviewed.")

    user_doc = store.get_doc("users", user["uid"]) or {}
    review = store.create_doc(
        "reviews",
        {
            "bookingId": payload.bookingId,
            "productId": booking.get("productId", ""),
            "productTitle": booking.get("productTitle", ""),
            "providerId": booking.get("providerId", ""),
            "userId": user["uid"],
            "reviewerName": user_doc.get("name") or booking.get("userName", "Verified Renter"),
            "reviewerAvatar": user_doc.get("avatar", ""),
            "rating": payload.rating,
            "tags": payload.tags,
            "comment": payload.comment,
            "photoUrls": payload.photoUrls,
            "status": "published",
            "createdAt": now_iso(),
        },
    )
    store.update_doc("bookings", payload.bookingId, {"hasReviewed": True, "updatedAt": now_iso()})
    _recompute_product_and_provider_ratings(booking.get("productId", ""), booking.get("providerId", ""))

    create_and_push_notification(
        recipient_uid=str(booking.get("providerId", "")),
        target_role="provider",
        category="review",
        title=f"New {payload.rating:.1f}★ Review Received",
        body=f"{review['reviewerName']} rated {booking.get('productTitle')}: \"{payload.comment[:70]}\"",
        target_route="/provider-reviews",
        ref_id=review["id"],
    )
    return review


@router.get("/admin/reviews")
def list_admin_reviews(_admin: Dict = Depends(require_roles(["support_lead"]))):
    items = store.list_collection("reviews", limit=100, order_by_desc="createdAt")
    items.sort(key=lambda r: str(r.get("createdAt", "")), reverse=True)
    return {"items": items}


@router.patch("/admin/reviews/{review_id}")
def moderate_review(
    review_id: str,
    body: Dict,
    _admin: Dict = Depends(require_roles(["support_lead"])),
):
    new_status = str(body.get("status", "")).strip()
    if new_status not in ("published", "hidden"):
        raise HTTPException(status_code=400, detail="status must be 'published' or 'hidden'")
    updated = store.update_doc("reviews", review_id, {"status": new_status})
    if not updated:
        raise HTTPException(status_code=404, detail="Review not found")
    _recompute_product_and_provider_ratings(updated.get("productId", ""), updated.get("providerId", ""))
    store.add_audit(f"Moderated review {review_id} -> {new_status}")
    return updated
