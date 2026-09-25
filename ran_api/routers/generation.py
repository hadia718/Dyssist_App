from fastapi import APIRouter, BackgroundTasks
from pydantic import BaseModel

from services.generation_pipeline import generate_rung_batch, stage_candidates
from services.notifications import notify_admin_new_batch
from services.generation_pipeline import approve_word, reject_word, supabase

router = APIRouter(prefix="/generation", tags=["generation"])


class TriggerRequest(BaseModel):
    activity_id: str
    level_number: int
    batch_size: int = 10


async def _run_pipeline(level_number: int, batch_size: int):
    approved, rejected = generate_rung_batch(rung_key=level_number, n=batch_size)
    if not approved and not rejected:
        return
    staged_ids = await stage_candidates(approved, rejected, rung_key=level_number)
    if staged_ids:
        notify_admin_new_batch(level_number, len(staged_ids))


@router.post("/trigger")
async def trigger_generation(req: TriggerRequest, background_tasks: BackgroundTasks):
    background_tasks.add_task(_run_pipeline, req.level_number, req.batch_size)
    return {"status": "queued"}

@router.get("/pending")
def list_pending():
    logs = (
        supabase.table("word_generation_log")
        .select("id, word_id, target_level_number, generation_spec, status, proposed_at")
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
                "target_level_number": log["target_level_number"],
                "generation_spec": log["generation_spec"],
                "proposed_at": log["proposed_at"],
            })
    return {"pending": result}


class ApproveRequest(BaseModel):
    word_id: str
    activity_id: str
    level_number: int
    skill_tag: str = ""
    position: int | None = None


@router.post("/approve")
def approve(req: ApproveRequest):
    approve_word(req.word_id, req.activity_id, req.level_number, req.skill_tag, req.position)
    return {"status": "approved"}


class RejectRequest(BaseModel):
    word_id: str
    reason: str = ""


@router.post("/reject")
def reject(req: RejectRequest):
    reject_word(req.word_id, req.reason)
    return {"status": "rejected"}