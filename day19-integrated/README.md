動作検証用にVPC、ALB、EC2、VPC Endpoints、S3、IAM Policy、SNS、CloudWatch Alarmを作成する。

※VPCのモジュールはday17の modules/vpc、ALBはday17の modules/alb、EC2はday16の modules/ec2、VPC Endpointsはday05の modules/vpc-endpoints、S3はday07の modules/s3-bucket、IAM Policyはday18の modules/iam-policy、SNSはday09の modules/sns、CloudWatch Alarmはday17の modules/cloudwatch-alarm を流用。

# 環境構築

```bash
cd day19-integrated/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名・allowed_ingress_cidrs・メールアドレスを編集
curl -s https://checkip.amazonaws.com          # この値に /32 を付けて allowed_ingress_cidrs に書く
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day19.tfplan
terraform apply day19.tfplan
```

# 動作検証

`apply` の後、EC2 の起動、S3 からのコンテンツ取得、最初のヘルスチェックに、2〜3分かかる。SSM に `Online` で登録されるまで、さらに数分かかることがある。

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `show_health` → `req /` → `req /instance` → `req /health` → ALB の Scheme・State、EC2 のアドレスを `describe-*` で確認 | `show_health` で1台が `healthy`。`req /` の応答が `rehab-day19 content from s3`（S3 のオブジェクトの内容）。`req /instance` の応答が `rehab-day19 instance=<ID> az=<AZ>` で、ID が `$INSTANCE_ID` と一致する。`req /health` の応答が `ok`。ALB は `internet-facing` / `active`。EC2 は Private IP のみで、Public IP は `None` |
| 2 | **(a)** EC2 の SG と ALB の SG のルールを `describe-security-group-rules` で確認<br>**(b)** Private Route Table のルートと、VPC Endpoint の一覧を確認<br>**(c)** SSM の登録状況を確認し、EC2 上で SSM のドメイン名の名前解決を実行<br>**(d)** EC2 上で、インターネット（`example.com`）への接続を実行 | **(a)** EC2 の SG は、80番の受信が ALB の SG ID を参照し、送信は 443 のみ。ALB の SG は、80番の受信が自分の CIDR で、送信は EC2 の SG ID 宛の 80番。<br>**(b)** Private Route Table は、`local` と、S3 のプレフィックスリストから `vpce-` への2本で、`0.0.0.0/0` はない。Endpoint は4つで、S3 は `Gateway`、SSM 系3つは `Interface`、すべて `available`。Interface の Private DNS は `True`。<br>**(c)** EC2 の PingStatus が `Online`。名前解決の結果が、EC2 と同じ Subnet（`10.0.10.0/24`）内のアドレスになる（Private DNS により Interface Endpoint の ENI に解決される想定）。<br>**(d)** `exit=28`（タイムアウト。Private Subnet にインターネットへの経路がないため。想定。観察して確認する） |
| 3 | **(a)** Role にアタッチされたポリシー、インラインポリシー、信頼ポリシー、IMDSv2 を確認<br>**(b)** `simulate-principal-policy` で、許可と拒否を確認（`s3:GetObject`、`s3:PutObject`、`s3:ListAllMyBuckets`、`ssm:UpdateInstanceInformation`、`s3:ListBucket` の prefix 条件）<br>**(c)** S3 側の、Public Access Block と、TLS 強制のポリシーを確認 | **(a)** アタッチ済みは `AmazonSSMManagedInstanceCore` と `rehab-day19-dev-web-s3-read` の2つ。インラインポリシーはなし。信頼ポリシーのプリンシパルは `ec2.amazonaws.com`。`HttpTokens` が `required`。<br>**(b)** `site/` 配下の `s3:GetObject` は `allowed`。`site/` 以外の `s3:GetObject`、`s3:PutObject`、`s3:ListAllMyBuckets` は `implicitDeny`。`ssm:UpdateInstanceInformation` は `allowed`。`s3:ListBucket` は、prefix が `site/` なら `allowed`、`other/` なら `implicitDeny`。<br>**(c)** Public Access Block の4項目がすべて `True`。`DenyInsecureTransport` の件数が `1` |
| 4 | **(a)** `req /` を数回実行したあと、`get-metric-statistics` で `HealthyHostCount`（Maximum）と `RequestCount`（Sum）を確認<br>**(b)** `describe-alarms` で、アラームの状態と設定を確認<br>**(c)** 確認メールのリンクをクリックしたあと、`get-topic-attributes` で購読状態を確認。`set-alarm-state` で `unhealthy-hosts` を `ALARM` にし、`describe-alarms` と `describe-alarm-history` で確認<br>**(d)** SSM で `rehab-web` を停止し、3分後に `show_health` と `describe-alarms`。起動し、3分後に `show_health` と `describe-alarms` | **(a)** `HealthyHostCount` の Maximum が `1.0`。`RequestCount` の Sum が、アクセスした回数以上になる想定（反映に1〜2分の遅れがあるため、観察する）。<br>**(b)** アラームは3つ（`unhealthy-hosts`、`elb-5xx`、`ec2-status-check`）。名前空間、メトリクス名、閾値が定義どおりで、アクションは `$TOPIC_ARN`。状態は `OK`（初回の評価前は `INSUFFICIENT_DATA` の場合がある）。<br>**(c)** `SubscriptionsConfirmed` が `1`。`set-alarm-state` の直後に、`unhealthy-hosts` が `ALARM`。履歴に、`ALARM` への更新が記録される（実際の状態は、次の評価で `OK` に戻る）。<br>**(d)** 停止後：`show_health` で `unhealthy`、Reason は `Target.FailedHealthChecks` の想定。`unhealthy-hosts` が `ALARM` になる想定。起動後：`healthy` に戻り、`unhealthy-hosts` が `OK` に戻る想定（観察して確認する） |

```bash
# 準備ブロック（セッションを切ったら再実行）
cd day19-integrated/environments/dev
ALB_DNS=$(terraform output -raw alb_dns_name)
ALB_ARN=$(terraform output -raw alb_arn)
ALB_SUFFIX=$(terraform output -raw alb_arn_suffix)
ALB_SG=$(terraform output -raw alb_security_group_id)
TG_ARN=$(terraform output -raw target_group_arn)
TG_SUFFIX=$(terraform output -raw target_group_arn_suffix)
EC2_SG=$(terraform output -raw web_security_group_id)
INSTANCE_ID=$(terraform output -raw instance_id)
ROLE_NAME=$(terraform output -raw web_role_name)
BUCKET=$(terraform output -raw bucket_id)
PRIV_RT=$(terraform output -raw private_route_table_id)
TOPIC_ARN=$(terraform output -raw alarm_topic_arn)
ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)
show_health() { aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]' --output table; }
req() { for i in 1 2 3; do curl -s -m 5 "http://$ALB_DNS$1"; echo; done; }
ssm_run() {
  CMD_ID=$(aws ssm send-command --instance-ids "$INSTANCE_ID" --document-name AWS-RunShellScript --parameters "commands=[\"$1\"]" --query Command.CommandId --output text)
  aws ssm wait command-executed --command-id "$CMD_ID" --instance-id "$INSTANCE_ID"
  aws ssm get-command-invocation --command-id "$CMD_ID" --instance-id "$INSTANCE_ID" --query '[Status,StandardOutputContent]' --output text
}
sim() { aws iam simulate-principal-policy --policy-source-arn "$ROLE_ARN" --action-names "$1" --resource-arns "$2" --query 'EvaluationResults[0].[EvalActionName,EvalResourceName,EvalDecision]' --output text; }
```

```bash
# #1検証
show_health
req /
req /instance
req /health
aws elbv2 describe-load-balancers --load-balancer-arns "$ALB_ARN" --query 'LoadBalancers[0].[Scheme,State.Code]' --output text
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].[PrivateIpAddress,PublicIpAddress]' --output text
```

```bash
# #2検証
# (a)
aws ec2 describe-security-group-rules --filters Name=group-id,Values="$EC2_SG" --query 'SecurityGroupRules[].[IsEgress,IpProtocol,FromPort,ReferencedGroupInfo.GroupId,CidrIpv4]' --output text
aws ec2 describe-security-group-rules --filters Name=group-id,Values="$ALB_SG" --query 'SecurityGroupRules[].[IsEgress,IpProtocol,FromPort,ReferencedGroupInfo.GroupId,CidrIpv4]' --output text
echo "ALB_SG=$ALB_SG EC2_SG=$EC2_SG"
# (b)
aws ec2 describe-route-tables --route-table-ids "$PRIV_RT" --query 'RouteTables[0].Routes[].[DestinationCidrBlock,DestinationPrefixListId,GatewayId]' --output text
aws ec2 describe-vpc-endpoints --filters Name=tag:Day,Values=day19 --query 'VpcEndpoints[].[ServiceName,VpcEndpointType,State,PrivateDnsEnabled]' --output text
# (c)
aws ssm describe-instance-information --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output text
ssm_run 'getent hosts ssm.ap-northeast-1.amazonaws.com'
# (d)
ssm_run 'curl -s -m 5 https://example.com > /dev/null; echo exit=$?'
```

```bash
# #3検証
# (a)
aws iam list-attached-role-policies --role-name "$ROLE_NAME" --query 'AttachedPolicies[].PolicyName' --output text
aws iam list-role-policies --role-name "$ROLE_NAME" --query PolicyNames --output text
aws iam get-role --role-name "$ROLE_NAME" --query 'Role.AssumeRolePolicyDocument.Statement[0].Principal.Service' --output text
aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].MetadataOptions.HttpTokens' --output text
# (b)
sim s3:GetObject "arn:aws:s3:::$BUCKET/site/index.html"
sim s3:GetObject "arn:aws:s3:::$BUCKET/other/index.html"
sim s3:PutObject "arn:aws:s3:::$BUCKET/site/index.html"
sim s3:ListAllMyBuckets '*'
sim ssm:UpdateInstanceInformation '*'
aws iam simulate-principal-policy --policy-source-arn "$ROLE_ARN" --action-names s3:ListBucket --resource-arns "arn:aws:s3:::$BUCKET" --context-entries ContextKeyName=s3:prefix,ContextKeyValues=site/,ContextKeyType=string --query 'EvaluationResults[0].[EvalActionName,EvalDecision]' --output text
aws iam simulate-principal-policy --policy-source-arn "$ROLE_ARN" --action-names s3:ListBucket --resource-arns "arn:aws:s3:::$BUCKET" --context-entries ContextKeyName=s3:prefix,ContextKeyValues=other/,ContextKeyType=string --query 'EvaluationResults[0].[EvalActionName,EvalDecision]' --output text
# (c)
aws s3api get-public-access-block --bucket "$BUCKET" --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' --output text
aws s3api get-bucket-policy --bucket "$BUCKET" --query Policy --output text | grep -c DenyInsecureTransport
```

```bash
# #4検証
# (a)
req /
START=$(date -u -d '-10 minutes' +%Y-%m-%dT%H:%M:%SZ)
END=$(date -u +%Y-%m-%dT%H:%M:%SZ)
aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB --metric-name HealthyHostCount --dimensions Name=LoadBalancer,Value="$ALB_SUFFIX" Name=TargetGroup,Value="$TG_SUFFIX" --start-time "$START" --end-time "$END" --period 60 --statistics Maximum --query 'Datapoints[].[Timestamp,Maximum]' --output text
aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB --metric-name RequestCount --dimensions Name=LoadBalancer,Value="$ALB_SUFFIX" --start-time "$START" --end-time "$END" --period 60 --statistics Sum --query 'Datapoints[].[Timestamp,Sum]' --output text
# (b)
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day19 --query 'MetricAlarms[].[AlarmName,StateValue,Namespace,MetricName,Threshold,AlarmActions[0]]' --output text
echo "$TOPIC_ARN"
# (c) 確認メールのリンクをクリックしたあとに実行する
aws sns get-topic-attributes --topic-arn "$TOPIC_ARN" --query 'Attributes.[SubscriptionsConfirmed,SubscriptionsPending]' --output text
aws cloudwatch set-alarm-state --alarm-name rehab-day19-dev-unhealthy-hosts --state-value ALARM --state-reason test
aws cloudwatch describe-alarms --alarm-names rehab-day19-dev-unhealthy-hosts --query 'MetricAlarms[0].[AlarmName,StateValue]' --output text
aws cloudwatch describe-alarm-history --alarm-name rehab-day19-dev-unhealthy-hosts --history-item-type StateUpdate --max-items 3 --query 'AlarmHistoryItems[].[Timestamp,HistorySummary]' --output text
# (d) 停止
ssm_run 'systemctl stop rehab-web'
# 3分後に実行する
sleep 180; show_health
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day19 --query 'MetricAlarms[].[AlarmName,StateValue]' --output text
# 起動
ssm_run 'systemctl start rehab-web'
# 3分後に実行する
sleep 180; show_health
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day19 --query 'MetricAlarms[].[AlarmName,StateValue]' --output text
```

- **コンテンツの取得に失敗した場合**：`/health` が `404` になり、Target が `unhealthy` になる。次のコマンドで、起動ログを確認できる（SSM が `Online` になってから実行）。

  ```bash
  # 起動ログの確認
  ssm_run 'tail -n 20 /var/log/cloud-init-output.log'
  ```

# 環境削除

```bash
terraform plan -destroy
terraform destroy
terraform state list   # 空であること
# 残存確認（すべて空であること。ALB と Interface Endpoint の ENI は、数分遅れて消える場合がある）
aws ec2 describe-vpcs --filters Name=tag:Day,Values=day19 --query 'Vpcs[].VpcId' --output text
aws ec2 describe-subnets --filters Name=tag:Day,Values=day19 --query 'Subnets[].SubnetId' --output text
aws ec2 describe-internet-gateways --filters Name=tag:Day,Values=day19 --query 'InternetGateways[].InternetGatewayId' --output text
aws ec2 describe-route-tables --filters Name=tag:Day,Values=day19 --query 'RouteTables[].RouteTableId' --output text
aws ec2 describe-vpc-endpoints --filters Name=tag:Day,Values=day19 --query 'VpcEndpoints[].VpcEndpointId' --output text
aws ec2 describe-security-groups --filters Name=tag:Day,Values=day19 --query 'SecurityGroups[].GroupId' --output text
aws ec2 describe-instances --filters Name=tag:Day,Values=day19 Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
aws ec2 describe-network-interfaces --filters Name=status,Values=available --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/rehab-day19-*" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'rehab-day19')].LoadBalancerArn" --output text
aws elbv2 describe-target-groups --query "TargetGroups[?starts_with(TargetGroupName, 'rehab-day19')].TargetGroupArn" --output text
aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab-day19')].Name" --output text
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day19')].RoleName" --output text
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day19')].InstanceProfileName" --output text
aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName, 'rehab-day19')].PolicyName" --output text
aws cloudwatch describe-alarms --alarm-name-prefix rehab-day19 --query 'MetricAlarms[].AlarmName' --output text
aws sns list-topics --query "Topics[?contains(TopicArn, 'rehab-day19')].TopicArn" --output text
```