import json
import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

sfn = boto3.client("stepfunctions")
STATE_MACHINE_ARN = os.environ["STATE_MACHINE_ARN"]
DUPLICATE_AS_SUCCESS = os.environ.get("DUPLICATE_AS_SUCCESS", "true") == "true"


def lambda_handler(event, context):
    for record in event["Records"]:
        message_id = record["messageId"]
        receive_count = record["attributes"]["ApproximateReceiveCount"]
        body = json.loads(record["body"])
        request_id = body["requestId"]
        action = body.get("action", "ok")

        logger.info(
            "received request_id=%s action=%s message_id=%s receive_count=%s",
            request_id, action, message_id, receive_count,
        )

        # Lambda B自身の失敗（SQSの再試行・DLQの検証用）
        if action == "b_fail":
            raise RuntimeError(f"intentional failure request_id={request_id}")

        # 実行名は requestId。入力は requestId と action のみ（同じメッセージなら常に同じ入力）
        sfn_input = json.dumps({"requestId": request_id, "action": action}, sort_keys=True)

        try:
            response = sfn.start_execution(
                stateMachineArn=STATE_MACHINE_ARN,
                name=request_id,
                input=sfn_input,
            )
            logger.info("started request_id=%s execution_arn=%s", request_id, response["executionArn"])
        except sfn.exceptions.ExecutionAlreadyExists:
            # 同じ実行名の実行が完了済み（または入力が違う）場合は、重複メッセージとして扱う
            if not DUPLICATE_AS_SUCCESS:
                raise
            logger.warning("duplicate request_id=%s: execution already exists", request_id)

    return {"processed": len(event["Records"])}