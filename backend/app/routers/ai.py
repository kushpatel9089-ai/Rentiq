"""Rentiq AI Assistant router with SSE streaming, owner-scoped history,
feedback logging, and Admin controls.
"""
from __future__ import annotations

import asyncio
import json
import secrets
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

from app.core.config import get_settings
from app.core.security import require_roles, verify_user_token
from app.services.ai_service import (
    generate_assistant_reply,
    get_ai_config,
    save_chat_turn,
)
from app.services.quota_service import get_free_limits_snapshot
from app.services.store import now_iso, store

router = APIRouter(tags=["AI Assistant"])


class AiChatMessage(BaseModel):
    role: str
    text: str


class AiChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=1200)
    sessionId: Optional[str] = None
    history: List[AiChatMessage] = Field(default_factory=list)


class AiFeedbackRequest(BaseModel):
    sessionId: str
    messageId: str
    rating: str = Field(..., pattern="^(up|down)$")
    comment: Optional[str] = ""


@router.post("/ai/chat")
async def ai_chat_stream(payload: AiChatRequest, user: Dict = Depends(verify_user_token)):
    """Stream Rentiq Assistant reply over Server-Sent Events (SSE)."""
    uid = str(user["uid"])
    session_id = (payload.sessionId or f"s_{secrets.token_hex(6)}").strip()[:64]
    hist = [{"role": m.role, "text": m.text} for m in payload.history[-8:]]

    async def event_stream():
        # Immediately emit session metadata so UI can render without waiting on LLM
        yield f"data: {json.dumps({'type': 'meta', 'sessionId': session_id})}\n\n"
        result = await generate_assistant_reply(
            uid=uid,
            user_text=payload.message,
            history=hist,
        )
        saved = save_chat_turn(uid, session_id, payload.message, result)
        reply = result.get("reply") or ""
        # Stream chunks cleanly for natural typing UX without extra API cost
        words = reply.split(" ")
        chunk_size = 4
        for i in range(0, len(words), chunk_size):
            piece = " ".join(words[i : i + chunk_size])
            if i + chunk_size < len(words):
                piece += " "
            yield f"data: {json.dumps({'type': 'delta', 'text': piece})}\n\n"
            await asyncio.sleep(0.025)

        yield f"data: {json.dumps({'type': 'done', 'source': result.get('source', ''), 'cards': result.get('cards', []), 'links': result.get('links', []), 'messageId': saved.get('assistantMessageId', '')})}\n\n"

    return StreamingResponse(
        event_stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


@router.get("/ai/sessions")
def list_my_ai_sessions(user: Dict = Depends(verify_user_token)):
    uid = str(user["uid"])
    if get_settings().demo_mode:
        return {"sessions": []}
    try:
        from app.core.firebase import get_db
        db = get_db()
        snaps = (
            db.collection("aiChats")
            .document(uid)
            .collection("sessions")
            .order_by("updatedAt", direction="DESCENDING")
            .limit(20)
            .stream()
        )
        sessions = [{**s.to_dict(), "id": s.id} for s in snaps]
        return {"sessions": sessions}
    except Exception:
        return {"sessions": []}


@router.delete("/ai/history")
def delete_my_ai_history(user: Dict = Depends(verify_user_token)):
    uid = str(user["uid"])
    deleted = 0
    if not get_settings().demo_mode:
        try:
            from app.core.firebase import get_db
            db = get_db()
            sessions_ref = db.collection("aiChats").document(uid).collection("sessions")
            for sess in sessions_ref.stream():
                for msg in sess.reference.collection("messages").stream():
                    msg.reference.delete()
                sess.reference.delete()
                deleted += 1
        except Exception as exc:
            raise HTTPException(status_code=500, detail=f"Failed to delete chat history: {exc}") from exc
    return {"deleted": True, "sessionsRemoved": deleted}


@router.post("/ai/feedback")
def submit_ai_feedback(payload: AiFeedbackRequest, user: Dict = Depends(verify_user_token)):
    uid = str(user["uid"])
    if payload.rating == "down":
        store.create_doc(
            "ai_feedback_reports",
            {
                "uid": uid,
                "sessionId": payload.sessionId,
                "messageId": payload.messageId,
                "rating": "down",
                "comment": (payload.comment or "")[:300],
                "createdAt": now_iso(),
            },
        )
    if not get_settings().demo_mode:
        try:
            from app.core.firebase import get_db
            db = get_db()
            (
                db.collection("aiChats")
                .document(uid)
                .collection("sessions")
                .document(payload.sessionId)
                .collection("messages")
                .document(payload.messageId)
                .set({"feedback": payload.rating}, merge=True)
            )
        except Exception:
            pass
    return {"recorded": True}


@router.get("/admin/ai/stats")
def get_admin_ai_stats(_admin: Dict = Depends(require_roles(["super_admin"]))):
    snap = get_free_limits_snapshot()
    flagged = store.list_collection("ai_feedback_reports")[-30:]
    return {
        "aiConfig": get_ai_config(),
        "quota": snap["services"]["gemini"],
        "cache": snap["cache"],
        "flagged": flagged,
    }


@router.patch("/admin/ai/config")
def update_admin_ai_config(
    payload: Dict[str, Any],
    _admin: Dict = Depends(require_roles(["super_admin"])),
):
    existing = store.get_doc("app_config", "public") or {}
    ai_cfg = dict(existing.get("ai") or {})
    for key in ("enabled", "model", "systemPrompt", "retentionDays"):
        if key in payload:
            ai_cfg[key] = payload[key]
    if isinstance(payload.get("limits"), dict):
        lim = dict(ai_cfg.get("limits") or {})
        lim.update(payload["limits"])
        ai_cfg["limits"] = lim
    store.set_doc("app_config", "public", {"ai": ai_cfg, "updatedAt": now_iso()}, merge=True)
    return {"saved": True, "ai": ai_cfg}
