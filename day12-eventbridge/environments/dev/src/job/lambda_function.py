import json
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event, context):
    logger.info("received request_id=%s event=%s", context.aws_request_id, json.dumps(event))

    if event.get("action") == "fail":
        # 関数エラー時の挙動の検証用
        raise RuntimeError("intentional failure")

    return {"ok": True, "action": event.get("action")}