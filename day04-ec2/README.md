動作検証用にEC2, VPCを作成する

※VPCモジュールはDay3の modules/vpc を流用

# 環境構築

```bash
cd day04-ec2/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day04.tfplan
terraform apply day04.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「SSM登録確認」を実行 | `PingStatus` が `Online` になる（登録まで少し時間がかかる。起動直後に空なら、時間を置いて再実行する） |
| 2 | `aws ssm start-session --target "${INSTANCE_ID}"` で接続し、`aws sts get-caller-identity` を実行 | SSHなしでシェルに入れる。`Arn` が `assumed-role/<role名>/<instance-id>` の形式になり、インスタンスがRoleの一時認証情報で動いていることが分かる |
| 3 | 下記の「IAM構成確認」と「SG確認」を実行 | Instance Profileにはロールが1つ入っている。Roleにはマネージドポリシー `AmazonSSMManagedInstanceCore` のみ。SGの `IpPermissions` は空、`IpPermissionsEgress` は443のみ。EC2に `KeyName` がない |
| 4 | `modules/ec2/main.tf` の `aws_iam_role_policy_attachment.ssm_core` と、`aws_instance.this` の `depends_on` をコメントアウトして `apply -replace=module.ec2.aws_instance.this`。数分待って #1 を再実行し、`start-session` も実行 | インスタンスは `running` で、EC2のステータスチェックも通るが、`describe-instance-information` に出てこず、`start-session` は `TargetNotConnected` で失敗する。`list-attached-role-policies` が空になることから、IAM権限不足が原因と特定できる。確認後は元に戻して `apply` |
| 5 | `modules/ec2/main.tf` の `aws_vpc_security_group_egress_rule.https` をコメントアウトして `apply`。#1と`start-session` を数分おきに観察。続いて `apply -replace=module.ec2.aws_instance.this` を実行して #1 を再確認 | **1段階目**: 既存の接続や登録状態が、アウトバウンド削除後にどう変わるか（継続するか、`ConnectionLost` になるか、その所要時間）を、観察する。**2段階目**: 再作成したインスタンスは、HTTPSで外に出られず `Online` にならない想定。原因の切り分けは `describe-security-groups` で `IpPermissionsEgress` が空であることを確認する。確認後は元に戻して `apply` |

```bash
# #1検証
# SSM登録確認
INSTANCE_ID=$(terraform output -raw instance_id)
aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=${INSTANCE_ID}" \
  --query 'InstanceInformationList[].[InstanceId,PingStatus,PlatformName]' --output table
```
```bash
# #3検証
INSTANCE_ID=$(terraform output -raw instance_id)
# IAM構成確認
ROLE_NAME=$(terraform output -raw role_name)
PROFILE_NAME=$(terraform output -raw instance_profile_name)
aws iam get-instance-profile --instance-profile-name "${PROFILE_NAME}" \
  --query 'InstanceProfile.Roles[].RoleName'
aws iam list-attached-role-policies --role-name "${ROLE_NAME}"
aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
  --query 'Reservations[].Instances[].[IamInstanceProfile.Arn,KeyName]'

# SG確認
SG_ID=$(terraform output -raw security_group_id)
aws ec2 describe-security-groups --group-ids "${SG_ID}" \
  --query 'SecurityGroups[].[IpPermissions,IpPermissionsEgress]'
```

#4と#5は、モジュールのコードを一時的に書き換える検証のため、確認後は必ず元に戻してから次に進むこと。

# 環境削除

```bash
terraform destroy
terraform state list    # 空であること

aws ec2 describe-instances \
  --filters "Name=tag:Day,Values=day04" "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
  --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-volumes --filters "Name=status,Values=available" --query 'Volumes[].VolumeId'
aws ec2 describe-network-interfaces --filters "Name=status,Values=available" --query 'NetworkInterfaces[].NetworkInterfaceId'
aws ec2 describe-addresses --query 'Addresses[].AllocationId'
aws ec2 describe-security-groups --filters "Name=tag:Day,Values=day04" --query 'SecurityGroups[].GroupId'
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day04')].RoleName"
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day04')].InstanceProfileName"
aws ec2 describe-vpcs --filters "Name=tag:Day,Values=day04" --query 'Vpcs[].VpcId'
```