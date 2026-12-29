from typing import Dict
import uuid

from fastapi import APIRouter, Depends, HTTPException

from app.core.security import require_roles, verify_user_token
from app.models.schemas import AdminSupportTicketUpdate, ChatReportRequest, ChatStartRequest, SupportTicketCreate
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, store

router = APIRouter(tags=["Chats & Support"])


@router.post("/chats/start")
def start_or_get_chat(payload: ChatStartRequest, user: Dict = Depends(verify_user_token)):
    """Create or fetch a participant-scoped conversation thread between renter and provider."""
    uid = user["uid"]
    user_doc = store.get_doc("users", uid) or {}
    if user_doc.get("status") in ("suspended", "banned") or (user_doc.get("permissions") or {}).get("chatAccess") is False:
        raise HTTPException(status_code=403, detail="Chat access is restricted for your account.")
    prod_key = payload.productId or "general"
    chat_id = f"{uid}_{payload.providerId}_{prod_key}"

    existing = store.get_doc("chats", chat_id)
    if existing:
        return existing

    provider_doc = store.get_doc("providers", payload.providerId) or {}
    now = now_iso()
    chat_doc = store.create_doc(
        "chats",
        {
            "id": chat_id,
            "participants": [uid, payload.providerId],
            "userId": uid,
            "userName": user_doc.get("name") or user.get("name") or "Customer",
            "userAvatar": user_doc.get("avatar", ""),
            "providerId": payload.providerId,
            "providerName": provider_doc.get("businessName") or provider_doc.get("ownerName") or "Rentiq Provider",
            "providerAvatar": provider_doc.get("avatarUrl", ""),
            "productId": payload.productId or "",
            "productTitle": payload.productTitle or "Rental Inquiry",
            "bookingId": payload.bookingId or "",
            "lastMessage": "",
            "lastMessageAt": now,
            "unreadCounts": {uid: 0, payload.providerId: 0},
            "isReported": False,
            "reportReason": "",
            "moderationStatus": "normal",
            "createdAt": now,
        },
        doc_id=chat_id,
    )
    return chat_doc


@router.post("/chats/{chat_id}/report")
def report_chat(chat_id: str, payload: ChatReportRequest, user: Dict = Depends(verify_user_token)):
    chat = store.get_doc("chats", chat_id)
    if not chat:
        raise HTTPException(status_code=404, detail="Chat not found")
    if user["uid"] not in (chat.get("participants") or []):
        raise HTTPException(status_code=403, detail="Only participants can report a chat")

    updated = store.update_doc(
        "chats",
        chat_id,
        {
            "isReported": True,
            "reportReason": payload.reason,
            "reportedBy": user["uid"],
            "moderationStatus": "flagged",
        },
    )
    store.add_audit(f"Chat {chat_id} reported for moderation")
    return updated


@router.post("/support-tickets")
def submit_support_ticket(payload: SupportTicketCreate, user: Dict = Depends(verify_user_token)):
    uid = user["uid"]
    user_doc = store.get_doc("users", uid) or {}
    tid = f"TKT-{uuid.uuid4().hex[:6].upper()}"
    ticket = store.create_doc(
        "support_tickets",
        {
            "userId": uid,
            "userName": user_doc.get("name") or user.get("name") or "User",
            "userRole": user_doc.get("role", "user"),
            "email": user_doc.get("email") or user.get("email", ""),
            "subject": payload.subject,
            "message": payload.message,
            "bookingId": payload.bookingId or "",
            "status": "open",
            "adminReply": "",
            "createdAt": now_iso(),
            "updatedAt": now_iso(),
        },
        doc_id=tid,
    )
    store.add_audit(f"Support ticket {tid} submitted by {ticket['userName']}")
    return ticket


@router.get("/admin/support-tickets")
def list_support_tickets(_admin: Dict = Depends(require_roles(["support_lead"]))):
    items = store.list_collection("support_tickets", limit=100, order_by_desc="createdAt")
    items.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    return {"items": items}


@router.patch("/admin/support-tickets/{ticket_id}")
def reply_support_ticket(
    ticket_id: str,
    payload: AdminSupportTicketUpdate,
    _admin: Dict = Depends(require_roles(["support_lead"])),
):
    updated = store.update_doc(
        "support_tickets",
        ticket_id,
        {
            "status": payload.status,
            "adminReply": payload.adminReply or "",
            "updatedAt": now_iso(),
        },
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Support ticket not found")

    if payload.adminReply:
        create_and_push_notification(
            recipient_uid=str(updated.get("userId", "")),
            target_role=str(updated.get("userRole", "user")),
            category="booking",
            title=f"Support Reply ({ticket_id})",
            body=payload.adminReply[:140],
            target_route="/support",
            ref_id=ticket_id,
            event_type="ticket_updated",
        )
    store.add_audit(f"Updated ticket {ticket_id} -> {payload.status}")
    return updated


@router.get("/admin/chats")
def list_chats_for_moderation(_admin: Dict = Depends(require_roles(["support_lead"]))):
    # Omit order_by so older chat docs without lastMessageAt are not silently excluded by Firestore.
    items = store.list_collection("chats", limit=100)
    items.sort(key=lambda c: (not bool(c.get("isReported")), str(c.get("lastMessageAt", ""))), reverse=False)
    return {"items": items}


@router.patch("/admin/chats/{chat_id}/moderate")
def moderate_chat(
    chat_id: str,
    body: Dict,
    _admin: Dict = Depends(require_roles(["support_lead"])),
):
    status_val = str(body.get("moderationStatus", "normal"))
    if status_val not in ("normal", "flagged", "closed"):
        raise HTTPException(status_code=400, detail="Invalid moderationStatus")
    updated = store.update_doc(
        "chats",
        chat_id,
        {"moderationStatus": status_val, "isReported": status_val == "flagged"},
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Chat not found")
    store.add_audit(f"Moderated chat {chat_id} -> {status_val}")
    return updated
