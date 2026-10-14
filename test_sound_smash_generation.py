import os
import asyncio
import httpx
from dotenv import load_dotenv
from supabase import create_client

CHILD_ID = "893996f8-a8ec-4829-81de-90ad4b8f2d5b"
SOUND_SMASH_ID = "30f00798-a2f5-4f78-88dd-3b77d312bf6f"
API_BASE = "http://127.0.0.1:8000"

load_dotenv("assets/.env", override=True)

supabase = create_client(
    os.environ["SUPABASE_URL"],
    os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    or os.environ["SUPABASE_SERVICE_KEY"],
)


def get_current_rung():
    response = (
        supabase.table("activity_progress")
        .select(
            "current_rung,placement_rung,highest_unlocked_rung,"
            "unlocked_level,last_change_reason"
        )
        .eq("child_id", CHILD_ID)
        .eq("activity_id", SOUND_SMASH_ID)
        .limit(1)
        .execute()
    )
    rows = getattr(response, "data", None) or []
    if not rows:
        raise RuntimeError(
            "No Sound Smash activity_progress row exists for this child."
        )
    return rows[0]


async def main():
    progress = get_current_rung()
    rung = int(progress.get("current_rung") or 0)

    print("\\n=== SOUND SMASH ADAPTIVE GENERATION DEMO ===")
    print(f"[demo] child_id={CHILD_ID}")
    print(f"[demo] activity=Sound Smash ({SOUND_SMASH_ID})")
    print(f"[demo] current_rung=R{rung}")
    print(f"[demo] placement_rung={progress.get('placement_rung')}")
    print(
        f"[demo] highest_unlocked_rung="
        f"{progress.get('highest_unlocked_rung')}"
    )
    print(
        f"[demo] last_change_reason="
        f"{progress.get('last_change_reason')}"
    )
    print(
        "[demo] Backend will now: classify existing approved words by "
        "linguistic complexity -> reuse suitable words -> calculate the "
        "true shortage -> generate only what is missing."
    )

    payload = {
        "activity_id": SOUND_SMASH_ID,
        "rung_key": rung,
        "batch_size": 30,
    }

    async with httpx.AsyncClient(timeout=30.0) as client:
        response = await client.post(
            f"{API_BASE}/generation/trigger",
            json=payload,
        )

        print(
            f"[demo] POST /generation/trigger -> "
            f"HTTP {response.status_code}"
        )
        print(f"[demo] response: {response.text}")
        response.raise_for_status()

    print("[demo] Background task queued.")
    print("[demo] Watch the Uvicorn terminal for the complete flow.")


if __name__ == "__main__":
    asyncio.run(main())
