動作検証用にVPC、ALB、EC2、VPC Endpoints、S3、IAM Policy、SNS、CloudWatch Alarmを作成する。

※各モジュールはDay19のものを流用

# 環境構築

```bash
cd day20-incident-response/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名・allowed_ingress_cidrs・メールアドレスを編集
curl -s https://checkip.amazonaws.com          # この値に /32 を付けて allowed_ingress_cidrs に書く
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day20.tfplan
terraform apply day20.tfplan
```

# 動作検証

ターミナルを2つ使う。ターミナルAは、アクセスログの記録に使い、#7 の復旧確認まで実行したままにする。操作と確認は、すべてターミナルBで実施する。

`apply` の後、EC2 の起動、S3 からのコンテンツ取得、最初のヘルスチェックに、2〜3分かかる。確認メール（SNS）のリンクをクリックし、`/health` が `ok` を返す状態になってから、ターミナルAを開始すること。

| # | 操作 | 確認すること |
|---|---|---|
| 1 | ターミナルAを開始し、3分後に、ターミナルBで `show_health`、各メトリクス、EC2 の状態、アラームの状態、アクセスログのステータス集計を確認（正常時のベースライン） | アクセスログのステータスが、すべて `200`。`show_health` で `healthy`。`HealthyHostCount` が `1.0`、`UnHealthyHostCount` が `0.0`。`RequestCount` が毎分約12件（5秒間隔のため）。`TargetResponseTime` が数ミリ秒台。`HTTPCode_ELB_5XX_Count` と `HTTPCode_Target_5XX_Count` は、データなし（5xx がない場合は報告されない想定）。`StatusCheckFailed` が `0.0`。EC2 は `running`。アラームは3つとも `OK`（初回の評価前は `INSUFFICIENT_DATA` の場合がある） |
| 2 | 障害発生時刻を記録し、`stop-instances` で EC2 を停止。`wait instance-stopped` の後、EC2 の状態と、アクセスログの末尾を確認 | 停止要求の結果が `stopping running`。EC2 の状態が `stopped` で、`StateTransitionReason` に停止操作の時刻が記録される。アクセスログの末尾に、`200` 以外のステータスが現れる（ステータスコードは観察して確認する。503 の想定） |
| 3 | `show_health` を、停止直後、1分後、3分後に実行 | State が `unused`、Reason が `Target.InvalidState`、Description が停止状態を示す（公式の記載どおりかを確認する）。Day 19 の `unhealthy` / `Target.FailedHealthChecks` と異なることを確認する。State が時間経過で変わるかは、観察して確認する |
| 4 | 停止の4分後以降に、各メトリクスとアラームの状態を確認（`HealthyHostCount`、`UnHealthyHostCount`、`RequestCount`、`HTTPCode_ELB_5XX_Count`、`HTTPCode_Target_5XX_Count`、`TargetResponseTime`、`alarms`） | `HealthyHostCount` が、障害発生時刻の直後に `1.0` から `0.0` に変わる。`UnHealthyHostCount` は、`0.0` のままか `1.0` になるかを観察する（`unused` は数えられない想定。未確認）。`HTTPCode_ELB_5XX_Count` が、障害発生時刻以降に増える想定。`HTTPCode_Target_5XX_Count` は、データなしの想定（ターゲットが応答しないため）。`RequestCount` と `TargetResponseTime` は、障害中に減少またはデータなしになる想定。`elb-5xx` が `ALARM` の想定。`unhealthy-hosts` と `ec2-status-check` の状態は、観察して確認する |
| 5 | EC2 の状態、`describe-instance-status`、`StatusCheckFailed` の3つのメトリクスを確認 | EC2 は `stopped`。`describe-instance-status` は `stopped not-applicable not-applicable` の想定。`StatusCheckFailed*` は、停止前は `0.0`、停止後はデータなしの想定（観察して確認する） |
| 6 | **(a)** アクセスログから、ステータスの集計、失敗率、最初と最後の失敗時刻を確認<br>**(b)** 3つのアラームの状態遷移の履歴を確認<br>**(c)** 障害発生時刻と、ここまでの確認結果を突き合わせる | **(a)** `000` が含まれない（ALB には到達できている）。`200` 以外のステータスの件数と、失敗率が算出できる。最初の失敗時刻が、障害発生時刻の直後。<br>**(b)** `elb-5xx` が `ALARM` に遷移した時刻が、記録される想定。`unhealthy-hosts` と `ec2-status-check` に遷移があるかは、観察して確認する。<br>**(c)** 障害発生時刻、最初の失敗、Target Health の変化、メトリクスの変化、アラームの発報の順序を、時系列で説明できる。結論は、`ALB は稼働しており、ターゲットグループに InService の対象がなく、原因は EC2 の停止` |
| 7 | **(a)** `start-instances` で EC2 を起動し、`wait` で、起動、ステータスチェック、ターゲットの InService を待つ<br>**(b)** `show_health`、ALB 経由のアクセス、EC2 のアドレスを確認<br>**(c)** 3分後に、アラームの状態、`HealthyHostCount`、アクセスログの末尾を確認<br>**(d)** ターミナルAを停止し、障害の最初と最後の失敗時刻、失敗率を確認 | **(a)** 起動要求の結果が `pending stopped`。`wait` がすべて成功する。<br>**(b)** `show_health` で `healthy`。`/instance` の応答が、同じインスタンス ID で、`/health` が `ok`。Private IP が #5 と同じで、Public IP は `None`（停止と起動では、Private IP が維持される想定）。<br>**(c)** アラームが `OK` に戻る想定。`HealthyHostCount` が `1.0` に戻る。アクセスログの末尾が `200`。<br>**(d)** 最後の失敗時刻から、障害の継続時間と失敗率を算出できる |

```bash
# 準備ブロック（ターミナルB。セッションを切ったら再実行）
cd day20-incident-response/environments/dev
ALB_DNS=$(terraform output -raw alb_dns_name)
ALB_SUFFIX=$(terraform output -raw alb_arn_suffix)
TG_ARN=$(terraform output -raw target_group_arn)
TG_SUFFIX=$(terraform output -raw target_group_arn_suffix)
INSTANCE_ID=$(terraform output -raw instance_id)
START=$(date -u -d '-30 minutes' +%Y-%m-%dT%H:%M:%SZ)
show_health() { aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason,TargetHealth.Description]' --output table; }
alb_metric() { aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB --metric-name "$1" --dimensions Name=LoadBalancer,Value="$ALB_SUFFIX" --start-time "$START" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 60 --statistics "$2" --query "sort_by(Datapoints,&Timestamp)[].[Timestamp,$2]" --output text; }
tg_metric() { aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB --metric-name "$1" --dimensions Name=LoadBalancer,Value="$ALB_SUFFIX" Name=TargetGroup,Value="$TG_SUFFIX" --start-time "$START" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 60 --statistics "$2" --query "sort_by(Datapoints,&Timestamp)[].[Timestamp,$2]" --output text; }
ec2_metric() { aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name "$1" --dimensions Name=InstanceId,Value="$INSTANCE_ID" --start-time "$START" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 60 --statistics Maximum --query "sort_by(Datapoints,&Timestamp)[].[Timestamp,Maximum]" --output text; }
alarms() { aws cloudwatch describe-alarms --alarm-name-prefix rehab-day20 --query 'MetricAlarms[].[AlarmName,StateValue]' --output text; }
```

```bash
# ターミナルA: アクセス監視（#1 の前に開始し、#7 の復旧確認後に Ctrl-C で停止する）
cd day20-incident-response/environments/dev
ALB_DNS=$(terraform output -raw alb_dns_name)
rm -f /tmp/day20-access.log
while true; do echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $(curl -s -o /dev/null -m 15 -w '%{http_code} %{time_total}' "http://$ALB_DNS/")" | tee -a /tmp/day20-access.log; sleep 5; done
```

```bash
# #1検証（ターミナルB）
# ターミナルAの開始から3分後に実行する
awk '{c[$2]++} END{for(k in c) print k, c[k]}' /tmp/day20-access.log
show_health
tg_metric HealthyHostCount Maximum
tg_metric UnHealthyHostCount Maximum
alb_metric RequestCount Sum
alb_metric TargetResponseTime Average
alb_metric HTTPCode_ELB_5XX_Count Sum
alb_metric HTTPCode_Target_5XX_Count Sum
ec2_metric StatusCheckFailed
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].State.Name' --output text
alarms
```

```bash
# #2検証（ターミナルB）
FAULT_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ); echo "FAULT_AT=$FAULT_AT"
aws ec2 stop-instances --instance-ids "$INSTANCE_ID" --query 'StoppingInstances[0].[CurrentState.Name,PreviousState.Name]' --output text
aws ec2 wait instance-stopped --instance-ids "$INSTANCE_ID"
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].[State.Name,StateTransitionReason]' --output text
tail -n 5 /tmp/day20-access.log
```

```bash
# #3検証（ターミナルB）
show_health
# 1分後に実行する
sleep 60; show_health
# 3分後に実行する
sleep 120; show_health
```

```bash
# #4検証（ターミナルB）
# #2 の4分後以降に実行する（メトリクスの反映に遅れがあるため）
tg_metric HealthyHostCount Maximum
tg_metric UnHealthyHostCount Maximum
alb_metric RequestCount Sum
alb_metric HTTPCode_ELB_5XX_Count Sum
alb_metric HTTPCode_Target_5XX_Count Sum
alb_metric TargetResponseTime Average
alarms
```

```bash
# #5検証（ターミナルB）
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].[State.Name,StateTransitionReason,PrivateIpAddress]' --output text
aws ec2 describe-instance-status --instance-ids "$INSTANCE_ID" --include-all-instances --query 'InstanceStatuses[0].[InstanceState.Name,InstanceStatus.Status,SystemStatus.Status]' --output text
ec2_metric StatusCheckFailed
ec2_metric StatusCheckFailed_Instance
ec2_metric StatusCheckFailed_System
```

```bash
# #6検証（ターミナルB）
# (a)
awk '{c[$2]++} END{for(k in c) print k, c[k]}' /tmp/day20-access.log
awk '{t++; if($2!=200) f++} END{print "total="t, "failed="f+0, "rate="(f+0)/t*100"%"}' /tmp/day20-access.log
grep -v ' 200 ' /tmp/day20-access.log | sed -n '1p;$p'
# (b)
for a in unhealthy-hosts elb-5xx ec2-status-check; do echo "== $a"; aws cloudwatch describe-alarm-history --alarm-name "rehab-day20-dev-$a" --history-item-type StateUpdate --max-items 4 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output text; done
# (c)
echo "FAULT_AT=$FAULT_AT"
```

```bash
# #7検証（ターミナルB）
# (a)
aws ec2 start-instances --instance-ids "$INSTANCE_ID" --query 'StartingInstances[0].[CurrentState.Name,PreviousState.Name]' --output text
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
aws ec2 wait instance-status-ok --instance-ids "$INSTANCE_ID"
aws elbv2 wait target-in-service --target-group-arn "$TG_ARN" --targets Id="$INSTANCE_ID"
# (b)
show_health
for i in 1 2 3; do curl -s -m 5 "http://$ALB_DNS/instance"; echo; done
curl -s -m 5 "http://$ALB_DNS/health"
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].[State.Name,PrivateIpAddress,PublicIpAddress]' --output text
# (c) 3分後に実行する
sleep 180; alarms
tg_metric HealthyHostCount Maximum
tail -n 5 /tmp/day20-access.log
# (d) ターミナルAを Ctrl-C で停止したあとに実行する
grep -v ' 200 ' /tmp/day20-access.log | sed -n '1p;$p'
awk '{t++; if($2!=200) f++} END{print "total="t, "failed="f+0, "rate="(f+0)/t*100"%"}' /tmp/day20-access.log
```

# 環境削除

```bash
# Day20のリソース削除
terraform plan -destroy
terraform destroy
terraform state list   # 空であること
rm -f /tmp/day20-access.log
# 残存確認（Day 20 のリソース。すべて空であること。ALB と Interface Endpoint の ENI は、数分遅れて消える場合がある）
aws ec2 describe-vpcs --filters Name=tag:Day,Values=day20 --query 'Vpcs[].VpcId' --output text
aws ec2 describe-subnets --filters Name=tag:Day,Values=day20 --query 'Subnets[].SubnetId' --output text
aws ec2 describe-internet-gateways --filters Name=tag:Day,Values=day20 --query 'InternetGateways[].InternetGatewayId' --output text
aws ec2 describe-route-tables --filters Name=tag:Day,Values=day20 --query 'RouteTables[].RouteTableId' --output text
aws ec2 describe-vpc-endpoints --filters Name=tag:Day,Values=day20 --query 'VpcEndpoints[].VpcEndpointId' --output text
aws ec2 describe-security-groups --filters Name=tag:Day,Values=day20 --query 'SecurityGroups[].GroupId' --output text
aws ec2 describe-instances --filters Name=tag:Day,Values=day20 Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/rehab-day20-*" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'rehab-day20')].LoadBalancerArn" --output text
aws elbv2 describe-target-groups --query "TargetGroups[?starts_with(TargetGroupName, 'rehab-day20')].TargetGroupArn" --output text
aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab-day20')].Name" --output text
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day20')].RoleName" --output text
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day20')].InstanceProfileName" --output text
aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName, 'rehab-day20')].PolicyName" --output text
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day20 --query 'MetricAlarms[].AlarmName' --output text
aws sns list-topics --query "Topics[?contains(TopicArn, 'rehab-day20')].TopicArn" --output text
```

```bash
# 最終残存確認（Day 1〜20 全体。KMS の CUSTOMER 行が PendingDeletion のみで、それ以外はすべて空であること）
aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available,deleting --query 'NatGateways[].NatGatewayId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
aws ec2 describe-network-interfaces --filters Name=status,Values=available --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-instances --filters Name=tag:Project,Values=aws-rehabilitation Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-vpcs --filters Name=tag:Project,Values=aws-rehabilitation --query 'Vpcs[].VpcId' --output text
aws ec2 describe-vpc-endpoints --filters Name=tag:Project,Values=aws-rehabilitation --query 'VpcEndpoints[].VpcEndpointId' --output text
aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'rehab')].LoadBalancerArn" --output text
aws elbv2 describe-target-groups --query "TargetGroups[?starts_with(TargetGroupName, 'rehab')].TargetGroupArn" --output text
aws autoscaling describe-auto-scaling-groups --query "AutoScalingGroups[?starts_with(AutoScalingGroupName, 'rehab')].AutoScalingGroupName" --output text
aws rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier, 'rehab')].DBInstanceIdentifier" --output text
aws rds describe-db-snapshots --snapshot-type manual --query "DBSnapshots[?starts_with(DBSnapshotIdentifier, 'rehab')].DBSnapshotIdentifier" --output text
for k in $(aws kms list-keys --query 'Keys[].KeyId' --output text); do aws kms describe-key --key-id "$k" --query 'KeyMetadata.[KeyId,KeyManager,KeyState]' --output text; done | grep CUSTOMER
aws kms list-aliases --query "Aliases[?starts_with(AliasName, 'alias/rehab')].AliasName" --output text
aws configservice describe-configuration-recorders --query 'ConfigurationRecorders[].name' --output text
aws configservice describe-delivery-channels --query 'DeliveryChannels[].name' --output text
aws configservice describe-config-rules --query "ConfigRules[?starts_with(ConfigRuleName, 'rehab')].ConfigRuleName" --output text
aws logs describe-log-groups --query "logGroups[?contains(logGroupName, 'rehab')].logGroupName" --output text
aws lambda list-functions --query "Functions[?starts_with(FunctionName, 'rehab')].FunctionName" --output text
aws sqs list-queues --queue-name-prefix rehab --output text
aws stepfunctions list-state-machines --query "stateMachines[?starts_with(name, 'rehab')].name" --output text
aws scheduler list-schedule-groups --name-prefix rehab --query 'ScheduleGroups[].Name' --output text
aws sns list-topics --query "Topics[?contains(TopicArn, 'rehab')].TopicArn" --output text
aws cloudwatch describe-alarms --alarm-name-prefix rehab --query 'MetricAlarms[].AlarmName' --output text
aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab')].Name" --output text
aws secretsmanager list-secrets --query 'SecretList[].Name' --output text
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab')].RoleName" --output text
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab')].InstanceProfileName" --output text
aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName, 'rehab')].PolicyName" --output text
```