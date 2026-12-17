動作検証用にStep Functions、Lambdaを作成する。

※LambdaのモジュールはDay13の modules/lambda を流用。

# 環境構築

```bash
cd day14-stepfunctions/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day14.tfplan
terraform apply day14.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `state list` に、`module.state_machine.aws_sfn_state_machine.this`、`module.state_machine.aws_iam_role.this`、`module.state_machine.aws_iam_role_policy.invoke` と、`module.lambda` 配下の4リソースが含まれる。ステートマシンの `Type` が `STANDARD`、`Status` が `ACTIVE`。定義の `QueryLanguage` が `JSONata` の1件のみ。状態の `Type` の件数が、`Pass` 3、`Task` 1、`Choice` 1、`Succeed` 1、`Fail` 2（計5種類の状態を使っている）。実行ロールの信頼ポリシーの Principal が `states.amazonaws.com`。インラインポリシー `invoke-lambda` が、`lambda:InvokeFunction` を関数の ARN と `<ARN>:*` に許可している |
| 2 | **(a)** `{"action":"ok"}` で `run_exec` を実行。`show_path`、`count_attempts` を確認し、Lambda のログを確認<br>**(b)** `{}` で `run_exec` を実行。Lambda のログを確認 | **(a)** `status` が `SUCCEEDED`、`output` に `"status":"ok"` が含まれる。状態遷移が `Prepare` → `InvokeWorker` → `CheckResult` → `Succeeded`。`count_attempts` が `1`。Lambda のログに `received action=ok execution=<実行名>` が1件出る（`$states.context.Execution.Name` で実行名が渡されていることの確認）。<br>**(b)** `status` が `SUCCEEDED`。`action` の指定がなくても、`Prepare` が `ok` を補い、Lambda のログに `action=ok` が出る |
| 3 | **(a)** `{"action":"skip"}` で `run_exec` を実行。`show_path` を確認<br>**(b)** `{"action":"weird"}` で `run_exec` を実行。`show_path` を確認 | **(a)** `status` が `SUCCEEDED`、`output` に `"status":"skipped"` が含まれる。状態遷移が `Prepare` → `InvokeWorker` → `CheckResult` → `Skipped`（Choice の条件による分岐）。<br>**(b)** `status` が `FAILED`、`error` が `UnexpectedResult`、`cause` が `unexpected status: weird`。状態遷移が `Prepare` → `InvokeWorker` → `CheckResult` → `UnexpectedResult`（どの条件にも一致しない場合の `Default` への分岐） |
| 4 | `{"action":"transient_fail"}` で `run_exec` を実行（`EXEC_RETRY` に実行 ARN を保存）。`show_path`、`count_attempts`、`TaskScheduled` の時刻、`TaskFailed` のエラー名、Lambda のログを確認 | `status` が `FAILED`、`error` が `ProcessingFailed`、`cause` が `action=transient_fail error=TransientError`。状態遷移が `Prepare` → `InvokeWorker` → `HandleFailure` → `Failed`（Retry は同じ状態内で行われるため、`InvokeWorker` の遷移は1回）。`count_attempts` が `3`（初回＋再試行2回）。`TaskFailed` が3件あり、いずれも `error` が `TransientError`（Lambda のカスタム例外のクラス名が、そのままエラー名になる想定）。`TaskScheduled` の時刻の間隔が、約2秒・約4秒（`IntervalSeconds=2`、`BackoffRate=2` の想定。観察する）。Lambda のログに、同じ実行名で `received` が3件出る |
| 5 | `{"action":"permanent_fail"}` で `run_exec` を実行。`show_path`、`count_attempts`、Lambda のログを確認 | `status` が `FAILED`、`error` が `ProcessingFailed`、`cause` が `action=permanent_fail error=PermanentError`。状態遷移が #4 と同じ。`count_attempts` が `1`（`PermanentError` は Retry の `ErrorEquals` にないため、再試行されず、すぐ Catch へ遷移する）。Lambda のログに、同じ実行名で `received` が1件のみ出る |
| 6 | `{"action":"sleep","seconds":8}` で `run_exec` を実行。`count_attempts`、`TaskTimedOut` の件数を確認。10秒待って Lambda のログを確認 | `status` が `FAILED`、`error` が `ProcessingFailed`、`cause` が `action=sleep error=States.Timeout`（タスクの `TimeoutSeconds` が5秒のため）。`count_attempts` が `1`（`States.Timeout` は Retry の対象外）。`TaskTimedOut` のイベントが `1`（イベント名は観察する）。Lambda のログに、`finished sleep` が出る想定（Step Functions がタイムアウトで待つのをやめても、Lambda の実行は中断されない） |
| 7 | **(a)** `EXEC_RETRY` を保存済みであることを確認。tfvars に `retry_max_attempts = 1` を追記し、`plan` → `apply`。ステートマシンの ARN を確認<br>**(b)** `{"action":"transient_fail"}` で `run_exec` を実行し、`count_attempts` を確認。更新前の実行（`EXEC_RETRY`）の `count` を再確認<br>**(c)** tfvars の行を削除して `plan` → `apply`。`{"action":"transient_fail"}` で `run_exec` を実行し、`count_attempts` を確認 | **(a)** `plan` はステートマシンの `~ definition` の in-place update のみで、作り直しではない。ARN が `SM_ARN` と同じ。<br>**(b)** `count_attempts` が `2`（初回＋再試行1回）。更新前の実行（`EXEC_RETRY`）の `TaskScheduled` が引き続き `3` で、完了済みの実行の履歴は変わらない。<br>**(c)** `count_attempts` が `3` に戻る |
| 8 | `plan -destroy` → `destroy`。続けて `state list`、ステートマシン・関数・ロール・Log Group の一覧を確認 | `plan -destroy` が `7 to destroy`（Lambda 側4、Step Functions 側3）になる想定。`destroy` 後に `state list` が空。一覧がいずれも `[]` で、`rehab-day14` で始まるものが残っていない |

```bash
# 準備（セッションを切った場合は再実行する）
cd day14-stepfunctions/environments/dev
SM_ARN=$(terraform output -raw state_machine_arn)
LOG_GROUP=$(terraform output -raw log_group_name)
SFN_ROLE=$(terraform output -raw sfn_role_name)

# 実行して、完了まで待ち、結果を表示する（EXEC_ARN に実行ARNを保存する）
run_exec() {
  EXEC_ARN=$(aws stepfunctions start-execution --state-machine-arn "$SM_ARN" --input "$1" --query executionArn --output text)
  until [ "$(aws stepfunctions describe-execution --execution-arn "$EXEC_ARN" --query status --output text)" != "RUNNING" ]; do
    sleep 2
  done
  aws stepfunctions describe-execution --execution-arn "$EXEC_ARN" --query '[status,error,cause,output]' --output text
}

# 直前の実行の状態遷移（入った状態の名前）
show_path() {
  aws stepfunctions get-execution-history --execution-arn "${1:-$EXEC_ARN}" \
    --query "events[?contains(type,'StateEntered')].stateEnteredEventDetails.name" --output text
}

# Taskの試行回数（TaskScheduledの件数）
count_attempts() {
  aws stepfunctions get-execution-history --execution-arn "${1:-$EXEC_ARN}" \
    --query "length(events[?type=='TaskScheduled'])" --output text
}

# 直前の実行について、Lambdaが呼び出された回数
count_invocations() {
  aws logs tail "$LOG_GROUP" --since 10m --format short \
    | grep -c "received action=.*execution=${EXEC_ARN##*:}"
}
```

```bash
# #1検証（構成確認）
terraform state list

aws stepfunctions describe-state-machine --state-machine-arn "$SM_ARN" \
  --query '{Name:name,Type:type,Status:status,Role:roleArn}'

# 定義の確認
aws stepfunctions describe-state-machine --state-machine-arn "$SM_ARN" \
  --query definition --output text > /tmp/day14-definition.json
grep -o '"QueryLanguage": *"[A-Za-z]*"' /tmp/day14-definition.json
grep -o '"Type": *"[A-Za-z]*"' /tmp/day14-definition.json | sort | uniq -c

aws iam get-role --role-name "$SFN_ROLE" \
  --query 'Role.AssumeRolePolicyDocument'
aws iam get-role-policy --role-name "$SFN_ROLE" --policy-name invoke-lambda \
  --query 'PolicyDocument.Statement[].[Action,Resource]'
```

```bash
# #2検証（正常系）
# (a) action を指定する
run_exec '{"action":"ok"}'
show_path
count_attempts
sleep 5; count_invocations   # 1
aws logs tail "$LOG_GROUP" --since 2m --format short | grep "execution=${EXEC_ARN##*:}"

# (b) action を省略する
run_exec '{}'
sleep 5; aws logs tail "$LOG_GROUP" --since 2m --format short | grep "execution=${EXEC_ARN##*:}"
```

```bash
# #3検証（Choiceによる分岐）
# (a) skipped の分岐
run_exec '{"action":"skip"}'
show_path

# (b) どの条件にも一致しない場合（Default）
run_exec '{"action":"weird"}'
show_path
```

```bash
# #4検証（Retry：一時的なエラー）
run_exec '{"action":"transient_fail"}'
EXEC_RETRY=$EXEC_ARN
show_path
count_attempts
aws stepfunctions get-execution-history --execution-arn "$EXEC_ARN" \
  --query "events[?type=='TaskScheduled'].timestamp" --output text   # 時刻の間隔を見る
aws stepfunctions get-execution-history --execution-arn "$EXEC_ARN" \
  --query "events[?type=='TaskFailed'].taskFailedEventDetails.error" --output text
sleep 5; count_invocations   # 3
```

```bash
# #5検証（Catch：再試行しないエラー）
run_exec '{"action":"permanent_fail"}'
show_path
count_attempts
sleep 5; count_invocations   # 1
```

```bash
# #6検証（タスクのタイムアウト）
run_exec '{"action":"sleep","seconds":8}'
count_attempts
aws stepfunctions get-execution-history --execution-arn "$EXEC_ARN" \
  --query "length(events[?type=='TaskTimedOut'])" --output text
sleep 10; aws logs tail "$LOG_GROUP" --since 2m --format short | grep "execution=${EXEC_ARN##*:}"
```

```bash
# #7検証（定義の変更）
# (a) tfvars に retry_max_attempts = 1 を書いたあとに実行する
echo "EXEC_RETRY=$EXEC_RETRY"   # #4 の実行ARNが表示されること（空なら #4 をやり直す）
terraform plan -out=day14.tfplan   # ステートマシンの ~ definition のみ
terraform apply day14.tfplan
aws stepfunctions describe-state-machine --state-machine-arn "$SM_ARN" \
  --query 'stateMachineArn' --output text   # SM_ARN と同じ

# (b) 再試行回数が減ることと、完了済みの実行の履歴が変わらないことを確認する
run_exec '{"action":"transient_fail"}'
count_attempts
count_attempts "$EXEC_RETRY"   # #4 の実行（3のまま）

# (c) tfvars の retry_max_attempts の行を削除する
terraform plan -out=day14.tfplan
terraform apply day14.tfplan
run_exec '{"action":"transient_fail"}'
count_attempts
```

```bash
# #8検証（Destroyと残存確認）
terraform plan -destroy
terraform destroy
terraform state list   # 空

aws stepfunctions list-state-machines \
  --query "stateMachines[?starts_with(name, 'rehab-day14')].name"
aws lambda list-functions \
  --query "Functions[?starts_with(FunctionName, 'rehab-day14')].FunctionName"
aws iam list-roles \
  --query "Roles[?starts_with(RoleName, 'rehab-day14')].RoleName"
aws logs describe-log-groups \
  --log-group-name-prefix /aws/lambda/rehab-day14 \
  --query 'logGroups[].logGroupName'
# いずれも [] になること
```

# 環境削除

#8検証の手順で削除する。