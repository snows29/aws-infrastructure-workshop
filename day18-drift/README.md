動作検証用にVPC、S3、Security Group、IAM Policyを作成する。

※VPCのモジュールはday17の modules/vpc、S3はday07の modules/s3-bucket を流用。

# 環境構築

```bash
cd day18-drift/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day18.tfplan
terraform apply day18.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `terraform plan -detailed-exitcode` → `terraform state list` → `show_sg` → `tls_deny_count` → `show_policy` → `show_routes` | `plan` は `No changes` で、`exit=0`。`state list` に、VPC 関連、SG とルール2本、S3 バケット関連、IAM Policy が含まれる。`show_sg` は 443 と 80 の2本で、どちらも `10.0.0.0/16`。`tls_deny_count` は `1`。`show_policy` は `s3:GetObject s3:ListBucket`。`show_routes` は `10.0.0.0/16 local` と `0.0.0.0/0 <IGWのID>` |
| 2 | **(a)** `modify-security-group-rules` で 443 のルールの CIDR を `0.0.0.0/0` に変更。`show_sg` → `plan -detailed-exitcode`<br>**(b)** `apply`（Terraform 側を正として復旧）。`show_sg` → `plan -detailed-exitcode`<br>**(c)** `authorize-security-group-ingress` で 8080 のルールを手動追加。`show_sg` → `plan -detailed-exitcode`。確認後は `revoke-security-group-ingress` で削除し、`show_sg` | **(a)** `show_sg` で 443 が `0.0.0.0/0`。`plan` の冒頭に、`Objects have changed outside of Terraform` として実リソースの変更が表示され、443 のルールの `cidr_ipv4` を `10.0.0.0/16` に戻す in-place 更新が提案される想定（作り直しになる場合は観察して確認する）。80 のルールは差分なし。`exit=2`。<br>**(b)** `show_sg` で 443 が `10.0.0.0/16` に戻り、`plan` は `exit=0`。<br>**(c)** `show_sg` に 8080 が加わり3本になる。`plan` は差分なしで `exit=0`（ルールを別リソースで管理しているため、手動追加は検知できない想定。観察して確認する）。削除後は2本に戻る |
| 3 | **(a)** `/tmp` に JSON を作成し、`put-bucket-policy` で Bucket Policy を、TLS 強制の Deny を含まない内容に上書き。`tls_deny_count` → `plan -detailed-exitcode`<br>**(b)** `apply`（Terraform 側を正として復旧）。`tls_deny_count` → `plan -detailed-exitcode` | **(a)** `tls_deny_count` が `0`。`plan` は `aws_s3_bucket_policy` の in-place 更新（ポリシーを元の内容に戻す）で、`exit=2`。<br>**(b)** `tls_deny_count` が `1` に戻り、`plan` は `exit=0` |
| 4 | **(a)** `/tmp` に JSON を作成し、`create-policy-version --set-as-default` で、アクションに `s3:GetObjectVersion` を追加した版を作成。`show_policy` → `plan -detailed-exitcode`<br>**(b)** tfvars に `iam_policy_actions = ["s3:GetObject", "s3:ListBucket", "s3:GetObjectVersion"]` を書き（手動変更を正とする）、`plan -detailed-exitcode`<br>**(c)** tfvars の `iam_policy_actions` の行を削除し（Terraform 側を正とする）、`plan` → `apply`。`show_policy` → `list-policy-versions` → `plan -detailed-exitcode` | **(a)** `show_policy` が3つのアクションになる。`plan` は `aws_iam_policy` の in-place 更新で、`GetObjectVersion` を除く内容への変更が提案される。`exit=2`。<br>**(b)** `plan` は `No changes` で、`exit=0`（コードを実リソースに合わせれば、`apply` は不要）。<br>**(c)** `plan` は、`GetObjectVersion` を除く in-place 更新。`apply` 後、`show_policy` が2つのアクションに戻り、`plan` は `exit=0`。`list-policy-versions` で、`apply` のたびにバージョンが増えていることを観察する（既定のバージョンは最新1つ） |
| 5 | **(a)** `delete-route` で、Public Route Table のデフォルトルート（`0.0.0.0/0`）を削除。`show_routes` → `plan -detailed-exitcode`<br>**(b)** `apply`（Terraform 側を正として復旧）。`show_routes` → `plan -detailed-exitcode`<br>**(c)** `create-route` で、`10.99.0.0/16` を IGW 宛に手動追加。`show_routes` → `plan -detailed-exitcode`。確認後は `delete-route` で削除し、`show_routes` | **(a)** `show_routes` は `local` のみ。`plan` は、デフォルトルートの `aws_route` を作成する（`+`）差分を示し、`exit=2`。<br>**(b)** `show_routes` にデフォルトルートが戻り、`plan` は `exit=0`。<br>**(c)** `show_routes` に `10.99.0.0/16` が加わる。`plan` は差分なしで `exit=0`（ルートを別リソースで管理しているため、手動追加は検知できない想定。観察して確認する）。削除後は元に戻る |
| 6 | **(a)** #2(a) と同じ手動変更を行い、`plan -refresh-only -detailed-exitcode` で、変更を確認<br>**(b)** `state show` で State の値を確認 → `plan -refresh-only` → `apply`（State のみ更新）→ `state show` で State の値を再確認<br>**(c)** 通常の `plan -detailed-exitcode` → `apply`。`state show` と `show_sg` で確認 | **(a)** `Objects have changed outside of Terraform` として、443 のルールの `cidr_ipv4` の変更が表示される。コードの変更は提案されず、State の更新のみ提案される想定。`exit=2`。<br>**(b)** `apply` 前の State は `10.0.0.0/16`（旧値）。`apply` 後の State は `0.0.0.0/0` で、実リソースは変更されない（`show_sg` は `0.0.0.0/0` のまま）。<br>**(c)** コード（`10.0.0.0/16`）と State（`0.0.0.0/0`）が異なるため、`plan` は in-place 更新（戻す変更）を提案し、`exit=2`。`apply` 後、State と `show_sg` の両方が `10.0.0.0/16` になる（State の更新だけでは、コードと一致しないことを確認する） |

```bash
# 準備ブロック（セッションを切ったら再実行）
cd day18-drift/environments/dev
SG_ID=$(terraform output -raw security_group_id)
BUCKET=$(terraform output -raw bucket_id)
POLICY_ARN=$(terraform output -raw policy_arn)
IGW_ID=$(terraform output -raw internet_gateway_id)
PUB_RT=$(terraform output -raw public_route_table_id)
show_sg() { aws ec2 describe-security-group-rules --filters Name=group-id,Values="$SG_ID" --query 'SecurityGroupRules[?!IsEgress].[SecurityGroupRuleId,FromPort,ToPort,CidrIpv4]' --output text; }
tls_deny_count() { aws s3api get-bucket-policy --bucket "$BUCKET" --query Policy --output text | grep -c DenyInsecureTransport; }
show_policy() { aws iam get-policy-version --policy-arn "$POLICY_ARN" --version-id "$(aws iam get-policy --policy-arn "$POLICY_ARN" --query Policy.DefaultVersionId --output text)" --query 'PolicyVersion.Document.Statement[0].Action' --output text; }
show_routes() { aws ec2 describe-route-tables --route-table-ids "$PUB_RT" --query 'RouteTables[0].Routes[].[DestinationCidrBlock,GatewayId]' --output text; }
```

```bash
# #1検証
terraform plan -detailed-exitcode; echo "exit=$?"
terraform state list
show_sg
tls_deny_count
show_policy
show_routes
```

```bash
# #2検証
# (a)
RULE_ID=$(aws ec2 describe-security-group-rules --filters Name=group-id,Values="$SG_ID" --query 'SecurityGroupRules[?!IsEgress && FromPort==`443`].SecurityGroupRuleId' --output text)
aws ec2 modify-security-group-rules --group-id "$SG_ID" --security-group-rules "SecurityGroupRuleId=$RULE_ID,SecurityGroupRule={IpProtocol=tcp,FromPort=443,ToPort=443,CidrIpv4=0.0.0.0/0,Description=https-from-vpc}"
show_sg
terraform plan -detailed-exitcode -out=day18.tfplan; echo "exit=$?"
# (b)
terraform apply day18.tfplan
show_sg
terraform plan -detailed-exitcode; echo "exit=$?"
# (c)
aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 8080 --cidr 0.0.0.0/0
show_sg
terraform plan -detailed-exitcode; echo "exit=$?"
# 確認後に実行する
aws ec2 revoke-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 8080 --cidr 0.0.0.0/0
show_sg
```

```bash
# #3検証
# (a)
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
cat > /tmp/day18-bucket-policy.json <<EOF
{"Version":"2012-10-17","Statement":[{"Sid":"ManualAllow","Effect":"Allow","Principal":{"AWS":"arn:aws:iam::${ACCOUNT_ID}:root"},"Action":"s3:GetObject","Resource":"arn:aws:s3:::${BUCKET}/*"}]}
EOF
aws s3api put-bucket-policy --bucket "$BUCKET" --policy file:///tmp/day18-bucket-policy.json
tls_deny_count
terraform plan -detailed-exitcode -out=day18.tfplan; echo "exit=$?"
# (b)
terraform apply day18.tfplan
tls_deny_count
terraform plan -detailed-exitcode; echo "exit=$?"
```

```bash
# #4検証
# (a)
cat > /tmp/day18-policy-v2.json <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:GetObject","s3:ListBucket","s3:GetObjectVersion"],"Resource":["arn:aws:s3:::${BUCKET}","arn:aws:s3:::${BUCKET}/*"]}]}
EOF
aws iam create-policy-version --policy-arn "$POLICY_ARN" --policy-document file:///tmp/day18-policy-v2.json --set-as-default
show_policy
terraform plan -detailed-exitcode; echo "exit=$?"
# (b) tfvars に iam_policy_actions = ["s3:GetObject", "s3:ListBucket", "s3:GetObjectVersion"] を書いたあとに実行する
terraform plan -detailed-exitcode; echo "exit=$?"
# (c) tfvars の iam_policy_actions の行を削除したあとに実行する
terraform plan -detailed-exitcode -out=day18.tfplan; echo "exit=$?"
terraform apply day18.tfplan
show_policy
aws iam list-policy-versions --policy-arn "$POLICY_ARN" --query 'Versions[].[VersionId,IsDefaultVersion]' --output text
terraform plan -detailed-exitcode; echo "exit=$?"
```

```bash
# #5検証
# (a)
aws ec2 delete-route --route-table-id "$PUB_RT" --destination-cidr-block 0.0.0.0/0
show_routes
terraform plan -detailed-exitcode -out=day18.tfplan; echo "exit=$?"
# (b)
terraform apply day18.tfplan
show_routes
terraform plan -detailed-exitcode; echo "exit=$?"
# (c)
aws ec2 create-route --route-table-id "$PUB_RT" --destination-cidr-block 10.99.0.0/16 --gateway-id "$IGW_ID"
show_routes
terraform plan -detailed-exitcode; echo "exit=$?"
# 確認後に実行する
aws ec2 delete-route --route-table-id "$PUB_RT" --destination-cidr-block 10.99.0.0/16
show_routes
```

```bash
# #6検証
# (a)
RULE_ID=$(aws ec2 describe-security-group-rules --filters Name=group-id,Values="$SG_ID" --query 'SecurityGroupRules[?!IsEgress && FromPort==`443`].SecurityGroupRuleId' --output text)
aws ec2 modify-security-group-rules --group-id "$SG_ID" --security-group-rules "SecurityGroupRuleId=$RULE_ID,SecurityGroupRule={IpProtocol=tcp,FromPort=443,ToPort=443,CidrIpv4=0.0.0.0/0,Description=https-from-vpc}"
terraform plan -refresh-only -detailed-exitcode; echo "exit=$?"
# (b)
terraform state show 'module.web_sg.aws_vpc_security_group_ingress_rule.this["https"]' | grep cidr_ipv4
terraform plan -refresh-only -out=day18.tfplan
terraform apply day18.tfplan
terraform state show 'module.web_sg.aws_vpc_security_group_ingress_rule.this["https"]' | grep cidr_ipv4
show_sg
# (c)
terraform plan -detailed-exitcode -out=day18.tfplan; echo "exit=$?"
terraform apply day18.tfplan
terraform state show 'module.web_sg.aws_vpc_security_group_ingress_rule.this["https"]' | grep cidr_ipv4
show_sg
```

# 環境削除

```bash
terraform plan -destroy
terraform destroy
terraform state list   # 空であること
rm -f /tmp/day18-bucket-policy.json /tmp/day18-policy-v2.json
# 残存確認（すべて空であること）
aws ec2 describe-vpcs --filters Name=tag:Day,Values=day18 --query 'Vpcs[].VpcId' --output text
aws ec2 describe-subnets --filters Name=tag:Day,Values=day18 --query 'Subnets[].SubnetId' --output text
aws ec2 describe-internet-gateways --filters Name=tag:Day,Values=day18 --query 'InternetGateways[].InternetGatewayId' --output text
aws ec2 describe-route-tables --filters Name=tag:Day,Values=day18 --query 'RouteTables[].RouteTableId' --output text
aws ec2 describe-security-groups --filters Name=tag:Day,Values=day18 --query 'SecurityGroups[].GroupId' --output text
aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab-day18')].Name" --output text
aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName, 'rehab-day18')].PolicyName" --output text
```