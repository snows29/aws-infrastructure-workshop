動作検証用にEC2, VPC, VPC Endpointを作成する

※VPCとEC2のモジュールはDay4の modules/vpc, modules/ec2 を流用

# 環境構築

```bash
cd day05-vpc-endpoint/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day05.tfplan
terraform apply day05.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「経路確認」を実行 | Private Route Tableに `local` と、S3のプレフィックスリスト → `vpce-…` のルートがあり、`0.0.0.0/0` がない。EC2に Public IP がない。Gateway 1つ、Interface 3つが `available` |
| 2 | `describe-instance-information` で `Online` を確認し、`start-session` で接続。セッション内で下記の「DNS・疎通確認」を実行 | `ssm.…` は VPC内のプライベートIPに解決される。`sts.…` と `s3.…` は Public IP に解決される（S3はGateway Endpointで、DNSは変わらず、経路だけがRoute Tableで切り替わる）。`curl` と `sts get-caller-identity` はタイムアウトする（インターネット経路もSTS用Endpointもないため） |
| 3 | セッション内で `sudo dnf -y --setopt=timeout=10 --setopt=retries=1 makecache --refresh` | Gateway Endpoint経由でリポジトリのメタデータを取得できる想定（AL2023のリポジトリはS3上にある）。実機の結果で確認する。`--refresh` はキャッシュを使わず、必ず通信させるために付けている |
| 4 | tfvarsに `s3_endpoint_policy_mode = "al2023_repo_only"` を書いて `apply` し、#3を再実行。次に `"deny_all"` にして `apply` し、#3を再実行 | 前者は取得できる想定。後者は403などで失敗する想定（反映に時間がかかる場合は、少し待って再実行）。EC2のRoleにS3権限がないのに取得できていた点から、このアクセスはIAMではなくEndpoint Policyの制御下にある想定。原因は `describe-vpc-endpoints` の `PolicyDocument` で特定できる。確認後は `"full"` に戻して `apply` |
| 5 | tfvarsに `enable_s3_gateway = false` を書いて `apply`。Route Tableを確認して、#3を再実行 | Private Route Tableから、S3のプレフィックスリストのルートが消える。#3は、`deny_all` のときの403ではなく、接続のタイムアウトで失敗する想定（Endpoint Policyで拒否されるのと、経路自体が無いのとの違い）。確認後は `true` に戻して `apply` |
| 6 | **(a) 変更前の確認**: `start-session` で接続し、**セッションを切らずに開いたまま**にして `getent hosts ssm.ap-northeast-1.amazonaws.com`。値を記録する<br>**(b) 変更**: 別ターミナルで tfvars に `endpoint_private_dns_enabled = false` を書き、`apply`。`describe-vpc-endpoints` で確認<br>**(c) 変更後の観察**: (a)のセッションが生きていれば、そのセッションで `getent hosts ssm.…` を再実行。切断されていれば、新規の `start-session` を試す<br>**(d) 再作成**: `apply -replace=module.ec2.aws_instance.this`。数分後に `describe-instance-information`（セッション不要）<br>**(e) 復旧**: tfvars を `true` に戻して `apply`。`Online` になったら `start-session` で接続し、`getent hosts ssm.…` を再実行 | **(a)** VPC内のプライベートIPに解決される。<br>**(b)** 3つのInterface Endpointの `PrivateDnsEnabled` が `false` になる。<br>**(c)** 既存セッションがその後も維持されるか、`getent` が Public IP を返すか（DNSキャッシュで変更前の値が残る可能性もある）、新規接続ができるかは、観察する。切断・失敗した場合は、その事実を記録する。<br>**(d)** 再作成したインスタンスは、インターネット経路がないので `Online` にならない想定。<br>**(e)** 再作成したインスタンスが `Online` になり、`getent` がプライベートIPを返す。`Online` になるまでの時間は観察する |
| 7 | `modules/vpc-endpoints/main.tf` の `aws_vpc_security_group_ingress_rule.https` をコメントアウトして `apply`。続いて `apply -replace=module.ec2.aws_instance.this` を実行して、`describe-instance-information` を確認 | Interface Endpoint側のSecurity Groupが443を受けないため、再作成したインスタンスは `Online` にならない想定。切り分けは、`describe-security-groups` でEndpoint用SGの `IpPermissions` が空であることを確認し、EC2側SGのEgressと両方向を見る。確認後は元に戻して `apply` |

```bash
# #1検証
# 経路確認
RT_ID=$(terraform output -raw private_route_table_id)
INSTANCE_ID=$(terraform output -raw instance_id)

aws ec2 describe-route-tables --route-table-ids "${RT_ID}" \
  --query 'RouteTables[].Routes[].[DestinationCidrBlock,DestinationPrefixListId,GatewayId]' --output table
aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
  --query 'Reservations[].Instances[].PublicIpAddress'
aws ec2 describe-vpc-endpoints --filters "Name=tag:Day,Values=day05" \
  --query 'VpcEndpoints[].[VpcEndpointId,ServiceName,VpcEndpointType,PrivateDnsEnabled,State]' --output table
```

```bash
# #2検証（ローカル）
# SSM登録確認
aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=${INSTANCE_ID}" \
  --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output table
# インスタンスに接続
aws ssm start-session --target "${INSTANCE_ID}"
```

```bash
# #2検証（セッション内で実行）
# DNS・疎通確認（セッション内で実行）
getent hosts ssm.ap-northeast-1.amazonaws.com
getent hosts sts.ap-northeast-1.amazonaws.com
getent hosts s3.ap-northeast-1.amazonaws.com
curl -sS -m 5 https://example.com
aws sts get-caller-identity --cli-connect-timeout 5
```

```bash
# Endpoint Policy・SG確認（#4、#7用）
S3_VPCE=$(terraform output -raw s3_endpoint_id)
aws ec2 describe-vpc-endpoints --vpc-endpoint-ids "${S3_VPCE}" --query 'VpcEndpoints[].PolicyDocument'

VPCE_SG=$(terraform output -raw endpoint_security_group_id)
aws ec2 describe-security-groups --group-ids "${VPCE_SG}" --query 'SecurityGroups[].IpPermissions'
```

「DNS・疎通確認」の比較として、DevContainer側（セッション外）でも `getent hosts ssm.ap-northeast-1.amazonaws.com` を実行すると、Public IPが返る。Endpoint経由のプライベートIPとの違いが分かる。

#6と#7は `-replace` を使う。アドレスは `terraform state list | grep aws_instance` で確認してから実行すること。#7は、モジュールのコードを一時的に書き換える検証なので、確認後は必ず元に戻してから次に進むこと。

# 環境削除

```bash
terraform destroy
terraform state list    # 空であること

aws ec2 describe-vpc-endpoints --filters "Name=tag:Day,Values=day05" \
  --query "VpcEndpoints[?State!='deleted'].VpcEndpointId"
aws ec2 describe-instances \
  --filters "Name=tag:Day,Values=day05" "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
  --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-volumes --filters "Name=status,Values=available" --query 'Volumes[].VolumeId'
aws ec2 describe-network-interfaces --filters "Name=status,Values=available" --query 'NetworkInterfaces[].NetworkInterfaceId'
aws ec2 describe-security-groups --filters "Name=tag:Day,Values=day05" --query 'SecurityGroups[].GroupId'
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day05')].RoleName"
aws iam list-instance-profiles --query "InstanceProfiles[?starts_with(InstanceProfileName, 'rehab-day05')].InstanceProfileName"
aws ec2 describe-subnets --filters "Name=tag:Day,Values=day05" --query 'Subnets[].SubnetId'
aws ec2 describe-internet-gateways --filters "Name=tag:Day,Values=day05" --query 'InternetGateways[].InternetGatewayId'
aws ec2 describe-route-tables --filters "Name=tag:Day,Values=day05" --query 'RouteTables[].RouteTableId'
aws ec2 describe-vpcs --filters "Name=tag:Day,Values=day05" --query 'Vpcs[].VpcId'
```