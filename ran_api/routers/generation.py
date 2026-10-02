from fastapi import APIRouter, BackgroundTasks, HTTPException
from pydantic import BaseModel

from ..services.generation_pipeline import (
    generate_rung_batch,
    stage_candidates,
    approve_word,
    reject_word,
    supabase,
)
from ..services.notifications import notify_admin_new_batch

router = APIRouter(prefix="/generation", tags=["generation"])


class TriggerRequest(BaseModel):
    activity_id: str
    rung_key: int | None = None
    # Backward-compatible alias for the old manual endpoint.
    level_number: int | None = None
    visible_level_number: int | None = None
    batch_size: int = 10


async def _run_pipeline(
    *,
    activity_id: str,
    rung_key: int,
    visible_level_number: int,
    batch_size: int,
):
    approved, rejected = generate_rung_batch(rung_key=rung_key, n=batch_size)
    if not approved and not rejected:
        return
    staged_ids = await stage_candidates(
        approved,
        rejected,
        rung_key=rung_key,
        activity_id=activity_id,
        visible_level_number=visible_level_number,
    )
    if staged_ids:
        notify_admin_new_batch(rung_key, len(staged_ids))


@router.post("/trigger")
async def trigger_generation(req: TriggerRequest, background_tasks: BackgroundTasks):
    rung_key = req.rung_key if req.rung_key is not None else req.level_number
    if rung_key is None or rung_key not in range(0, 5):
        raise HTTPException(status_code=400, detail="rung_key must be 0-4")

    activity = (
        supabase.table("activities")
        .select("id,code")
        .eq("id", req.activity_id)
        .maybe_single()
        .execute()
        .data
    )
    if not activity:
        raise HTTPException(status_code=404, detail="activity not found")

    # The current generator is specifically designed for Sound Smash phonics
    # words. Refuse to generate mismatched content for unrelated activities.
    if activity.get("code") != "sound_smash":
        raise HTTPException(
            status_code=400,
            detail="automatic rung generation is currently supported for sound_smash only",
        )

    visible_level = req.visible_level_number
    if visible_level is None:
        # Generic storage projection for the 5 internal rungs into the
        # existing 3-level activity_words schema.
        visible_level = 1 if rung_key <= 1 else (2 if rung_key == 2 else 3)

    batch_size = max(1, min(int(req.batch_size), 10))

    background_tasks.add_task(
        _run_pipeline,
        activity_id=req.activity_id,
        rung_key=rung_key,
        visible_level_number=visible_level,
        batch_size=batch_size,
    )
    return {
        "status": "queued",
        "activity_id": req.activity_id,
        "rung_key": rung_key,
        "visible_level_number": visible_level,
        "batch_size": batch_size,
    }


@router.get("/pending")
def list_pending():
    logs = (
        supabase.table("word_generation_log")
        .select(
            "id, word_id, target_level_number, target_rung, target_visible_level, "
            "activity_id, generation_spec, status, proposed_at"
        )
        .eq("status", "draft")
        .order("proposed_at", desc=True)
        .execute()
        .data
    )
    result = []
    for log in logs:
        if not log["word_id"]:
            continue
        word = (
            supabase.table("words")
            .select(
                "id, word_text, ipa_transcription, syllable_count, is_real_word, "
                "audio_normal_url, elo_difficulty, "
                "word_phonemes(position, grapheme_text, phonemes(ipa_symbol, display_label))"
            )
            .eq("id", log["word_id"])
            .maybe_single()
            .execute()
            .data
        )
        if word:
            result.append({
                **word,
                "activity_id": log.get("activity_id"),
                "target_rung": log.get("target_rung", log.get("target_level_number")),
                "target_level_number": log.get("target_visible_level", log.get("target_level_number")),
                "generation_spec": log["generation_spec"],
                "proposed_at": log["proposed_at"],
            })
    return {"pending": result}


class ApproveRequest(BaseModel):
    word_id: str


@router.post("/approve")
def approve(req: ApproveRequest):
    approve_word(req.word_id)
    return {"status": "approved"}


class RejectRequest(BaseModel):
    word_id: str
    reason: str = ""


@router.post("/reject")
def reject(req: RejectRequest):
    reject_word(req.word_id, req.reason)
    return {"status": "rejected"}
