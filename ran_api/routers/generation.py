import asyncio

from fastapi import APIRouter, BackgroundTasks, File, Form, Header, HTTPException, UploadFile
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
import auth_guard
from services import content_generation as cg

# (activity_id, rung) pairs being generated right now. A second trigger for
# the same pool while one is running is ignored instead of racing it.
_INFLIGHT: set[tuple[str, int]] = set()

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

    # These helpers are synchronous (HTTP to Supabase / Groq). Run them in a
    # worker thread so the single uvicorn worker keeps serving the app.
    pool = await asyncio.to_thread(
        ensure_activity_rung_pool,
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

        approved, rejected = await asyncio.to_thread(
            generate_rung_batch,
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
    authorization: str | None = Header(default=None),
):
    auth_guard.require_user(authorization)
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

    code = activity.get("code")
    if code not in cg.SUPPORTED_CODES:
        raise HTTPException(
            status_code=400,
            detail=(
                f"automatic generation is not available for '{code}'. "
                f"Supported: {', '.join(sorted(cg.SUPPORTED_CODES))}"
            ),
        )

    # Games other than Sound Smash are driven by their visible level 1-3.
    # Sound-Smash-shaped games (sound_to_spell, monster_names) map that level
    # to a Sound Smash rung; the rest use their own generic profile.
    generic_level = None
    if code != "sound_smash":
        generic_level = cg.level_for(code, rung_key, req.visible_level_number)
        if code in cg.PHONICS_REUSE:
            rung_key = cg.PHONICS_REUSE[code][generic_level]

    visible_level = req.visible_level_number
    if generic_level is not None:
        visible_level = generic_level

    if visible_level is None:
        visible_level = (
            1 if rung_key <= 1
            else (2 if rung_key == 2 else 3)
        )

    batch_size = max(1, min(int(req.batch_size), 30))

    key = (req.activity_id, generic_level if (generic_level and code not in cg.PHONICS_REUSE) else rung_key)
    if key in _INFLIGHT:
        return {"status": "already_running", "activity_id": req.activity_id, "rung_key": rung_key}
    _INFLIGHT.add(key)

    async def _guarded():
        try:
            if code in cg.PROFILES:
                done = await cg.run_generic_pipeline(
                    activity_id=req.activity_id, code=code,
                    level=generic_level, batch_size=batch_size,
                )
                if done["staged"]:
                    notify_admin_new_batch(generic_level, done["staged"])
            else:
                await _run_pipeline(
                    activity_id=req.activity_id,
                    rung_key=rung_key,
                    visible_level_number=visible_level,
                    batch_size=batch_size,
                )
        finally:
            _INFLIGHT.discard(key)

    background_tasks.add_task(_guarded)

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
def list_pending(authorization: str | None = Header(default=None)):
    auth_guard.require_admin(authorization)
    log_response = (
        supabase.table("word_generation_log")
        .select(
            "id,word_id,target_level_number,target_rung,"
            "target_visible_level,activity_id,generation_spec,"
            "status,proposed_at,payload"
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
                "content_type,image_url,"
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
            "payload": log.get("payload"),
        })

    return {"pending": result}


class ApproveRequest(BaseModel):
    word_id: str
    # Optional compatibility fields. New backend code does not need these,
    # but accepting them allows older/newer clients to coexist safely.
    activity_id: str | None = None
    level_number: int | None = None


@router.post("/approve")
def approve(req: ApproveRequest, authorization: str | None = Header(default=None)):
    auth_guard.require_admin(authorization)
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
def reject(req: RejectRequest, authorization: str | None = Header(default=None)):
    auth_guard.require_admin(authorization)
    try:
        reject_word(req.word_id, req.reason)
    except ValueError as exc:
        raise HTTPException(
            status_code=400,
            detail=str(exc),
        ) from exc

    return {"status": "rejected"}


@router.post("/image")
async def upload_image(
    word_id: str = Form(...),
    file: UploadFile = File(...),
    authorization: str | None = Header(default=None),
):
    """Admin uploads a picture for a draft/approved word (e.g. a Fill the
    Blank scene). Stored in the public bucket and saved as words.image_url."""
    auth_guard.require_admin(authorization)
    ext = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp"}.get(file.content_type or "")
    if not ext:
        raise HTTPException(status_code=400, detail="Upload a PNG, JPEG or WebP image.")
    data = await file.read()
    if not data or len(data) > 4 * 1024 * 1024:
        raise HTTPException(status_code=400, detail="Image must be between 1 byte and 4 MB.")
    path = f"images/{word_id}.{ext}"
    supabase.storage.from_("words").upload(
        path, data, {"content-type": file.content_type, "upsert": "true"})
    url = supabase.storage.from_("words").get_public_url(path)
    supabase.table("words").update({"image_url": url}).eq("id", word_id).execute()
    return {"status": "ok", "image_url": url}
