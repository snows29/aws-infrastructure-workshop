import json
import logging
import os
import uuid

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

sqs = boto3.client("sqs")
QUEUE_URL = os.environ["QUEUE_URL"]


def lambda_handler(event, context):
    event = event or {}

    # requestId はメッセージの識別子（Step Functionsの実行名になる）。手動実行では指定もできる
    request_id = event.get("request_id") or str(uuid.uuid4())
    action = event.get("action", "ok")
    source = "scheduler" if "scheduled_time" in event else "manual"

    # 本文は requestId と action のみにする（同じ要求なら、Step Functionsへの入力も常に同じになる）
    body = {"requestId": request_id, "action": action}
    response = sqs.send_message(QueueUrl=QUEUE_URL, MessageBody=json.dumps(body))

    logger.info(
        "sent request_id=%s action=%s message_id=%s source=%s",
        request_id, action, response["MessageId"], source,
    )
    return {"requestId": request_id, "messageId": response["MessageId"]}