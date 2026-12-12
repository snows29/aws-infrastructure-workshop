動作検証用にCloudWatch(Log Group, Alarm)、SNSを作成する。

# 環境構築

```bash
cd day09-cloudwatch/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名とメールアドレスを環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day09.tfplan
terraform apply day09.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | Log Group の保持日数が1。アラームの `Namespace` が `AWS/Logs`、`MetricName` が `IncomingLogEvents`、`Dimensions` に Log Group 名、`Period` が60、`Threshold` が1、`TreatMissingData` が `notBreaching`、`AlarmActions` と `OKActions` にSNSトピックのARN。SNSの購読は `PendingConfirmation`（`SubscriptionsPending` が1）。アラームの初期状態は `INSUFFICIENT_DATA` か `OK`（観察する） |
| 2 | 下記の「共通準備」を実行し、**購読を確認する前に**、`put_logs 1` でログを1件送る。1〜3分後に、アラームの状態、購読の状態を確認。メールの受信を確認 | アラームは `ALARM` に遷移する想定（遷移までの時間を観察する）。ただしメールは届かない想定。`list-subscriptions-by-topic` が `PendingConfirmation` のため、通知先として有効でないと分かる（アラームは動いているが、通知経路が成立していない） |
| 3 | 確認メール（`AWS Notification - Subscription Confirmation`）のリンクをクリックして、購読を確認する。`list-subscriptions-by-topic` で状態を確認。アラームが `OK` に戻るのを待ってから、`put_logs 1` を実行。続けて、アラームの履歴とメトリクスを確認 | 購読が、`PendingConfirmation` ではなく、実際のARNになる。`ALARM` のメールと、その後の `OK` のメールが届く想定。メールには、アラーム名、新しい状態、遷移の理由（閾値を超えたデータポイント）が含まれる。`describe-alarm-history` に `INSUFFICIENT_DATA`／`OK`／`ALARM`／`OK` の遷移が残る。`get-log-events` はログの本文、`get-metric-statistics` は1分ごとの件数の集計で、ログとメトリクスは別のデータであると確認する。購読を確認する前に送った通知は、確認後に遅れて届かない想定（再送されない） |
| 4 | **(a)** tfvars に `alarm_threshold = 5` を書いて `plan` → `apply`。`OK` を確認してから、`put_logs 3`、続けて `put_logs 6`<br>**(b)** tfvars の `alarm_threshold` の行を削除（既定値の1に戻す）し、`alarm_evaluation_periods = 2` と `alarm_datapoints_to_alarm = 2` を書いて `plan` → `apply`。`OK` を確認してから、`put_logs 1` を、1分ほど空けて2回実行<br>確認後は、tfvars の追記した行をすべて削除して `apply` | **(a)** `plan` はアラームの in-place 更新のみ。3件では `OK` のまま、6件で `ALARM` になる想定（閾値は、1期間あたりの合計で評価される）。更新の直後に、状態が一時的に `INSUFFICIENT_DATA` になるかを観察する。<br>**(b)** `plan` はアラームの in-place 更新のみ。1回目の送信後は、`OK` のまま。連続する2期間が両方とも閾値を超えると、`ALARM` になる想定。`StateReason` に、評価に使った期間の数が出るかを観察する。評価期間とデータポイントの数の設定で、検知の速さと誤検知のしやすさが変わる |
| 5 | **(a)** tfvars に `alarm_actions_enabled = false` を書いて `plan` → `apply`。`OK` を確認してから `put_logs 1`。状態、`ActionsEnabled`、メールの受信を確認。確認後は tfvars を戻して `apply`<br>**(b)** `OK` を確認してから、`set-alarm-state --state-value ALARM` を実行。メールの受信とアラームの履歴を確認 | **(a)** アラームは `ALARM` になるが、メールは届かない想定。`ActionsEnabled` が `false` であることが原因と分かる（アラームの判定と、アクションの実行は別である）。<br>**(b)** メトリクスを使わずに、通知経路（アラーム → SNS → メール）のみを検証できる。メールが届けば、通知経路は正常と分かり、(a)や #2 のようにメールが届かない場合の原因を、メトリクス側と通知側に切り分けられる。手動で変えた状態は、次の評価で `OK` に戻る想定（観察する） |
| 6 | `plan -destroy` → `destroy`。続けて、`terraform state list`、Log Group、アラーム、SNSトピック、購読の残存を確認 | `terraform state list` が空。Log Group、アラーム、SNSトピックが残っていない。購読も、トピックと一緒になくなっている想定 |

```bash
# #1検証
# 構成確認（environments/dev で実行）
LOG_GROUP=$(terraform output -raw log_group_name)
TOPIC_ARN=$(terraform output -raw sns_topic_arn)
ALARM_NAME=$(terraform output -raw alarm_name)

aws logs describe-log-groups --log-group-name-prefix "${LOG_GROUP}" \
  --query 'logGroups[].[logGroupName,retentionInDays,kmsKeyId]' --output table
aws cloudwatch describe-alarms --alarm-names "${ALARM_NAME}" \
  --query 'MetricAlarms[].[StateValue,Namespace,MetricName,Dimensions,Statistic,Period,EvaluationPeriods,DatapointsToAlarm,Threshold,ComparisonOperator,TreatMissingData,ActionsEnabled,AlarmActions,OKActions]'
aws sns get-topic-attributes --topic-arn "${TOPIC_ARN}" \
  --query 'Attributes.[SubscriptionsPending,SubscriptionsConfirmed,Policy]'
aws sns list-subscriptions-by-topic --topic-arn "${TOPIC_ARN}" \
  --query 'Subscriptions[].[Protocol,SubscriptionArn]' --output table
```

```bash
# 共通準備（ターミナルを開き直したら、変数と関数の定義を再実行すること。ログストリームの作成は初回のみ）
aws logs create-log-stream --log-group-name "${LOG_GROUP}" --log-stream-name test

# 指定した件数のログイベントを、1回のAPI呼び出しで送る
put_logs() {
  local n="${1:-1}" ts args=() i
  ts=$(( $(date +%s) * 1000 ))
  for i in $(seq 1 "${n}"); do args+=("timestamp=${ts},message=test-${i}"); done
  aws logs put-log-events --log-group-name "${LOG_GROUP}" --log-stream-name test --log-events "${args[@]}"
}

# アラームの状態の確認
alarm_state() {
  aws cloudwatch describe-alarms --alarm-names "${ALARM_NAME}" \
    --query 'MetricAlarms[].[StateValue,ActionsEnabled,StateReason]' --output table
}
```

```bash
# #2検証
put_logs 1
# 1〜3分後に実行する
alarm_state
aws sns list-subscriptions-by-topic --topic-arn "${TOPIC_ARN}" \
  --query 'Subscriptions[].[Protocol,SubscriptionArn]' --output table
```

```bash
# #3検証
# メールのリンクをクリックしたあとに実行する
aws sns list-subscriptions-by-topic --topic-arn "${TOPIC_ARN}" \
  --query 'Subscriptions[].[Protocol,SubscriptionArn]' --output table
alarm_state          # OK に戻ってから、次に進む
put_logs 1

# 1〜3分後に実行する
alarm_state
aws cloudwatch describe-alarm-history --alarm-name "${ALARM_NAME}" --history-item-type StateUpdate \
  --max-records 10 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output table

# ログの本文と、メトリクス（1分ごとの件数）を比較する
aws logs get-log-events --log-group-name "${LOG_GROUP}" --log-stream-name test \
  --query 'events[].message'
aws cloudwatch get-metric-statistics --namespace AWS/Logs --metric-name IncomingLogEvents \
  --dimensions Name=LogGroupName,Value="${LOG_GROUP}" \
  --start-time "$(date -u -d '-15 minutes' +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --period 60 --statistics Sum --query 'sort_by(Datapoints,&Timestamp)[].[Timestamp,Sum]' --output table
```

```bash
# #4検証
# (a) tfvars に alarm_threshold = 5 を書いたあとに実行する
terraform plan -out=day09.tfplan
terraform apply day09.tfplan
alarm_state          # OK を確認してから、次に進む
put_logs 3
# 2〜3分後に実行する
alarm_state
put_logs 6
# 2〜3分後に実行する
alarm_state

# (b) tfvars の alarm_threshold の行を削除し、alarm_evaluation_periods = 2 と
#     alarm_datapoints_to_alarm = 2 を書いたあとに実行する
terraform plan -out=day09.tfplan
terraform apply day09.tfplan
alarm_state          # OK を確認してから、次に進む（(a)の ALARM が残っている場合は、OK に戻るのを待つ）
put_logs 1
sleep 60; put_logs 1
# 2〜3分後に実行する
alarm_state
aws cloudwatch describe-alarm-history --alarm-name "${ALARM_NAME}" --history-item-type StateUpdate \
  --max-records 5 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output table
```

```bash
# #5検証
# (a) tfvars 変更後に実行する
terraform plan -out=day09.tfplan
terraform apply day09.tfplan
alarm_state          # OK を確認してから、次に進む
put_logs 1
# 1〜3分後に実行する
alarm_state

# (b) tfvars を戻して apply し、OK を確認してから実行する
aws cloudwatch set-alarm-state --alarm-name "${ALARM_NAME}" --state-value ALARM \
  --state-reason "manual test"
alarm_state
aws cloudwatch describe-alarm-history --alarm-name "${ALARM_NAME}" --history-item-type StateUpdate \
  --max-records 5 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output table

# 1〜3分後に実行する（OKに戻ることを確認する）
alarm_state
```

```bash
# #6検証
terraform plan -destroy
terraform destroy

# 残存確認
terraform state list
aws logs describe-log-groups --log-group-name-prefix "/rehab-day09" --query 'logGroups[].logGroupName'
aws cloudwatch describe-alarms --alarm-name-prefix "rehab-day09" --query 'MetricAlarms[].AlarmName'
aws sns list-topics --query "Topics[?contains(TopicArn,'rehab-day09')].TopicArn"
aws sns list-subscriptions --query "Subscriptions[?contains(TopicArn,'rehab-day09')].SubscriptionArn"
```

- #2〜#5は、アラームの評価に、数分かかる。
- #4(a)の `put_logs 3` で `OK` のまま、`put_logs 6` で `ALARM` になるかは、送信した1期間の中で、イベントが集計されるかどうかに依存する。分をまたぐと、結果が変わる可能性がある。

# 環境削除

#6検証の手順で削除する。