動作検証用にVPC、EC2、ALBを作成する。

※VPCのモジュールはDay8の modules/vpc を流用。EC2はDay8の modules/ec2 を複製して拡張している。  
※セキュリティグループは、ec2 モジュールがインスタンス1台ごとにSGを作る仕様のため、2台分（AZごとに1つ）作成される。同じ役割のインスタンスには、本来は共通のSGを使う設計が望ましい。

# 環境構築

```bash
cd day16-alb/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名と allowed_ingress_cidrs を編集
curl -s https://checkip.amazonaws.com          # この値に /32 を付けて allowed_ingress_cidrs に書く
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
```

# 動作検証

環境構築の `apply` から、2〜3分待ってから実施すること（EC2 の起動と最初のヘルスチェックに時間がかかるため）。

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `show_health` → `req /` → `describe-target-groups` でヘルスチェック設定、`describe-listeners` で Listener、`describe-rules` で Rule を確認 | `show_health` で2台とも `healthy`。`req /` の6回の応答に、2台分の `instance=` と `az=` が現れる（分散の仕方は観察する）。ヘルスチェックは、`/health`、間隔15秒、タイムアウト5秒、正常2回、異常2回、matcher `200`。Listener は `80 HTTP forward`。Rule は、`10 /blocked* fixed-response` と、`default` の `forward` |
| 2 | **(a)** EC2 の SG と ALB の SG のルールを `describe-security-group-rules` で確認<br>**(b)** EC2 の Public IP に直接 `curl -m 5`。続けて `req /` を実行 | **(a)** EC2 の SG は、80番の受信が ALB の SG ID を参照し、送信は 443 のみ。ALB の SG は、80番の受信が自分の CIDR で、送信は `terraform output instance_security_group_ids` に表示された2つの SG ID 宛の 80番。<br>**(b)** 直接アクセスはタイムアウトし、`exit=28`（EC2 の SG が ALB の SG 以外を許可しないため）。ALB 経由は応答する |
| 3 | **(a)** tfvars に `health_check_path = "/nonexistent"` を書き、`plan` → `apply`。2分後に `show_health` とヘルスチェックのパスを確認<br>**(b)** `req /`<br>**(c)** tfvars の `health_check_path` の行を削除し、`plan` → `apply`。2分後に `show_health` | **(a)** `plan` は Target Group の in-place 更新で、作り直しにならない。2台とも `unhealthy`。Reason は `Target.ResponseCodeMismatch` の想定（観察して確認する）。ヘルスチェックのパスが `/nonexistent` になる。<br>**(b)** 全ターゲットが異常でも、ALB は全ターゲットへ転送する想定（公式の記載。実機で観察する）。応答の有無を確認する。<br>**(c)** 2台とも `healthy` に戻り、パスが `/health` に戻る |
| 4 | **(a)** SSM に登録済みか確認し、`send-command` で1台の `rehab-web` を停止<br>**(b)** 1分後に `show_health` → `req /`<br>**(c)** `send-command` で `rehab-web` を起動し、1分後に `show_health` | **(a)** コマンドの Status が `Success`。<br>**(b)** 停止した1台が `unhealthy`、Reason は `Target.FailedHealthChecks` の想定。もう1台は `healthy`。`req /` の6回の応答が、すべて `healthy` な側の `instance=` になる。<br>**(c)** 2台とも `healthy` に戻る |
| 5 | **(a)** `/blocked` と `/` に `curl -si` し、ステータス行と `Server` ヘッダを確認<br>**(b)** tfvars に `fixed_response_rules`（status_code `503`）を書き、`plan` → `apply`。`/blocked` を確認<br>**(c)** tfvars の `path_patterns` を `["/other*"]` に変更し、`plan` → `apply`。`/blocked` と `/other` を確認<br>確認後は tfvars の `fixed_response_rules` を削除し、`apply` する | **(a)** `/blocked` は `403` で、`Server` は `awselb/2.0` の想定。`/` は `200` で、`Server` は `SimpleHTTP` の想定（観察して確認する）。<br>**(b)** `plan` は Listener Rule の in-place 更新。`/blocked` が `503` になる。<br>**(c)** `/blocked` は ALB のルールに一致せず、ターゲットが `404` を返す（`Server` は `SimpleHTTP`）。`/other` は ALB が `503` を返す。削除後は `/blocked` が `403` に戻る |

```bash
# 準備（セッションを切った場合は再実行する）
cd day16-alb/environments/dev
ALB_DNS=$(terraform output -raw alb_dns_name)
ALB_SG=$(terraform output -raw alb_security_group_id)
TG_ARN=$(terraform output -raw target_group_arn)
LISTENER_ARN=$(terraform output -raw listener_arn)
TARGET_ID=$(aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query 'TargetHealthDescriptions[0].Target.Id' --output text)
show_health() { aws elbv2 describe-target-health --target-group-arn "$TG_ARN" --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason,TargetHealth.Description]' --output table; }
req() { for i in 1 2 3 4 5 6; do curl -s -m 5 "http://$ALB_DNS$1"; echo; done; }
```

```bash
# #1検証
show_health
req /
aws elbv2 describe-target-groups --target-group-arns "$TG_ARN" --query 'TargetGroups[0].[HealthCheckPath,HealthCheckIntervalSeconds,HealthCheckTimeoutSeconds,HealthyThresholdCount,UnhealthyThresholdCount,Matcher.HttpCode]' --output text
aws elbv2 describe-listeners --listener-arns "$LISTENER_ARN" --query 'Listeners[0].[Port,Protocol,DefaultActions[0].Type]' --output text
aws elbv2 describe-rules --listener-arn "$LISTENER_ARN" --query 'Rules[].[Priority,Conditions[0].PathPatternConfig.Values[0],Actions[0].Type]' --output text
```

```bash
# #2検証
# (a)
EC2_SG=$(aws ec2 describe-instances --instance-ids "$TARGET_ID" --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)
echo "ALB_SG=$ALB_SG EC2_SG=$EC2_SG"
terraform output instance_security_group_ids
aws ec2 describe-security-group-rules --filters Name=group-id,Values="$EC2_SG" --query 'SecurityGroupRules[].[IsEgress,IpProtocol,FromPort,ReferencedGroupInfo.GroupId,CidrIpv4]' --output text
aws ec2 describe-security-group-rules --filters Name=group-id,Values="$ALB_SG" --query 'SecurityGroupRules[].[IsEgress,IpProtocol,FromPort,ReferencedGroupInfo.GroupId,CidrIpv4]' --output text
# (b)
TARGET_IP=$(aws ec2 describe-instances --instance-ids "$TARGET_ID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
curl -s -m 5 "http://$TARGET_IP/"; echo "exit=$?"
req /
```

```bash
# #3検証
# (a) tfvars に health_check_path = "/nonexistent" を書いたあとに実行する
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
# 2分後に実行する
sleep 120; show_health
aws elbv2 describe-target-groups --target-group-arns "$TG_ARN" --query 'TargetGroups[0].HealthCheckPath' --output text
# (b)
req /
# (c) tfvars の health_check_path の行を削除したあとに実行する
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
# 2分後に実行する
sleep 120; show_health
aws elbv2 describe-target-groups --target-group-arns "$TG_ARN" --query 'TargetGroups[0].HealthCheckPath' --output text
```

```bash
# #4検証
aws ssm describe-instance-information --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output text   # TARGET_ID が Online であること
# (a)
CMD_ID=$(aws ssm send-command --instance-ids "$TARGET_ID" --document-name AWS-RunShellScript --parameters 'commands=["systemctl stop rehab-web"]' --query Command.CommandId --output text)
aws ssm wait command-executed --command-id "$CMD_ID" --instance-id "$TARGET_ID"
aws ssm get-command-invocation --command-id "$CMD_ID" --instance-id "$TARGET_ID" --query Status --output text
# (b) 1分後に実行する
sleep 60; show_health
req /
# (c)
CMD_ID=$(aws ssm send-command --instance-ids "$TARGET_ID" --document-name AWS-RunShellScript --parameters 'commands=["systemctl start rehab-web"]' --query Command.CommandId --output text)
aws ssm wait command-executed --command-id "$CMD_ID" --instance-id "$TARGET_ID"
# 1分後に実行する
sleep 60; show_health
```

```bash
# #5検証
# (a)
curl -si -m 5 "http://$ALB_DNS/blocked" | grep -iE '^(HTTP|server)'
curl -si -m 5 "http://$ALB_DNS/" | grep -iE '^(HTTP|server)'
# (b) tfvars に次を追記したあとに実行する
#   fixed_response_rules = {
#     blocked = { priority = 10, path_patterns = ["/blocked*"], status_code = "503", message_body = "maintenance" }
#   }
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
curl -si -m 5 "http://$ALB_DNS/blocked" | grep -iE '^(HTTP|server)'
# (c) tfvars の path_patterns を ["/other*"] に変えたあとに実行する
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
curl -si -m 5 "http://$ALB_DNS/blocked" | grep -iE '^(HTTP|server)'
curl -si -m 5 "http://$ALB_DNS/other" | grep -iE '^(HTTP|server)'
# 確認後に実行する（tfvars の fixed_response_rules を削除したあと）
terraform plan -out=day16.tfplan
terraform apply day16.tfplan
curl -si -m 5 "http://$ALB_DNS/blocked" | grep -iE '^(HTTP|server)'
```

# 環境削除

```bash
terraform plan -destroy
terraform destroy
terraform state list   # 空であること

# 残存確認（すべて空であること。ALB の ENI は、数分遅れて消える場合がある）
aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'rehab-day16')].LoadBalancerArn" --output text
aws elbv2 describe-target-groups --query "TargetGroups[?starts_with(TargetGroupName, 'rehab-day16')].TargetGroupArn" --output text
aws ec2 describe-instances --filters Name=tag:Day,Values=day16 Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
aws ec2 describe-network-interfaces --filters Name=status,Values=available --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-network-interfaces --filters "Name=description,Values=ELB app/rehab-day16-*" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws ec2 describe-security-groups --filters Name=tag:Day,Values=day16 --query 'SecurityGroups[].GroupId' --output text
aws ec2 describe-vpcs --filters Name=tag:Day,Values=day16 --query 'Vpcs[].VpcId' --output text
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day16')].RoleName" --output text
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day16')].InstanceProfileName" --output text
```