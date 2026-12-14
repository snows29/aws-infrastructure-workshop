import logging
import os
import time

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

VERSION = "v1"


def lambda_handler(event, context):
    event = event or {}
    action = event.get("action", "hello")
    logger.info("start action=%s request_id=%s", action, context.aws_request_id)

    if action == "sleep":
        # タイムアウト検証用
        seconds = float(event.get("seconds", 1))
        time.sleep(seconds)
        return {"action": action, "slept": seconds}

    if action == "identity":
        # 実行ロールの確認用（sts:GetCallerIdentity は権限不要）
        identity = boto3.client("sts").get_caller_identity()
        return {"action": action, "arn": identity["Arn"]}

    if action == "list_buckets":
        # 実行権限の検証用（s3:ListAllMyBuckets が必要）
        try:
            buckets = boto3.client("s3").list_buckets().get("Buckets", [])
        except ClientError as e:
            logger.error("list_buckets failed: %s", e.response["Error"]["Code"])
            raise
        return {"action": action, "bucket_count": len(buckets)}

    return {
        "action": action,
        "version": VERSION,
        "app_env": os.environ.get("APP_ENV"),
        "message": os.environ.get("GREETING"),
    }