from fastapi import APIRouter, BackgroundTasks, HTTPException
from pydantic import BaseModel

from services.generation_pipeline import (
    generate_rung_batch,
    stage_candidates,
    approve_word,
    reject_word,
    supabase,
    ensure_activity_rung_pool,
)
from services.notifications import notify_admin_new_batch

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
    print(
        f"[generation] Trigger received: activity_id={activity_id}, "
        f"rung=R{rung_key}, target_pool=30"
    )

    pool = ensure_activity_rung_pool(
        activity_id=activity_id,
        rung_key=rung_key,
        visible_level_number=visible_level_number,
        target_pool_size=30,
    )

    missing = int(pool["missing"])

    if missing <= 0:
        print(
            f"[generation] R{rung_key} pool satisfied entirely by existing "
            "approved words. No LLM generation needed."
        )
        return

    target_new_drafts = min(missing, max(1, int(batch_size)))
    staged_total = 0
    generation_pass = 0
    max_generation_passes = 3

    print(
        f"[generation] True shortage for R{rung_key}: {missing}. "
        f"This trigger will try to stage {target_new_drafts} new draft word(s)."
    )

    while (
        staged_total < target_new_drafts
        and generation_pass < max_generation_passes
    ):
        generation_pass += 1
        still_needed = target_new_drafts - staged_total

        print(
            f"[generation] Generation pass "
            f"{generation_pass}/{max_generation_passes}: "
            f"need {still_needed} more staged draft(s)."
        )

        approved, rejected = generate_rung_batch(
            rung_key=rung_key,
            n=still_needed,
        )

        if not approved and not rejected:
            print(
                "[generation] No candidates produced after LLM retries; "
                "ending this trigger safely."
            )
            break

        staged_ids = await stage_candidates(
            approved,
            rejected,
            rung_key=rung_key,
            activity_id=activity_id,
            visible_level_number=visible_level_number,
        )

        staged_total += len(staged_ids)

        print(
            f"[generation] Pass {generation_pass} staged "
            f"{len(staged_ids)} word(s); total staged="
            f"{staged_total}/{target_new_drafts}."
        )

        if not staged_ids:
            break

    print(
        f"[generation] Trigger complete for R{rung_key}: "
        f"reused={pool['reused']}, "
        f"existing_linked={pool['linked_before']}, "
        f"new_drafts_staged={staged_total}, "
        f"requested_new_drafts={target_new_drafts}."
    )

    if staged_total:
        notify_admin_new_batch(rung_key, staged_total)


@router.post("/trigger")
async def trigger_generation(
    req: TriggerRequest,
    background_tasks: BackgroundTasks,
):
    rung_key = (
        req.rung_key
        if req.rung_key is not None
        else req.level_number
    )

    if rung_key is None or rung_key not in range(0, 5):
        raise HTTPException(
            status_code=400,
            detail="rung_key must be 0-4",
        )

    activity_response = (
        supabase.table("activities")
        .select("id,code,name")
        .eq("id", req.activity_id)
        .limit(1)
        .execute()
    )
    activity_rows = getattr(activity_response, "data", None) or []
    activity = activity_rows[0] if activity_rows else None

    if not activity:
        raise HTTPException(
            status_code=404,
            detail="activity not found",
        )

    if activity.get("code") != "sound_smash":
        raise HTTPException(
            status_code=400,
            detail=(
                "automatic rung generation is currently "
                "supported for sound_smash only"
            ),
        )

    visible_level = req.visible_level_number

    if visible_level is None:
        visible_level = (
            1 if rung_key <= 1
            else (2 if rung_key == 2 else 3)
        )

    batch_size = max(1, min(int(req.batch_size), 30))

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


def _visible_level_from_rung(rung: int | None) -> int:
    rung = int(rung or 0)
    if rung <= 1:
        return 1
    if rung == 2:
        return 2
    return 3


@router.get("/pending")
def list_pending():
    log_response = (
        supabase.table("word_generation_log")
        .select(
            "id,word_id,target_level_number,target_rung,"
            "target_visible_level,activity_id,generation_spec,"
            "status,proposed_at"
        )
        .eq("status", "draft")
        .order("proposed_at", desc=True)
        .execute()
    )
    logs = getattr(log_response, "data", None) or []

    # The generator currently supports Sound Smash only. This fallback is
    # useful for older draft rows that were created before activity context
    # was added to word_generation_log.
    sound_smash_response = (
        supabase.table("activities")
        .select("id,code,name")
        .eq("code", "sound_smash")
        .limit(1)
        .execute()
    )
    sound_smash_rows = (
        getattr(sound_smash_response, "data", None) or []
    )
    sound_smash = (
        sound_smash_rows[0]
        if sound_smash_rows
        else None
    )

    result = []

    for log in logs:
        word_id = log.get("word_id")
        if not word_id:
            continue

        word_response = (
            supabase.table("words")
            .select(
                "id,word_text,ipa_transcription,syllable_count,"
                "is_real_word,audio_normal_url,elo_difficulty,status,"
                "word_phonemes("
                "position,grapheme_text,"
                "phonemes(ipa_symbol,display_label)"
                ")"
            )
            .eq("id", word_id)
            .limit(1)
            .execute()
        )
        word_rows = getattr(word_response, "data", None) or []
        word = word_rows[0] if word_rows else None

        if not word:
            continue

        rung = log.get("target_rung")
        if rung is None:
            rung = log.get("target_level_number")
        rung = int(rung or 0)

        visible_level = log.get("target_visible_level")
        if visible_level is None or int(visible_level) <= 0:
            visible_level = _visible_level_from_rung(rung)
        else:
            visible_level = int(visible_level)

        activity_id = log.get("activity_id")
        activity = None

        if activity_id:
            activity_response = (
                supabase.table("activities")
                .select("id,code,name")
                .eq("id", activity_id)
                .limit(1)
                .execute()
            )
            activity_rows = (
                getattr(activity_response, "data", None) or []
            )
            activity = (
                activity_rows[0]
                if activity_rows
                else None
            )

        # Legacy generated drafts may not have activity_id populated.
        if activity is None and sound_smash is not None:
            activity = sound_smash
            activity_id = sound_smash["id"]

        result.append({
            **word,
            "activity_id": activity_id,
            "activity_code": (
                activity.get("code")
                if activity
                else None
            ),
            "activity_name": (
                activity.get("name")
                if activity
                else None
            ),
            "target_rung": rung,
            "target_visible_level": visible_level,
            # Keep this alias for older Flutter code.
            "target_level_number": visible_level,
            "generation_spec": log.get("generation_spec"),
            "proposed_at": log.get("proposed_at"),
            "generation_log_id": log.get("id"),
        })

    return {"pending": result}


class ApproveRequest(BaseModel):
    word_id: str
    # Optional compatibility fields. New backend code does not need these,
    # but accepting them allows older/newer clients to coexist safely.
    activity_id: str | None = None
    level_number: int | None = None


@router.post("/approve")
def approve(req: ApproveRequest):
    try:
        approve_word(
            req.word_id,
            fallback_activity_id=req.activity_id,
            fallback_level_number=req.level_number,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=400,
            detail=str(exc),
        ) from exc

    return {"status": "approved"}


class RejectRequest(BaseModel):
    word_id: str
    reason: str = ""


@router.post("/reject")
def reject(req: RejectRequest):
    try:
        reject_word(req.word_id, req.reason)
    except ValueError as exc:
        raise HTTPException(
            status_code=400,
            detail=str(exc),
        ) from exc

    return {"status": "rejected"}
