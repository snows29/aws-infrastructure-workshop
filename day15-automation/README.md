動作検証用にLambda、EventBridge Scheduler、SQS、Step Functionsを作成する。

※LambdaのモジュールはDay13の modules/lambda 、EventBridge SchedulerはDay12の modules/scheduler 、SQSはDay13の modules/sqs-queue, modules/sqs-trigger 、Step FunctionはDay14の modules/state-machine を流用。

# 環境構築

```bash
cd day15-automation/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day15.tfplan
terraform apply day15.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `state list` に、`module.sqs`、`module.lambda_producer`、`module.lambda_consumer`、`module.lambda_worker`、`module.state_machine`、`module.trigger`、`module.scheduler` の各リソースが含まれる。キューの `VisibilityTimeout` が `60`、`RedrivePolicy` の `maxReceiveCount` が `3`（環境側の既定値）。Lambda B（consumer）の Timeout が `10`（Visibility Timeout 60秒が、その6倍であること）。ESM の `State` が `Enabled`、`BatchSize` が `1`。スケジュールの `State` が `ENABLED`、式が `rate(2 minutes)`（環境側の既定値）、ターゲットが Lambda A（producer）の ARN。Lambda A の環境変数 `QUEUE_URL` が、キューの URL。Lambda B の環境変数 `STATE_MACHINE_ARN` が、ステートマシンの ARN で、`DUPLICATE_AS_SUCCESS` が `true` |
| 2 | 下記の「最小権限の確認」を実行（`sim` で、各ロールの許可と拒否を確認） | Lambda A のロールは、`sqs:SendMessage`（キュー）が `allowed`、`states:StartExecution`（ステートマシン）が `implicitDeny`。Lambda B のロールは、`states:StartExecution` が `allowed`、`sqs:SendMessage` が `implicitDeny`。Lambda C（worker）のロールは、どちらも `implicitDeny`。Lambda B のロールのインラインポリシー `extra` が、`get-role-policy` で、キューに対する `sqs:ReceiveMessage`・`sqs:DeleteMessage`・`sqs:GetQueueAttributes` と、ステートマシンに対する `states:StartExecution` だけである。`iam:SimulatePrincipalPolicy` の権限がなく `AccessDenied` になる場合は、ポリシーの内容の確認で代える |
| 3 | **(a)** 構築から約3分待って、Lambda A のログから最新の `requestId`（`REQ`）を取得。`trace`、`wait_exec`、`show_path`、`qattr` を実行<br>**(b)** tfvars に `schedule_state = "DISABLED"` を追記し、`plan` → `apply`（この行は #6 まで残す）。スケジュールの `State` を確認<br>**(c)** `send_request` で `{"action":"ok"}` を送り、`wait_exec`、`trace` を実行 | **(a)** Lambda A のログに `sent request_id=<REQ> ... source=scheduler`、Lambda B のログに `received request_id=<REQ> ... receive_count=1` と `started request_id=<REQ> execution_arn=...`、Lambda C のログに `received action=ok execution=<REQ>` が出る。Step Functions の実行名が `REQ` と一致する（`describe-execution` が成功する）。`status` が `SUCCEEDED`。状態遷移が `Prepare` → `InvokeWorker` → `CheckResult` → `Succeeded`。`qattr` で、キューが両方 `0`（反映が遅れる場合は再実行）。<br>**(b)** `plan` はスケジュールの `~ state` の in-place update のみ。`State` が `DISABLED`。<br>**(c)** `send_request` が `200` を返し、手動でも同じ流れで `SUCCEEDED` になる。Lambda A のログの `source` が `manual` |
| 4 | `send_request` で `{"action":"transient_fail"}` を送り、`wait_exec`、`count_attempts`、`trace` を実行。Lambda B の `received` の件数と、`in_dlq` を確認 | Step Functions の実行が `FAILED`（`error` が `ProcessingFailed`、`cause` が `action=transient_fail error=TransientError`）。`count_attempts` が `3`（Step Functions の Retry）。一方、Lambda B のログの `received request_id=<REQ>` は `1` 件のみで、`receive_count=1`。`in_dlq` が `0`（DLQ に行かない）。つまり、Step Functions 内の失敗は、SQS の再試行・DLQ の対象にならず、Step Functions の Retry / Catch で扱われる |
| 5 | `send_request` で `{"action":"b_fail"}` を送り、約4分待って、Lambda B のログと、`in_dlq`、`qattr`、Step Functions の実行の有無を確認 | Lambda B のログに、同じ `request_id` で `receive_count=1`、`2`、`3` の順に `received` と `intentional failure` のエラーが出る。`in_dlq` が `1`（Lambda B 自身の失敗は、SQS の再試行を経て、DLQ へ退避される）。`qattr` で、元のキューが両方 `0`。`describe-execution` が `ExecutionDoesNotExist` で失敗し、Step Functions の実行が作られていない（`StartExecution` の前に失敗するため）。Lambda C のログに、この `REQ` が出ない |
| 6 | **(a)** `DUP` を `dup-<時刻>` で決め、`send_request` で `{"action":"ok","request_id":"<DUP>"}` を送り、`wait_exec` で完了を待つ。同じ `request_id` で、もう一度 `send_request` を実行し、20秒待って、`trace`、`list-executions`、`qattr`、`in_dlq` を確認<br>**(b)** tfvars に `duplicate_as_success = false` を追記し、`plan` → `apply`。新しい `DUP2` で (a) と同じ手順を行い、約4分待って、Lambda B のログと `in_dlq`、`list-executions` を確認<br>**(c)** tfvars の `duplicate_as_success` の行を削除して `plan` → `apply`。環境変数を確認 | **(a)** Lambda A のログに、同じ `request_id` の `sent` が2件（`message_id` は別）。Lambda B のログに `received` が2件、`started` が1件、`duplicate request_id=<DUP>: execution already exists` の警告が1件。`list-executions` で、`DUP` の名前の実行が `1` 件のみ（二重に起動されていない）。`qattr` が両方 `0`、`in_dlq` が `0`（重複メッセージは成功扱いで消費される）。<br>**(b)** `plan` は Lambda B の `~ environment` の in-place update のみ。2回目のメッセージは、Lambda B のログに `ExecutionAlreadyExists` のエラーが出て、`receive_count=1`、`2`、`3` の順に再試行され、`in_dlq` が `1`（重複を成功扱いにしないと、DLQ に退避される）。`list-executions` で、`DUP2` の実行は `1` 件のまま。<br>**(c)** `DUPLICATE_AS_SUCCESS` が `true` に戻る |
| 7 | `plan -destroy` → `destroy`。続けて `state list`、スケジュール・Schedule Group・キュー・ESM・ステートマシン・関数・ロール・Log Group の一覧を確認 | `plan -destroy` が `25 to destroy`（SQS 3、Lambda C 4、Lambda A 5、Lambda B 5、Step Functions 3、トリガー1、Scheduler 4）になる想定。`destroy` 後に `state list` が空。一覧がいずれも空で、`rehab-day15` で始まるものが残っていない（キューにメッセージが残っていても、キューごと削除される） |

```bash
# 準備（セッションを切った場合は再実行する）
cd day15-automation/environments/dev
QUEUE_URL=$(terraform output -raw queue_url)
QUEUE_ARN=$(terraform output -raw queue_arn)
DLQ_URL=$(terraform output -raw dlq_url)
SM_ARN=$(terraform output -raw state_machine_arn)
PRODUCER=$(terraform output -raw producer_function_name)
PRODUCER_LOG=$(terraform output -raw producer_log_group_name)
PRODUCER_ROLE_ARN=$(terraform output -raw producer_role_arn)
CONSUMER=$(terraform output -raw consumer_function_name)
CONSUMER_LOG=$(terraform output -raw consumer_log_group_name)
CONSUMER_ROLE_NAME=$(terraform output -raw consumer_role_name)
CONSUMER_ROLE_ARN=$(terraform output -raw consumer_role_arn)
WORKER_LOG=$(terraform output -raw worker_log_group_name)
WORKER_ROLE_ARN=$(terraform output -raw worker_role_arn)
ESM_UUID=$(terraform output -raw event_source_mapping_uuid)
SCHEDULE=$(terraform output -raw schedule_name)
GROUP=$(terraform output -raw schedule_group_name)

# キューのメッセージ数の確認用
qattr() {
  aws sqs get-queue-attributes --queue-url "$1" \
    --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
    --query 'Attributes' --output json
}

# リクエストIDに対応するStep Functionsの実行ARN（実行名 = requestId）
exec_arn() { echo "${SM_ARN/:stateMachine:/:execution:}:$1"; }

# 手動でLambda Aを呼び出す（引数: JSONペイロード）。REQ に requestId を保存する
send_request() {
  aws lambda invoke --function-name "$PRODUCER" --cli-binary-format raw-in-base64-out --payload "$1" --query StatusCode --output text /tmp/day15-out.json
  REQ=$(sed -E 's/.*"requestId": ?"([^"]*)".*/\1/' /tmp/day15-out.json)
  echo "REQ=$REQ"
}

# Step Functionsの実行が完了するまで待つ（引数: requestId）
wait_exec() {
  local arn s i
  arn=$(exec_arn "$1")
  for i in $(seq 1 40); do
    s=$(aws stepfunctions describe-execution --execution-arn "$arn" --query status --output text 2>/dev/null)
    if [ -n "$s" ] && [ "$s" != "RUNNING" ]; then break; fi
    sleep 3
  done
  aws stepfunctions describe-execution --execution-arn "$arn" --query '[status,error,cause]' --output text
}

# 3つのLambdaのログから、requestId を含む行を表示する
trace() {
  local g
  for g in "$PRODUCER_LOG" "$CONSUMER_LOG" "$WORKER_LOG"; do
    echo "== $g"
    aws logs tail "$g" --since 15m --format short | grep "$1"
  done
}

# DLQにrequestIdを含むメッセージが何件あるか（覗くだけ。消費しない）
in_dlq() {
  aws sqs receive-message --queue-url "$DLQ_URL" --visibility-timeout 0 --max-number-of-messages 10 --wait-time-seconds 5 --query 'Messages[].Body' --output text | grep -c "$1"
}

# 実行の状態遷移（引数: 実行ARN）
show_path() {
  aws stepfunctions get-execution-history --execution-arn "$1" \
    --query "events[?contains(type,'StateEntered')].stateEnteredEventDetails.name" --output text
}

# Taskの試行回数（引数: 実行ARN）
count_attempts() {
  aws stepfunctions get-execution-history --execution-arn "$1" \
    --query "length(events[?type=='TaskScheduled'])" --output text
}

# IAMの許可・拒否の確認（引数: ロールARN、アクション、リソースARN）
sim() {
  aws iam simulate-principal-policy --policy-source-arn "$1" --action-names "$2" --resource-arns "$3" --query 'EvaluationResults[].[EvalActionName,EvalDecision]' --output text
}
```

```bash
# #1検証（構成確認）
terraform state list

aws sqs get-queue-attributes --queue-url "$QUEUE_URL" \
  --attribute-names VisibilityTimeout RedrivePolicy --query 'Attributes'
aws lambda get-function-configuration --function-name "$CONSUMER" \
  --query '[Timeout,Environment.Variables]'
aws lambda get-function-configuration --function-name "$PRODUCER" \
  --query 'Environment.Variables'
aws lambda get-event-source-mapping --uuid "$ESM_UUID" \
  --query '{State:State,Batch:BatchSize,Queue:EventSourceArn,Function:FunctionArn}'
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" \
  --query '{State:State,Expr:ScheduleExpression,Target:Target.Arn,Input:Target.Input}'
```

```bash
# #2検証（最小権限の確認）
# Lambda A（producer）
sim "$PRODUCER_ROLE_ARN" sqs:SendMessage "$QUEUE_ARN"         # allowed
sim "$PRODUCER_ROLE_ARN" states:StartExecution "$SM_ARN"       # implicitDeny

# Lambda B（consumer）
sim "$CONSUMER_ROLE_ARN" states:StartExecution "$SM_ARN"       # allowed
sim "$CONSUMER_ROLE_ARN" sqs:SendMessage "$QUEUE_ARN"          # implicitDeny

# Lambda C（worker）
sim "$WORKER_ROLE_ARN" sqs:SendMessage "$QUEUE_ARN"            # implicitDeny
sim "$WORKER_ROLE_ARN" states:StartExecution "$SM_ARN"         # implicitDeny

# インラインポリシーの内容
aws iam get-role-policy --role-name "$CONSUMER_ROLE_NAME" --policy-name extra \
  --query 'PolicyDocument.Statement[].[Action,Resource]'
```

```bash
# #3検証（Schedulerを起点にしたエンドツーエンド）
# (a) 構築から約3分待ってから実行する
REQ=$(aws logs tail "$PRODUCER_LOG" --since 10m --format short | grep "sent request_id" | tail -1 | sed -E 's/.*request_id=([^ ]+).*/\1/')
echo "REQ=$REQ"
trace "$REQ"
wait_exec "$REQ"
show_path "$(exec_arn "$REQ")"
qattr "$QUEUE_URL"

# (b) tfvars に schedule_state = "DISABLED" を書いたあとに実行する（この行は #6 まで残す）
terraform plan -out=day15.tfplan   # スケジュールの ~ state のみ
terraform apply day15.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" --query 'State' --output text

# (c) 手動で同じ流れを確認する
send_request '{"action":"ok"}'
wait_exec "$REQ"
sleep 5; trace "$REQ"
```

```bash
# #4検証（Step Functions側の失敗：Retry）
send_request '{"action":"transient_fail"}'
wait_exec "$REQ"
count_attempts "$(exec_arn "$REQ")"   # 3
sleep 5; trace "$REQ"
aws logs tail "$CONSUMER_LOG" --since 15m --format short | grep -c "received request_id=$REQ"   # 1
in_dlq "$REQ"   # 0
```

```bash
# #5検証（Lambda B自身の失敗：SQSの再試行とDLQ）
send_request '{"action":"b_fail"}'
sleep 240; aws logs tail "$CONSUMER_LOG" --since 10m --format short | grep "$REQ"   # receive_count=1,2,3 と intentional failure
in_dlq "$REQ"   # 1
qattr "$QUEUE_URL"
aws stepfunctions describe-execution --execution-arn "$(exec_arn "$REQ")"   # ExecutionDoesNotExist
aws logs tail "$WORKER_LOG" --since 10m --format short | grep -c "$REQ"   # 0
```

```bash
# #6検証（重複メッセージと実行名）
# (a) 同じ requestId のメッセージを2回送る
DUP="dup-$(date +%s)"
send_request "{\"action\":\"ok\",\"request_id\":\"$DUP\"}"
wait_exec "$DUP"
send_request "{\"action\":\"ok\",\"request_id\":\"$DUP\"}"
sleep 20; trace "$DUP"
aws stepfunctions list-executions --state-machine-arn "$SM_ARN" \
  --query "length(executions[?name=='$DUP'])"   # 1
qattr "$QUEUE_URL"
in_dlq "$DUP"   # 0

# (b) tfvars に duplicate_as_success = false を書いたあとに実行する
terraform plan -out=day15.tfplan   # Lambda B の ~ environment のみ
terraform apply day15.tfplan
DUP2="dup-$(date +%s)"
send_request "{\"action\":\"ok\",\"request_id\":\"$DUP2\"}"
wait_exec "$DUP2"
send_request "{\"action\":\"ok\",\"request_id\":\"$DUP2\"}"
sleep 240; aws logs tail "$CONSUMER_LOG" --since 10m --format short | grep "$DUP2"
in_dlq "$DUP2"   # 1
aws stepfunctions list-executions --state-machine-arn "$SM_ARN" \
  --query "length(executions[?name=='$DUP2'])"   # 1

# (c) tfvars の duplicate_as_success の行を削除する
terraform plan -out=day15.tfplan
terraform apply day15.tfplan
aws lambda get-function-configuration --function-name "$CONSUMER" \
  --query 'Environment.Variables.DUPLICATE_AS_SUCCESS' --output text
```

```bash
# #7検証（Destroyと残存確認）
terraform plan -destroy
terraform destroy
terraform state list   # 空であること

aws scheduler list-schedule-groups --name-prefix rehab-day15 \
  --query 'ScheduleGroups[].Name'
aws scheduler list-schedules --name-prefix rehab-day15 \
  --query 'Schedules[].Name'
aws sqs list-queues --queue-name-prefix rehab-day15
aws lambda list-event-source-mappings \
  --query "EventSourceMappings[?contains(EventSourceArn, 'rehab-day15')].UUID"
aws stepfunctions list-state-machines \
  --query "stateMachines[?starts_with(name, 'rehab-day15')].name"
aws lambda list-functions \
  --query "Functions[?starts_with(FunctionName, 'rehab-day15')].FunctionName"
aws iam list-roles \
  --query "Roles[?starts_with(RoleName, 'rehab-day15')].RoleName"
aws logs describe-log-groups \
  --log-group-name-prefix /aws/lambda/rehab-day15 \
  --query 'logGroups[].logGroupName'
# いずれも空（[] または出力なし）になること
```

# 環境削除

#7検証の手順で削除する。