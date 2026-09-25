import json
import os

from supabase import create_client

supabase = create_client(
    os.environ["SUPABASE_URL"],
    os.environ["SUPABASE_SERVICE_KEY"],
)

# Firebase is completely optional.
_firebase_ready = False
messaging = None

try:
    import firebase_admin
    from firebase_admin import credentials
    from firebase_admin import messaging as firebase_messaging

    _service_account_json = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON")

    if _service_account_json:
        try:
            if not firebase_admin._apps:
                service_account = json.loads(_service_account_json)
                cred = credentials.Certificate(service_account)
                firebase_admin.initialize_app(cred)

            _firebase_ready = True
            messaging = firebase_messaging

        except Exception as e:
            print(f"Firebase init failed; push disabled: {e}")

except Exception as e:
    print(f"Firebase unavailable; push disabled: {e}")


def _admin_fcm_tokens() -> list[str]:
    if not _firebase_ready:
        return []

    try:
        # One system admin — token can live on the existing profile row.
        rows = (
            supabase.table("profiles")
            .select("fcm_token")
            .eq("role", "admin")
            .execute()
            .data
        )

        return [
            row["fcm_token"]
            for row in rows
            if row.get("fcm_token")
        ]

    except Exception as e:
        # Missing fcm_token column, RLS issue, etc. must never block generation.
        print(f"Admin push-token lookup failed; push skipped: {e}")
        return []


def notify_admin_new_batch(rung_key: int, staged_count: int):
    title = "New words ready for review"
    body = (
        f"{staged_count} word(s) generated for rung {rung_key} "
        "— check the review queue."
    )

    # PUSH — completely independent
    if _firebase_ready and messaging is not None:
        for token in _admin_fcm_tokens():
            try:
                messaging.send(
                    messaging.Message(
                        notification=messaging.Notification(
                            title=title,
                            body=body,
                        ),
                        token=token,
                    )
                )
            except Exception as e:
                print(f"FCM push failed: {e}")

    # EMAIL — completely independent from push
    try:
        supabase.functions.invoke(
            "send-admin-email",
            invoke_options={
                "body": {
                    "subject": title,
                    "body": body,
                }
            },
        )
    except Exception as e:
        print(
            "Admin email failed; generation is unaffected: "
            f"{e}"
        )