import logging
import time

logger = logging.getLogger()
logger.setLevel(logging.INFO)


class TransientError(Exception):
    """一時的な失敗（Step FunctionsのRetryの対象にする）"""


class PermanentError(Exception):
    """恒久的な失敗（Retryの対象にしない）"""


def lambda_handler(event, context):
    action = event.get("action", "ok")
    execution = event.get("execution")
    logger.info(
        "received action=%s execution=%s request_id=%s",
        action, execution, context.aws_request_id,
    )

    if action == "transient_fail":
        raise TransientError("temporary failure")

    if action == "permanent_fail":
        raise PermanentError("permanent failure")

    if action == "sleep":
        # タスクのタイムアウト検証用
        seconds = float(event.get("seconds", 8))
        time.sleep(seconds)
        logger.info("finished sleep seconds=%s execution=%s", seconds, execution)
        return {"status": "ok", "action": action}

    if action == "skip":
        return {"status": "skipped", "action": action}

    if action == "weird":
        # Choiceのデフォルト分岐の検証用
        return {"status": "weird", "action": action}

    return {"status": "ok", "action": action}