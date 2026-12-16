import json
import logging
import os

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event, context):
    records = event.get("Records", [])

    for record in records:
        message_id = record["messageId"]
        receive_count = record["attributes"]["ApproximateReceiveCount"]
        body = record["body"]
        logger.info(
            "message_id=%s receive_count=%s body=%s", message_id, receive_count, body
        )

        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            payload = {}

        # 失敗時の挙動（再試行・DLQ移動）の検証用
        if payload.get("action") == "fail" and os.environ.get("FAIL_ENABLED") == "true":
            raise RuntimeError(f"intentional failure message_id={message_id}")

    return {"processed": len(records)}