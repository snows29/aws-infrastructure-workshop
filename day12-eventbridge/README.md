動作検証用にEventBridge Scheduler、Lambdaを作成する。

※LambdaのモジュールはDay11の modules/lambda を流用。

# 環境構築

```bash
cd day12-eventbridge/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day12.tfplan
terraform apply day12.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `state list` に、`module.scheduler.aws_scheduler_schedule.this`、`module.scheduler.aws_scheduler_schedule_group.this`、`module.scheduler.aws_iam_role.this`、`module.scheduler.aws_iam_role_policy.invoke[0]` と、`module.lambda` 配下の4リソースが含まれる。`get-schedule` が、State `ENABLED`、式 `rate(1 minute)`、タイムゾーン `Asia/Tokyo`（環境側の既定値）、`FlexibleTimeWindow` の Mode `OFF`、再試行は最大2回・保持3600秒（環境側の既定値）、ターゲットが関数の ARN、ロールが Scheduler 実行ロールを返す。入力の JSON に、`<aws.scheduler.scheduled-time>` などがプレースホルダのまま保存されている（置換は呼び出し時に行われる）。実行ロールの信頼ポリシーの Principal が `scheduler.amazonaws.com`。インラインポリシー `invoke` が `lambda:InvokeFunction` を関数の ARN に対して許可している。Schedule Group のタグに `Day=day12` が付いている |
| 2 | 構築から3〜4分待って、`aws logs tail` で Log Group のログを表示 | `received` を含むログが、約1分間隔で複数回出る。入力の `scheduled_time` が `2026-...Z` の形式の日時に置換され、`schedule_arn` が `arn:aws:scheduler:...` に、`attempt` が `1` に置換されている（プレースホルダのままではない）。`execution_id` が呼び出しごとに異なる。`scheduled_time` が UTC 表記で出るかを観察する（タイムゾーンの設定が `Asia/Tokyo` でも UTC になる想定） |
| 3 | `lambda get-policy` を実行 | `ResourceNotFoundException` で失敗する（関数にリソースベースポリシーがない）。にもかかわらず #2 で Scheduler からの呼び出しが成功している。つまり、Scheduler の呼び出しは、実行ロール（IAM ポリシー）の権限で成立しており、Lambda Permission は不要である |
| 4 | **(a)** tfvars に `schedule_state = "DISABLED"` を追記し、`plan` → `apply`。`get-schedule` で State を確認し、2分待ってログを確認<br>**(b)** tfvars の行を削除して `plan` → `apply`。`get-schedule` で State を確認し、2分待ってログを確認 | **(a)** `plan` はスケジュールの in-place update（`~ state`）のみで、作り直しではない。State が `DISABLED`。直近2分間に、新しい `received` のログが出ない。<br>**(b)** `plan` は `~ state` の in-place update。State が `ENABLED` に戻り、直近2分間に `received` のログが再び出る |
| 5 | **(a)** 下記の「#5検証」の (a) のコマンドで、3分後の JST の時刻を cron 式にして tfvars に追記し、`plan` → `apply`。`get-schedule` を確認し、約4分待ってログを確認<br>**(b)** tfvars の `schedule_expression` の行を削除して `plan` → `apply`。`get-schedule` を確認 | **(a)** `plan` は in-place update（`~ schedule_expression`）で、作り直しではない。`get-schedule` が `cron(<分> <時> * * ? *)` と `Asia/Tokyo` を返す。指定した時刻に1回だけ `received` が出る（毎分ではない）。ログの `scheduled_time`（UTC）が、指定した JST の時刻から9時間引いた値である想定（UTC 表記になるかは観察する）。<br>**(b)** 式が `rate(1 minute)` に戻る |
| 6 | **(a)** tfvars に `grant_invoke_permission = false` を追記し、`plan` → `apply`。`list-role-policies` を確認し、3分待ってログを確認<br>**(b)** 下記の「Schedulerのメトリクス確認」を実行（メトリクスの反映に数分かかるため、再度実行して確認する）<br>**(c)** tfvars の行を削除して `plan` → `apply`。`list-role-policies` を確認し、2分待ってログを確認 | **(a)** `plan` が `aws_iam_role_policy.invoke[0]` の削除（`1 to destroy`）のみ。`list-role-policies` が空になる。直近2分間に新しい `received` のログが出ない（Lambda が呼び出されない）。<br>**(b)** `TargetErrorCount` に値が出る想定。`InvocationAttemptCount` が、スケジュールの発火回数より多くなるか（再試行されるか）を観察する。`InvocationDroppedCount` は、再試行を使い切った後に出る想定。メトリクスは、ベストエフォートの配信で遅延や欠落があり得る（公式ドキュメント）。<br>**(c)** `list-role-policies` に `invoke` が戻り、ログが再開する |
| 7 | **(a)** `get-function-event-invoke-config` を実行<br>**(b)** tfvars に `schedule_action = "fail"` を追記し、`plan` → `apply`。1〜2分待って、`received` のログが出ることを確認<br>**(c)** tfvars に `schedule_state = "DISABLED"` を追記し、`apply`。約4分待って、`request_id` ごとの `received` の回数を集計し、「Schedulerのメトリクス確認」を実行<br>**(d)** tfvars の `schedule_action` と `schedule_state` の行を削除して `plan` → `apply` | **(a)** `ResourceNotFoundException`（非同期呼び出しの設定が未定義＝既定の動作）の想定。<br>**(b)** `plan` はスケジュールの input の in-place update（`~ input`）。ログに `"action":"fail"` が出る。<br>**(c)** 同じ `request_id` の `received` が3回（初回＋Lambda の非同期再試行2回）出る想定。再試行の間隔は、約1分・約2分の想定（観察する）。`TargetErrorCount` が増えない想定（Scheduler にとっては、非同期呼び出しの受付が成功しているため）。つまり、関数のエラーは Scheduler の再試行ではなく Lambda 側で扱われる。<br>**(d)** `action` が `hello` に戻り、スケジュールが `ENABLED` に戻る |
| 8 | `plan -destroy` → `destroy`。続けて `state list`、スケジュール・Schedule Group・関数・ロール・Log Group の一覧を確認 | `plan -destroy` が `8 to destroy`（Lambda 側4、Scheduler 側4）になる想定。`destroy` 後に `state list` が空。一覧がいずれも `[]` で、`rehab-day12` で始まるものが残っていない |

```bash
# 準備（セッションを切った場合は再実行する）
cd day12-eventbridge/environments/dev
FUNC=$(terraform output -raw function_name)
LOG_GROUP=$(terraform output -raw log_group_name)
SCHEDULE=$(terraform output -raw schedule_name)
GROUP=$(terraform output -raw schedule_group_name)
GROUP_ARN=$(terraform output -raw schedule_group_arn)
SCHED_ROLE=$(terraform output -raw scheduler_role_name)
```

```bash
# #1検証（構成確認）
terraform state list

aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" \
  --query '{State:State,Expr:ScheduleExpression,Tz:ScheduleExpressionTimezone,Window:FlexibleTimeWindow,Retry:Target.RetryPolicy,Target:Target.Arn,Role:Target.RoleArn,Input:Target.Input}'

aws iam get-role --role-name "$SCHED_ROLE" \
  --query 'Role.AssumeRolePolicyDocument'
aws iam get-role-policy --role-name "$SCHED_ROLE" --policy-name invoke \
  --query 'PolicyDocument.Statement[].[Action,Resource]'

aws scheduler list-tags-for-resource --resource-arn "$GROUP_ARN" \
  --query 'Tags[?Key==`Day`].Value' --output text
```

```bash
# #2検証（定期実行の確認）構築から3〜4分後に実行する
aws logs tail "$LOG_GROUP" --since 5m --format short | grep received
```

```bash
# #3検証（Lambda Permission が不要であることの確認）
aws lambda get-policy --function-name "$FUNC"   # ResourceNotFoundException
aws logs tail "$LOG_GROUP" --since 5m --format short | grep -c received   # 呼び出しが成功している（1以上）
```

```bash
# #4検証（スケジュールの停止・再開）
# (a) tfvars に schedule_state = "DISABLED" を書いたあとに実行する
terraform plan -out=day12.tfplan   # ~ state の in-place update のみ
terraform apply day12.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" --query 'State' --output text
sleep 120; aws logs tail "$LOG_GROUP" --since 2m --format short | grep received   # 何も出ないこと

# (b) tfvars の schedule_state の行を削除する
terraform plan -out=day12.tfplan   # ~ state の in-place update のみ
terraform apply day12.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" --query 'State' --output text
sleep 120; aws logs tail "$LOG_GROUP" --since 2m --format short | grep received
```

```bash
# #5検証（タイムゾーン）
# (a) 3分後のJSTの時刻をcron式にしてtfvarsに追記する
M=$(TZ=Asia/Tokyo date -d '+3 minutes' +%-M)
H=$(TZ=Asia/Tokyo date -d '+3 minutes' +%-H)
echo "schedule_expression = \"cron($M $H * * ? *)\"" >> terraform.tfvars
echo "期待する発火時刻: JST $H:$M"
terraform plan -out=day12.tfplan   # ~ schedule_expression の in-place update
terraform apply day12.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" \
  --query '[ScheduleExpression,ScheduleExpressionTimezone]' --output text
sleep 240; aws logs tail "$LOG_GROUP" --since 5m --format short | grep received

# (b) tfvars の schedule_expression の行を削除する
terraform plan -out=day12.tfplan
terraform apply day12.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" \
  --query 'ScheduleExpression' --output text
```

```bash
# Schedulerのメトリクス確認（#6、#7で使う。セッションを切った場合は再定義する）
sched_metrics() {
  START=$(date -u -d '-20 minutes' +%Y-%m-%dT%H:%M:%SZ)
  END=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  for m in InvocationAttemptCount TargetErrorCount InvocationDroppedCount; do
    echo "== $m"
    aws cloudwatch get-metric-statistics \
      --namespace AWS/Scheduler --metric-name "$m" \
      --dimensions Name=ScheduleGroup,Value="$GROUP" \
      --start-time "$START" --end-time "$END" \
      --period 60 --statistics Sum \
      --query 'sort_by(Datapoints,&Timestamp)[].[Timestamp,Sum]' --output text
  done
}
```

```bash
# #6検証（Scheduler実行ロールの権限不足）
# (a) tfvars に grant_invoke_permission = false を書いたあとに実行する
terraform plan -out=day12.tfplan   # invoke[0] の削除のみ（1 to destroy）
terraform apply day12.tfplan
aws iam list-role-policies --role-name "$SCHED_ROLE"   # 空であること
sleep 180; aws logs tail "$LOG_GROUP" --since 2m --format short | grep received   # 何も出ないこと

# (b) メトリクスの確認（反映待ちのため、数分おいて再実行する）
sched_metrics

# (c) tfvars の grant_invoke_permission の行を削除する
terraform plan -out=day12.tfplan
terraform apply day12.tfplan
aws iam list-role-policies --role-name "$SCHED_ROLE"   # invoke であること
sleep 120; aws logs tail "$LOG_GROUP" --since 2m --format short | grep received
```

```bash
# #7検証（関数エラー時の挙動）
# (a) 非同期呼び出しの設定の有無
aws lambda get-function-event-invoke-config --function-name "$FUNC"   # ResourceNotFoundException

# (b) tfvars に schedule_action = "fail" を書いたあとに実行する
terraform plan -out=day12.tfplan   # スケジュールの input の in-place update
terraform apply day12.tfplan
sleep 90; aws logs tail "$LOG_GROUP" --since 3m --format short | grep received   # "action":"fail" が出る

# (c) tfvars に schedule_state = "DISABLED" を書いたあとに実行する
terraform apply -auto-approve
sleep 240   # Lambda の非同期再試行が完了するまで待つ
aws logs tail "$LOG_GROUP" --since 10m --format short \
  | grep "received request_id" \
  | sed -E 's/.*request_id=([a-f0-9-]+).*/\1/' | sort | uniq -c   # request_id ごとに3
sched_metrics

# (d) tfvars の schedule_action と schedule_state の行を削除する
terraform plan -out=day12.tfplan
terraform apply day12.tfplan
aws scheduler get-schedule --group-name "$GROUP" --name "$SCHEDULE" \
  --query '[State,Target.Input]' --output text
```

```bash
# #8検証（Destroyと残存確認）
terraform plan -destroy
terraform destroy
terraform state list   # 空であること

aws scheduler list-schedule-groups --name-prefix rehab-day12 \
  --query 'ScheduleGroups[].Name'
aws scheduler list-schedules --name-prefix rehab-day12 \
  --query 'Schedules[].Name'
aws lambda list-functions \
  --query "Functions[?starts_with(FunctionName, 'rehab-day12')].FunctionName"
aws iam list-roles \
  --query "Roles[?starts_with(RoleName, 'rehab-day12')].RoleName"
aws logs describe-log-groups \
  --log-group-name-prefix /aws/lambda/rehab-day12 \
  --query 'logGroups[].logGroupName'
```

# 環境削除

#8検証の手順で削除する。