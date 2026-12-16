動作検証用にSQS、Lambdaを作成する。

※LambdaのモジュールはDay11の modules/lambda を流用し、enable_extra_policy を追加している。

# 環境構築

```bash
cd day13-sqs/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day13.tfplan
terraform apply day13.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `state list` に、`module.sqs.aws_sqs_queue.this`、`module.sqs.aws_sqs_queue.dlq`、`module.sqs.aws_sqs_queue_redrive_allow_policy.dlq`、`module.trigger.aws_lambda_event_source_mapping.this`、`module.lambda.aws_iam_role_policy.extra[0]` と、`module.lambda` 配下の4リソースが含まれる。キューの `VisibilityTimeout` が `60`、`MessageRetentionPeriod` が `345600`、`RedrivePolicy` の `maxReceiveCount` が `3`（いずれも環境側の既定値）、`deadLetterTargetArn` が DLQ の ARN、`SqsManagedSseEnabled` が `true`。DLQ の `MessageRetentionPeriod` が `1209600`、`RedriveAllowPolicy` が `byQueue` で `sourceQueueArns` が元のキューの ARN。ESM の `State` が `Enabled`、`BatchSize` が `1`、`EventSourceArn` が元のキューの ARN。ロールのインラインポリシー `extra` が、`sqs:ReceiveMessage`、`sqs:DeleteMessage`、`sqs:GetQueueAttributes` を、元のキューの ARN のみに許可している。関数の Timeout が `10`、環境変数 `FAIL_ENABLED` が `true` |
| 2 | `action` が `hello` のメッセージを `send-message` で送信し、20秒待って、ログと `qattr` でキューの状態を確認 | `send-message` が `MessageId` を返す。ログに、その `MessageId` と `receive_count=1` が出る（SSE-SQS で暗号化されたキューでも、追加の KMS 権限なしで処理できる想定）。`qattr` が、`ApproximateNumberOfMessages` と `ApproximateNumberOfMessagesNotVisible` の両方で `0` になる（属性は結果整合のため、反映が遅れる場合は再実行する） |
| 3 | **(a)** tfvars に `trigger_enabled = false` を追記し、`plan` → `apply`。ESM の `State` が `Disabled` になるまで待つ<br>**(b)** `send-message` で送信し、`receive-message` を実行して `MessageId` と受信回数を確認。直後に、もう一度 `receive-message` を実行。`qattr` を確認<br>**(c)** 65秒待ってから `receive-message` を実行して、再度受信。`delete-message` で削除し、`qattr` を確認<br>**(d)** tfvars の行を削除して `plan` → `apply`。ESM の `State` を確認 | **(a)** `plan` は ESM の in-place update（`~ enabled`）で、作り直しではない。`State` が `Disabled` になる。<br>**(b)** 1回目の `receive-message` は、`ApproximateReceiveCount` が `1`。直後の2回目は、メッセージが返らない（Visibility Timeout 中は他の受信者から見えない）。`qattr` の `ApproximateNumberOfMessagesNotVisible` が `1`。<br>**(c)** 65秒後の受信で、同じ `MessageId` が返り、`ApproximateReceiveCount` が `2`（Visibility Timeout の経過後に再度見えるようになり、At-least-once の再配信を確認）。`delete-message` 後、`qattr` が両方 `0`（反映が遅れる場合は再実行する）。<br>**(d)** `plan` は in-place update。`State` が `Enabled` に戻る |
| 4 | `action` が `fail` のメッセージを `send-message` で送信（`MessageId` を控える）。約4分待って、ログで `MessageId` ごとの `receive_count` を確認し、`qattr` で元のキューと DLQ を確認 | ログに、同じ `MessageId` で `receive_count=1`、`2`、`3` の順に `message_id=...` と `intentional failure` のエラーが出る。各回の間隔が、Visibility Timeout の約60秒に近い想定（観察する）。`receive_count=4` は出ない（3回の受信後、4回目の受信の代わりに DLQ へ移動する想定）。元のキューが、両方 `0`。DLQ の `ApproximateNumberOfMessages` が `1`（属性の反映が遅れる場合は再実行する） |
| 5 | **(a)** DLQ のメッセージを `--visibility-timeout 0` で `receive-message`（覗くだけ。消費しない）して、本文・受信回数・送信時刻を確認<br>**(b)** tfvars に `fail_enabled = false` を追記し、`plan` → `apply`。環境変数 `FAIL_ENABLED` を確認<br>**(c)** `start-message-move-task` で DLQ から元のキューへ戻し、`list-message-move-tasks` で状態を確認。20秒待ってログと `qattr` を確認<br>**(d)** tfvars の行を削除して `plan` → `apply`。環境変数を確認 | **(a)** 本文が `{"action":"fail"}`。`SentTimestamp` が、#4 の送信時刻（DLQ への移動時刻ではない）と一致する想定（DLQ の保持期間が元の投入時刻から数えられることの確認。観察する）。`qattr` で DLQ の `ApproximateNumberOfMessages` が引き続き `1`。<br>**(b)** `plan` は Lambda 関数の `~ environment` の in-place update のみ。`FAIL_ENABLED` が `false`。<br>**(c)** `start-message-move-task` が `TaskHandle` を返し、`list-message-move-tasks` が `COMPLETED`（または実行中）と、移動件数 `1` を返す。ログに同じ `MessageId` が出て、`intentional failure` のエラーは出ない（原因を直したうえで再処理すると成功する）。受信回数が `1` に戻るかは観察する。`qattr` で、DLQ と元のキューがともに `0`。<br>**(d)** `FAIL_ENABLED` が `true` に戻る |
| 6 | **(a)** tfvars に `grant_sqs_permission = false` を追記し、`plan` → `apply`。`list-role-policies` を確認。`send-message`（`hello`）をして、約60秒待ち、`qattr` とログ、ESM の `LastProcessingResult` を確認<br>**(b)** tfvars の行を削除して `plan` → `apply`。約60秒待って、`qattr` とログを確認 | **(a)** `plan` が `aws_iam_role_policy.extra[0]` の削除（`1 to destroy`）のみ。`list-role-policies` が `logs` のみ。メッセージが処理されず、ログに出ない。`qattr` の `ApproximateNumberOfMessages` が `1`（キューに残る）。ESM の `State` は `Enabled` のまま、`LastProcessingResult` に権限に関するメッセージが出る想定（表記は観察する）。<br>**(b)** `list-role-policies` に `extra` が戻り、メッセージが処理されてログに出る。`qattr` が両方 `0`（反映待ちを含め、時間をおいて再実行する） |
| 7 | tfvars に `dlq_message_retention_seconds = 3600` を追記して `plan`。確認後、tfvars の行を削除 | `precondition` のエラーで `plan` が止まり、エラーメッセージに `dlq_message_retention_seconds は message_retention_seconds 以上` が含まれる（既定の元のキューの保持期間は345600秒のため、3600秒は条件を満たさない） |
| 8 | `plan -destroy` → `destroy`。続けて `state list`、キュー・ESM・関数・ロール・Log Group の一覧を確認 | `plan -destroy` が `9 to destroy`（Lambda 側5、SQS 側3、トリガー1）になる想定。`destroy` 後に `state list` が空。一覧がいずれも `[]` で、`rehab-day13` で始まるものが残っていない（メッセージが残っていても、キューごと削除される） |

```bash
# 準備（セッションを切った場合は再実行する）
cd day13-sqs/environments/dev
FUNC=$(terraform output -raw function_name)
LOG_GROUP=$(terraform output -raw log_group_name)
ROLE=$(terraform output -raw role_name)
QUEUE_URL=$(terraform output -raw queue_url)
DLQ_URL=$(terraform output -raw dlq_url)
DLQ_ARN=$(terraform output -raw dlq_arn)
ESM_UUID=$(terraform output -raw event_source_mapping_uuid)

# キューのメッセージ数の確認用
qattr() {
  aws sqs get-queue-attributes --queue-url "$1" \
    --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
    --query 'Attributes' --output json
}

# ESMの状態が目的の値になるまで待つ（引数: Enabled / Disabled）
wait_esm() {
  until [ "$(aws lambda get-event-source-mapping --uuid "$ESM_UUID" --query State --output text)" = "$1" ]; do
    sleep 5
  done
  echo "State: $1"
}
```

```bash
# #1検証（構成確認）
terraform state list

aws sqs get-queue-attributes --queue-url "$QUEUE_URL" \
  --attribute-names VisibilityTimeout MessageRetentionPeriod RedrivePolicy SqsManagedSseEnabled \
  --query 'Attributes'
aws sqs get-queue-attributes --queue-url "$DLQ_URL" \
  --attribute-names MessageRetentionPeriod RedriveAllowPolicy SqsManagedSseEnabled \
  --query 'Attributes'

aws lambda get-event-source-mapping --uuid "$ESM_UUID" \
  --query '{State:State,Batch:BatchSize,Window:MaximumBatchingWindowInSeconds,Queue:EventSourceArn,Function:FunctionArn}'

aws iam get-role-policy --role-name "$ROLE" --policy-name extra \
  --query 'PolicyDocument.Statement[].[Action,Resource]'
aws lambda get-function-configuration --function-name "$FUNC" \
  --query '[Timeout,Environment.Variables]'
```

```bash
# #2検証（Lambda連携の正常系）
aws sqs send-message --queue-url "$QUEUE_URL" \
  --message-body '{"action":"hello"}' --query MessageId --output text
sleep 20; aws logs tail "$LOG_GROUP" --since 2m --format short | grep receive_count
qattr "$QUEUE_URL"
```

```bash
# #3検証（手動の送受信とVisibility Timeout）
# (a) tfvars に trigger_enabled = false を書いたあとに実行する
terraform plan -out=day13.tfplan   # ~ enabled の in-place update のみ
terraform apply day13.tfplan
wait_esm Disabled

# (b) 送信して、1回目と直後の2回目の受信
aws sqs send-message --queue-url "$QUEUE_URL" \
  --message-body '{"action":"hello","note":"manual"}' --query MessageId --output text
aws sqs receive-message --queue-url "$QUEUE_URL" --attribute-names All \
  --wait-time-seconds 10 \
  --query 'Messages[0].[MessageId,Attributes.ApproximateReceiveCount]' --output text
aws sqs receive-message --queue-url "$QUEUE_URL" --wait-time-seconds 5 \
  --query 'Messages[0].MessageId' --output text   # None（見えない）
qattr "$QUEUE_URL"

# (c) Visibility Timeout（60秒）の経過後に再受信して削除する
sleep 65
read -r MID RC RH < <(aws sqs receive-message --queue-url "$QUEUE_URL" --attribute-names All \
  --wait-time-seconds 10 \
  --query 'Messages[0].[MessageId,Attributes.ApproximateReceiveCount,ReceiptHandle]' --output text)
echo "MessageId=$MID ReceiveCount=$RC"
aws sqs delete-message --queue-url "$QUEUE_URL" --receipt-handle "$RH"
qattr "$QUEUE_URL"

# (d) tfvars の trigger_enabled の行を削除する
terraform plan -out=day13.tfplan
terraform apply day13.tfplan
wait_esm Enabled
```

(c) では、最初の `receive-message` で受信回数が `2` になっている。その後の `--visibility-timeout 0` の受信は、受信回数が `3` になる点に注意すること。観察する値は、最初の受信の値である。

最初の受信の値を確認したい場合は、`RH=` の行を次のように置き換えること。

```bash
# (c) 受信回数を同時に確認する場合
aws sqs receive-message --queue-url "$QUEUE_URL" --attribute-names All \
  --wait-time-seconds 10 \
  --query 'Messages[0].[MessageId,Attributes.ApproximateReceiveCount,ReceiptHandle]' --output text
# 出力の3列目が ReceiptHandle。次の delete-message に手で貼り付ける
```

```bash
# #4検証（意図的な失敗とDLQへの移動）
MSG_ID=$(aws sqs send-message --queue-url "$QUEUE_URL" \
  --message-body '{"action":"fail"}' --query MessageId --output text)
echo "$MSG_ID"
sleep 240; aws logs tail "$LOG_GROUP" --since 6m --format short | grep "$MSG_ID"
qattr "$QUEUE_URL"
qattr "$DLQ_URL"
```

```bash
# #5検証（DLQの確認と再処理）
# (a) DLQ のメッセージを覗く（visibility-timeout 0 で消費しない）
aws sqs receive-message --queue-url "$DLQ_URL" --attribute-names All \
  --visibility-timeout 0 --wait-time-seconds 10 \
  --query 'Messages[0].[Body,Attributes.ApproximateReceiveCount,Attributes.SentTimestamp]' --output text
qattr "$DLQ_URL"

# (b) tfvars に fail_enabled = false を書いたあとに実行する
terraform plan -out=day13.tfplan   # Lambda関数の ~ environment のみ
terraform apply day13.tfplan
aws lambda get-function-configuration --function-name "$FUNC" \
  --query 'Environment.Variables.FAIL_ENABLED' --output text

# (c) DLQ から元のキューへ戻す
aws sqs start-message-move-task --source-arn "$DLQ_ARN" --query TaskHandle --output text
sleep 20; aws sqs list-message-move-tasks --source-arn "$DLQ_ARN" \
  --query 'Results[].[Status,ApproximateNumberOfMessagesMoved,ApproximateNumberOfMessagesToMove]' --output text
aws logs tail "$LOG_GROUP" --since 2m --format short | grep -E "receive_count|intentional"
qattr "$QUEUE_URL"
qattr "$DLQ_URL"

# (d) tfvars の fail_enabled の行を削除する
terraform plan -out=day13.tfplan
terraform apply day13.tfplan
aws lambda get-function-configuration --function-name "$FUNC" \
  --query 'Environment.Variables.FAIL_ENABLED' --output text
```

```bash
# #6検証（実行ロールのSQS権限不足）
# (a) tfvars に grant_sqs_permission = false を書いたあとに実行する
terraform plan -out=day13.tfplan   # extra[0] の削除のみ（1 to destroy）
terraform apply day13.tfplan
aws iam list-role-policies --role-name "$ROLE"   # logs のみ
aws sqs send-message --queue-url "$QUEUE_URL" \
  --message-body '{"action":"hello","note":"no-permission"}' --query MessageId --output text
sleep 60; aws logs tail "$LOG_GROUP" --since 2m --format short | grep receive_count   # 出ないこと
qattr "$QUEUE_URL"
aws lambda get-event-source-mapping --uuid "$ESM_UUID" \
  --query '[State,LastProcessingResult]' --output text

# (b) tfvars の grant_sqs_permission の行を削除する
terraform plan -out=day13.tfplan
terraform apply day13.tfplan
aws iam list-role-policies --role-name "$ROLE"   # extra と logs
sleep 60; aws logs tail "$LOG_GROUP" --since 2m --format short | grep receive_count
qattr "$QUEUE_URL"
```

```bash
# #7検証（DLQの保持期間の整合性）
# tfvars に dlq_message_retention_seconds = 3600 を書いたあとに実行する
terraform plan   # precondition のエラーで止まること

# tfvars の dlq_message_retention_seconds の行を削除する
```

```bash
# #8検証（Destroyと残存確認）
terraform plan -destroy
terraform destroy
terraform state list   # 空であること

aws sqs list-queues --queue-name-prefix rehab-day13
aws lambda list-event-source-mappings \
  --query "EventSourceMappings[?contains(EventSourceArn, 'rehab-day13')].UUID"
aws lambda list-functions \
  --query "Functions[?starts_with(FunctionName, 'rehab-day13')].FunctionName"
aws iam list-roles \
  --query "Roles[?starts_with(RoleName, 'rehab-day13')].RoleName"
aws logs describe-log-groups \
  --log-group-name-prefix /aws/lambda/rehab-day13 \
  --query 'logGroups[].logGroupName'
# いずれも空（[] または出力なし）になること
```

- Lambda と組み合わせる場合の `maxReceiveCount` の公式推奨は5以上だが、検証では3を使う。
- キューの属性（`ApproximateNumberOf...`）は結果整合のため、値が期待と違う場合は数十秒おいて再実行すること。

# 環境削除

#8検証の手順で削除する。