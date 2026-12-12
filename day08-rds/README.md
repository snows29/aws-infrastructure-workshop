動作検証用にVPC、EC2、RDSを作成する。

※VPCとEC2のモジュールはDay5の modules/vpc, modules/ec2 を流用

# 環境構築

```bash
cd day08-rds/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day08.tfplan
terraform apply day08.tfplan
```

# 動作検証

ターミナルを2つ使う。ターミナルAはローカル（`environments/dev`）で、Terraform と AWS CLI を実行する。ターミナルBは SSM セッションで、`psql` を実行する。セッションを切ると、セッション内の変数（`DB_HOST`、`SECRET_ARN`、`PGPASSWORD` など）は消えるため、再接続したら「セッション内の準備」を再実行すること。

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `Engine` が `postgres`、`MultiAZ` が `false`、`PubliclyAccessible` が `false`、`StorageEncrypted` が `true`、`BackupRetentionPeriod` が `0`。DB Subnet Group が2つのAZのPrivate Subnetで構成されている。Private Route Table に `local` のみで、`0.0.0.0/0` がない。`MasterUserSecret` にシークレットのARNがある。 |
| 2 | ローカル（DevContainer）で、下記の「ローカルからの確認」を実行 | RDSのエンドポイントは、VPC外からでも、Private Subnetのプライベートアドレス（`10.0.10.x` または `10.0.11.x`）に解決される想定。ただし、ローカルからの5432への接続は、タイムアウトする想定（名前解決できることと、到達できることは別である） |
| 3 | `describe-instance-information` で `Online` を確認し、`start-session` で接続。セッション内で、クライアントをインストール（初回のみ）し、「セッション内の準備」を実行してから、下記の「EC2からの接続確認」を実行 | EC2からの名前解決は、プライベートアドレスになる。TCPの接続が `open` になる。シークレットから取得したパスワードで、`psql` が接続できる。`select version();` に PostgreSQL のバージョンが出る。`\conninfo` に、SSL接続になっているかが出る（観察する）。EC2のIAMロールにS3やDBの権限はなく、読めるのは、そのシークレットのみ |
| 4 | **(a)** tfvars に `enable_rds_ingress = false` を書いて `plan` → `apply`。セッション内で、TCP確認を再実行。ローカルで、両方のSecurity Groupのルールを確認<br>**(b)** (a)を戻して `apply`。続けて、tfvars に `enable_ec2_egress = false` を書いて `plan` → `apply`。セッション内で、TCP確認を再実行。ローカルで、両方のSecurity Groupのルールを確認<br>確認後は tfvars を戻して `apply` | **(a)** `plan` は、RDS側の Security Group Rule の削除のみ。TCP確認はタイムアウトする想定。RDS側の `IpPermissions` が空になる。名前解決は成功しており、その上でTCPが通らないため、原因はSecurity Group（または経路）と切り分けられる。<br>**(b)** `plan` は、EC2側の egress ルールの削除のみ。TCP確認はタイムアウトする想定。EC2側の `IpPermissionsEgress` は443のみになる。RDS側のルールは残っているため、原因の箇所が(a)と異なる。症状（タイムアウト）は同じで、確認する場所が2つあると分かる |
| 5 | セッション内で、下記の「認証・DB名の確認」を実行 | 誤ったパスワードでは `password authentication failed` になる想定。存在しないDB名では `database "…" does not exist` になる想定。存在しないユーザーでも、`password authentication failed` になる想定（ユーザーの有無は、エラーから分からない）。いずれも、TCP接続は成功した上でのエラーであり、#4のタイムアウトとは、切り分けの層が異なる |
| 6 | **(a)** tfvars の `db_parameters` の `log_min_duration_statement` を `500` に変えて `plan` → `apply`。`describe-db-instances` で適用状態を確認し、セッション内で `show log_min_duration_statement;`<br>**(b)** `db_parameters` に `max_connections = 50`（`pending-reboot`）を追加して `plan` → `apply`。適用状態を確認し、セッション内で `show max_connections;`。`reboot-db-instance` → `wait db-instance-available` 後、再度 `show max_connections;`<br>確認後は tfvars を戻して `apply` | **(a)** `plan` はパラメータグループの in-place 更新のみ。再起動なしで、`500` が反映される想定。<br>**(b)** `plan` はパラメータグループの in-place 更新のみ。`ParameterApplyStatus` が `pending-reboot` になる想定。再起動前は `show max_connections;` が変わらず、再起動後に `50` になる想定。動的パラメータと静的パラメータで、反映のタイミングが異なる |
| 7 | セッション内で、5秒ごとに `select 1` を実行するループを動かしたまま、tfvars に `db_instance_class = "db.t4g.small"` を書いて `plan` → `apply`。`describe-db-instances` でステータスを確認 | `plan` は in-place 更新（作り直しではない）。ステータスが `modifying` になり、数分間、ループの接続が失敗する想定（その時間帯を観察する）。エンドポイントのホスト名は変わらない。インスタンスクラスの変更は、パラメータ変更と異なり、接続が切れる時間が長い。確認後は、元に戻さず、Destroyに進んでもよい |
| 8 | `plan -destroy` → `destroy`（数分かかる）。続けて、`terraform state list`、EC2、VPC、IAMロール、RDS、スナップショット、Subnet Group、パラメータグループ、シークレット、ENI、EBS、EIPの残存を確認 | `terraform state list` が空。EC2インスタンス（terminated を除く）、VPC、IAMロール、DBインスタンス、Subnet Group、パラメータグループが残っていない。`--snapshot-type manual` のスナップショットがない（`skip_final_snapshot = true` のため）。RDS管理のシークレットが、DBインスタンスと一緒に削除されている想定。`status=available` のENIとEBSがない。EIPがない |

```bash
# #1検証（ターミナルA）
# 構成確認（environments/dev で実行）
INSTANCE_ID=$(terraform output -raw instance_id)
DB_ID=$(terraform output -raw db_instance_id)
DB_HOST=$(terraform output -raw db_instance_address)
RT_ID=$(terraform output -raw private_route_table_id)
RDS_SG=$(terraform output -raw rds_security_group_id)
EC2_SG=$(terraform output -raw ec2_security_group_id)
SECRET_ARN=$(terraform output -raw master_user_secret_arn)

aws rds describe-db-instances --db-instance-identifier "${DB_ID}" \
  --query 'DBInstances[].[DBInstanceStatus,Engine,EngineVersion,DBInstanceClass,MultiAZ,PubliclyAccessible,StorageEncrypted,StorageType,AllocatedStorage,BackupRetentionPeriod]' --output table
aws rds describe-db-instances --db-instance-identifier "${DB_ID}" \
  --query 'DBInstances[].{Subnets:DBSubnetGroup.Subnets[].[SubnetIdentifier,SubnetAvailabilityZone.Name],SG:VpcSecurityGroups[].VpcSecurityGroupId,PG:DBParameterGroups[].[DBParameterGroupName,ParameterApplyStatus],Secret:MasterUserSecret.SecretArn}'
aws ec2 describe-route-tables --route-table-ids "${RT_ID}" \
  --query 'RouteTables[].Routes[].[DestinationCidrBlock,GatewayId]' --output table
```

```bash
# #2検証（ターミナルA）
# ローカルからの確認（environments/dev で実行）
getent hosts "${DB_HOST}"
timeout 5 bash -c "</dev/tcp/${DB_HOST}/5432" && echo open || echo "timeout or refused"
```

```bash
# #3検証（ターミナルA）
aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=${INSTANCE_ID}" \
  --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output table
# セッション内に貼り付ける値を表示する
echo "${DB_HOST}"; echo "${SECRET_ARN}"
```

```bash
# #3検証（ターミナルB：ローカル。environments/dev で実行）
# インスタンスに接続する
aws ssm start-session --target "$(terraform output -raw instance_id)"
```

```bash
# #3検証（ターミナルB：セッション内で実行。初回のみ）
# PostgreSQLクライアントのパッケージ名を確認してからインストールする
sudo dnf search postgresql | grep -i client
sudo dnf install -y <確認したクライアントのパッケージ名>
```

```bash
# セッション内の準備（ターミナルB。セッションを切ったら、再接続後に再実行すること）
export AWS_DEFAULT_REGION=ap-northeast-1
export PGCONNECT_TIMEOUT=5
DB_HOST=<ターミナルAの DB_HOST の値>
SECRET_ARN=<ターミナルAの SECRET_ARN の値>
export PGPASSWORD=$(aws secretsmanager get-secret-value --secret-id "${SECRET_ARN}" \
  --query SecretString --output text | python3 -c 'import sys,json;print(json.load(sys.stdin)["password"])')
```

```bash
# #3検証（ターミナルB：セッション内で実行）
# EC2からの接続確認
getent hosts "${DB_HOST}"
timeout 5 bash -c "</dev/tcp/${DB_HOST}/5432" && echo open || echo "timeout or refused"
psql -h "${DB_HOST}" -U rehabadmin -d rehab -c 'select version();' -c '\conninfo'
```

```bash
# #4検証（ターミナルA）
# tfvars 変更後に実行する
terraform plan -out=day08.tfplan
terraform apply day08.tfplan

aws ec2 describe-security-groups --group-ids "${RDS_SG}" --query 'SecurityGroups[].IpPermissions'
aws ec2 describe-security-groups --group-ids "${EC2_SG}" --query 'SecurityGroups[].IpPermissionsEgress'
```

```bash
# #4検証（ターミナルB：セッション内で実行）
getent hosts "${DB_HOST}"
timeout 5 bash -c "</dev/tcp/${DB_HOST}/5432" && echo open || echo "timeout or refused"
```

```bash
# #5検証（ターミナルB：セッション内で実行）
# 認証・DB名の確認
PGPASSWORD=wrong psql -h "${DB_HOST}" -U rehabadmin -d rehab -c 'select 1;'
psql -h "${DB_HOST}" -U rehabadmin -d nodb -c 'select 1;'
psql -h "${DB_HOST}" -U nouser -d rehab -c 'select 1;'
```

```bash
# #6検証（ターミナルA）
# (a)(b) tfvars 変更後に実行する
terraform plan -out=day08.tfplan
terraform apply day08.tfplan
aws rds describe-db-instances --db-instance-identifier "${DB_ID}" \
  --query 'DBInstances[].DBParameterGroups[].[DBParameterGroupName,ParameterApplyStatus]' --output table

# (b) 再起動
aws rds reboot-db-instance --db-instance-identifier "${DB_ID}"
aws rds wait db-instance-available --db-instance-identifier "${DB_ID}"
```

```bash
# #6検証（ターミナルB：セッション内で実行）
# (a)の apply 後、(b)の apply 後（再起動前）、再起動後に、それぞれ実行する（再起動中は接続が切れる）
psql -h "${DB_HOST}" -U rehabadmin -d rehab -c 'show log_min_duration_statement;' -c 'show max_connections;'
```

```bash
# #7検証（ターミナルB：セッション内で実行）
# 5秒ごとに接続して、断の時間帯を観察する（Ctrl-Cで停止）
while true; do date +%T; psql -h "${DB_HOST}" -U rehabadmin -d rehab -Atc 'select 1' 2>&1 | head -1; sleep 5; done
```

```bash
# #7検証（ターミナルA）
terraform plan -out=day08.tfplan
terraform apply day08.tfplan
aws rds describe-db-instances --db-instance-identifier "${DB_ID}" \
  --query 'DBInstances[].[DBInstanceStatus,DBInstanceClass]' --output table
```

```bash
# #8検証（ターミナルA）
terraform plan -destroy
terraform destroy

# 残存確認
terraform state list
aws ec2 describe-instances \
  --filters "Name=tag:Day,Values=day08" "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
  --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-vpcs --filters "Name=tag:Day,Values=day08" --query 'Vpcs[].VpcId'
aws iam list-roles --query "Roles[?starts_with(RoleName,'rehab-day08')].RoleName"
aws rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier,'rehab-day08')].DBInstanceIdentifier"
aws rds describe-db-snapshots --snapshot-type manual \
  --query "DBSnapshots[?starts_with(DBInstanceIdentifier,'rehab-day08')].DBSnapshotIdentifier"
aws rds describe-db-subnet-groups --query "DBSubnetGroups[?starts_with(DBSubnetGroupName,'rehab-day08')].DBSubnetGroupName"
aws rds describe-db-parameter-groups --query "DBParameterGroups[?starts_with(DBParameterGroupName,'rehab-day08')].DBParameterGroupName"
aws secretsmanager list-secrets --query "SecretList[?contains(Name,'rds')].Name"
aws ec2 describe-network-interfaces --filters "Name=status,Values=available" \
  --query 'NetworkInterfaces[].NetworkInterfaceId'
aws ec2 describe-volumes --filters "Name=status,Values=available" --query 'Volumes[].VolumeId'
aws ec2 describe-addresses --query 'Addresses[].AllocationId'
```

- #3のクライアントのパッケージ名は、`dnf search` で確認した名前に置き換えること。
- #4と#6は、`apply` してもRDSの作り直しは発生しない。Security Groupの変更は、数秒で反映される。
- #6(b)の `reboot-db-instance` は、数分かかる。

# 環境削除

#8検証の手順で削除する。