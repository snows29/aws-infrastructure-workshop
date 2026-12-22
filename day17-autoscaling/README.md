動作検証用にVPC、ALB、Auto Scaling Group（Launch Template、ステップスケーリング、CloudWatch Alarm）を作成する。

※VPCのモジュールはday16の modules/vpc、CloudWatch Alarmはday09の modules/cloudwatch-alarm を流用。ALBはday16の modules/alb を複製して拡張している。

# 環境構築

```bash
cd day17-autoscaling/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名と allowed_ingress_cidrs を編集
curl -s https://checkip.amazonaws.com          # この値に /32 を付けて allowed_ingress_cidrs に書く
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day17.tfplan
terraform apply day17.tfplan
```

# 動作検証

環境構築の apply から、2〜3分待ってから実施すること（インスタンスの起動と最初のヘルスチェックに時間がかかるため）。

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `terraform state list \| grep -c target_group_attachment` → `show_asg` → `show_health` → `req /` → ASG の設定、Launch Template、`tag:Day` のインスタンスを、各 `describe-*` で確認 | `grep -c` の結果が `0`（ALB への登録は Terraform のリソースではなく、ASG が行う）。ASG は Min / Desired / Max が `1 1 3` で、1台が `InService` / `Healthy`。`show_health` で1台が `healthy` で、`req /` の `instance=` が ASG のインスタンス ID と一致する。ASG のヘルスチェックは `ELB`、猶予期間 `120`、既定のウォームアップ `60`、Target Group の ARN が `$TG_ARN`。Launch Template は Version `1`、`t3.micro`、HttpTokens `required`、Monitoring `True`。`tag:Day=day17` の running インスタンスが1台で、ASG のインスタンスと一致する |
| 2 | **(a)** `set-desired-capacity 2` → 1分半後に `show_asg`、`show_health`、`req /`、`terraform plan`<br>**(b)** `set-desired-capacity 4`<br>**(c)** `set-desired-capacity 1` で1台に戻す。tfvars に `min_size = 2` を書き、`plan` → `apply`。1分半後に `show_asg`<br>確認後は tfvars の `min_size` の行を削除し、`apply` → `set-desired-capacity 1` で戻す | **(a)** 2台が `InService`。AZ は異なる想定（ASG の AZ 均等配置。観察して確認する）。`show_health` で2台とも `healthy`。`req /` に2台分の `instance=` が現れる。`terraform plan` は `No changes`（`desired_capacity` の変更は `ignore_changes` で無視されるため）。<br>**(b)** Desired が Max（3）を超えるため、エラーになり、台数は変わらない（エラーメッセージは観察して確認する）。<br>**(c)** `plan` は ASG の in-place 更新（作り直しではない）。`apply` 後、Min が `2` になり、Desired も `2` に上がる想定（ASG は Desired が Min を下回ると引き上げる。provider の挙動は観察して確認する） |
| 3 | **(a)** tfvars に `instance_type = "t3.small"` を書き、`plan` → `apply`。`describe-launch-templates` で Default / Latest、`describe-launch-template-versions` でバージョンごとのタイプ、`describe-instances` で既存インスタンスのタイプを確認<br>**(b)** `terminate-instance-in-auto-scaling-group` で1台を終了（Desired は減らさない）。4分後に `show_asg`、`show_health`、新インスタンスのタイプを確認<br>**(c)** tfvars の `instance_type` の行を削除し、`plan` → `apply`。`describe-launch-templates` で確認 | **(a)** `plan` は Launch Template と ASG の in-place 更新で、インスタンスの作り直しは出ない。Default / Latest が `2 2`。バージョン1は `t3.micro`、バージョン2は `t3.small`。既存のインスタンスは `t3.micro` のまま。<br>**(b)** 台数は1台のままで、インスタンス ID が変わる。新しいインスタンスは `t3.small` の想定（観察して確認する）。`show_health` で `healthy`。<br>**(c)** Default / Latest が `3 3`（バージョン3は `t3.micro`）。現在のインスタンスは `t3.small` のまま（Destroy で削除する） |
| 4 | **(a)** ASG のポリシーと、`rehab-day17` のアラームを `describe-policies`、`describe-alarms` で確認<br>**(b)** 全インスタンスに `cpuload` を15分間実行（SSM `send-command`）。`list-command-invocations` で Status を確認<br>**(c)** 5分後に `describe-alarms`（状態）、`describe-alarm-history`（`cpu-high` の遷移履歴）、`show_asg`、`activities`、`show_health`、`req /` | **(a)** ポリシーは2つ。`-scale-out` は `StepScaling` / `ChangeInCapacity` / `1`、`-scale-in` は `-1`。アラームは2つ。`cpu-high` は閾値 `60`、`GreaterThanOrEqualToThreshold`、期間 `60`、評価 `2`、アクションは scale-out ポリシー。`cpu-low` は閾値 `20`、`LessThanThreshold`、期間 `60`、評価 `3`、アクションは scale-in ポリシー。<br>**(b)** Status が `Success`。<br>**(c)** `cpu-high` が `ALARM` に遷移する想定（遷移の履歴は `describe-alarm-history` で確認する。スケールアウト後に平均 CPU が閾値を下回り、確認時点では `OK` に戻っている場合がある想定。観察して確認する）。Desired が `1` から `2` に増え、`activities` に Launching が記録される。2台目が `InService` になり、`show_health` で2台とも `healthy`（ALB に自動登録される）。3台目は起動しない想定（2台目はアイドルのため、平均 CPU が閾値を下回る。観察して確認する） |
| 5 | **(a)** 全インスタンスの `cpuload` を停止（SSM `send-command`）。`list-command-invocations` で Status を確認<br>**(b)** 6分後に `describe-alarms`（状態）、`show_asg`、`activities`、`show_health` | **(a)** Status が `Success`（`cpuload` がないインスタンスでも `\|\| true` で成功扱いになる）。<br>**(b)** `cpu-low` が `ALARM` に遷移する想定。Desired が `2` から `1` に減り、`activities` に Terminating が記録される。1台が `InService`、`show_health` で `healthy`。1台（Min）に達した後は、アラームが `ALARM` のままでも、台数は減らない。終了対象のインスタンスは、観察して確認する |
| 6 | **(a)** `first_instance` でインスタンスを取得し、SSM `send-command` で `rehab-web` を停止<br>**(b)** 5分後に `show_asg`、`show_health`、`activities`、終了アクティビティの Cause、`req /` | **(a)** Status が `Success`。<br>**(b)** 停止したインスタンスが ASG から消え、新しい ID のインスタンスが `InService` になる（台数は Desired のまま `1`）。終了アクティビティの Cause に、ELB ヘルスチェックの失敗が記録される想定（文言は観察して確認する）。`show_health` で新しいインスタンスが `healthy`。`req /` の `instance=` が新しい ID。1台構成のため、置換中は応答できない |

```bash
# 準備ブロック（セッションを切ったら再実行）
cd day17-autoscaling/environments/dev
ALB_DNS=$(terraform output -raw alb_dns_name)
TG_ARN=$(terraform output -raw target_group_arn)
ASG=$(terraform output -raw asg_name)
LT_ID=$(terraform output -raw launch_template_id)
show_health() { aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]' --output table; }
show_asg() { aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].[MinSize,DesiredCapacity,MaxSize]' --output text; aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[].[InstanceId,AvailabilityZone,LifecycleState,HealthStatus]' --output table; }
activities() { aws autoscaling describe-scaling-activities --auto-scaling-group-name "$ASG" --max-items 6 --query 'Activities[].[StartTime,StatusCode,Description]' --output table; }
asg_ids() { aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[].InstanceId' --output text; }
first_instance() { aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text; }
req() { for i in 1 2 3 4 5 6; do curl -s -m 5 "http://$ALB_DNS$1"; echo; done; }
```

```bash
# #1検証
terraform state list | grep -c target_group_attachment
show_asg
show_health
req /
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" --query 'AutoScalingGroups[0].[HealthCheckType,HealthCheckGracePeriod,DefaultInstanceWarmup,TargetGroupARNs[0]]' --output text
echo "$TG_ARN"
aws ec2 describe-launch-template-versions --launch-template-id "$LT_ID" --versions '$Latest' --query 'LaunchTemplateVersions[0].[VersionNumber,LaunchTemplateData.InstanceType,LaunchTemplateData.MetadataOptions.HttpTokens,LaunchTemplateData.Monitoring.Enabled]' --output text
aws ec2 describe-instances --filters Name=tag:Day,Values=day17 Name=instance-state-name,Values=running --query 'Reservations[].Instances[].[InstanceId,InstanceType,Placement.AvailabilityZone]' --output text
```

```bash
# #2検証
# (a)
aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 2
# 1分半後に実行する
sleep 90; show_asg
show_health
req /
terraform plan
# (b)
aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 4
show_asg
# (c) 1台に戻してから、tfvars に min_size = 2 を書いたあとに実行する
aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 1
sleep 90; show_asg
terraform plan -out=day17.tfplan
terraform apply day17.tfplan
# 1分半後に実行する
sleep 90; show_asg
# 確認後に実行する（tfvars の min_size の行を削除したあと）
terraform plan -out=day17.tfplan
terraform apply day17.tfplan
aws autoscaling set-desired-capacity --auto-scaling-group-name "$ASG" --desired-capacity 1
sleep 90; show_asg
```

```bash
# #3検証
# (a) tfvars に instance_type = "t3.small" を書いたあとに実行する
terraform plan -out=day17.tfplan
terraform apply day17.tfplan
aws ec2 describe-launch-templates --launch-template-ids "$LT_ID" --query 'LaunchTemplates[0].[DefaultVersionNumber,LatestVersionNumber]' --output text
aws ec2 describe-launch-template-versions --launch-template-id "$LT_ID" --query 'LaunchTemplateVersions[].[VersionNumber,LaunchTemplateData.InstanceType]' --output text
aws ec2 describe-instances --instance-ids "$(first_instance)" --query 'Reservations[0].Instances[0].InstanceType' --output text
# (b)
aws autoscaling terminate-instance-in-auto-scaling-group --instance-id "$(first_instance)" --no-should-decrement-desired-capacity
# 4分後に実行する
sleep 240; show_asg
show_health
aws ec2 describe-instances --instance-ids "$(first_instance)" --query 'Reservations[0].Instances[0].InstanceType' --output text
# (c) tfvars の instance_type の行を削除したあとに実行する
terraform plan -out=day17.tfplan
terraform apply day17.tfplan
aws ec2 describe-launch-templates --launch-template-ids "$LT_ID" --query 'LaunchTemplates[0].[DefaultVersionNumber,LatestVersionNumber]' --output text
```

```bash
# #4検証
# (a)
aws autoscaling describe-policies --auto-scaling-group-name "$ASG" --query 'ScalingPolicies[].[PolicyName,PolicyType,AdjustmentType,StepAdjustments[0].ScalingAdjustment]' --output text
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day17 --query 'MetricAlarms[].[AlarmName,Threshold,ComparisonOperator,Period,EvaluationPeriods,AlarmActions[0]]' --output text
# (b) SSMに登録済みであること（PingStatus が Online）を確認してから実行する
aws ssm describe-instance-information --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output text
IDS=$(asg_ids)
CMD_ID=$(aws ssm send-command --instance-ids $IDS --document-name AWS-RunShellScript --parameters 'commands=["systemd-run --unit=cpuload /usr/local/bin/cpuload 900"]' --query Command.CommandId --output text)
sleep 10; aws ssm list-command-invocations --command-id "$CMD_ID" --query 'CommandInvocations[].[InstanceId,Status]' --output text
# (c) 5分後に実行する
sleep 300; aws cloudwatch describe-alarms --alarm-name-prefix rehab-day17 --query 'MetricAlarms[].[AlarmName,StateValue]' --output text
aws cloudwatch describe-alarm-history --alarm-name rehab-day17-dev-cpu-high --history-item-type StateUpdate --max-items 5 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output text
show_asg
activities
show_health
req /
```

```bash
# #5検証
# (a)
IDS=$(asg_ids)
CMD_ID=$(aws ssm send-command --instance-ids $IDS --document-name AWS-RunShellScript --parameters 'commands=["systemctl stop cpuload || true"]' --query Command.CommandId --output text)
sleep 10; aws ssm list-command-invocations --command-id "$CMD_ID" --query 'CommandInvocations[].[InstanceId,Status]' --output text
# (b) 6分後に実行する
sleep 360; aws cloudwatch describe-alarms --alarm-name-prefix rehab-day17 --query 'MetricAlarms[].[AlarmName,StateValue]' --output text
show_asg
activities
show_health
```

```bash
# #6検証
# (a)
INSTANCE_ID=$(first_instance)
CMD_ID=$(aws ssm send-command --instance-ids "$INSTANCE_ID" --document-name AWS-RunShellScript --parameters 'commands=["systemctl stop rehab-web"]' --query Command.CommandId --output text)
aws ssm wait command-executed --command-id "$CMD_ID" --instance-id "$INSTANCE_ID"
aws ssm get-command-invocation --command-id "$CMD_ID" --instance-id "$INSTANCE_ID" --query Status --output text
# (b) 5分後に実行する
sleep 300; show_asg
show_health
activities
aws autoscaling describe-scaling-activities --auto-scaling-group-name "$ASG" --query "Activities[?starts_with(Description, 'Terminating')].[Description,Cause]" --output text
req /
```

# 環境削除

```bash
terraform plan -destroy
terraform destroy
terraform state list   # 空であること
# 残存確認（すべて空であること。ALB の ENI は、数分遅れて消える場合がある）
aws autoscaling describe-auto-scaling-groups --query "AutoScalingGroups[?starts_with(AutoScalingGroupName, 'rehab-day17')].AutoScalingGroupName" --output text
aws ec2 describe-launch-templates --query "LaunchTemplates[?starts_with(LaunchTemplateName, 'rehab-day17')].LaunchTemplateId" --output text
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day17 --query 'MetricAlarms[].AlarmName' --output text
aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'rehab-day17')].LoadBalancerArn" --output text
aws elbv2 describe-target-groups --query "TargetGroups[?starts_with(TargetGroupName, 'rehab-day17')].TargetGroupArn" --output text
aws ec2 describe-instances --filters Name=tag:Day,Values=day17 Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
aws ec2 describe-network-interfaces --filters Name=status,Values=available --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/rehab-day17-*" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws ec2 describe-security-groups --filters Name=tag:Day,Values=day17 --query 'SecurityGroups[].GroupId' --output text
aws ec2 describe-vpcs --filters Name=tag:Day,Values=day17 --query 'Vpcs[].VpcId' --output text
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day17')].RoleName" --output text
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day17')].InstanceProfileName" --output text
```