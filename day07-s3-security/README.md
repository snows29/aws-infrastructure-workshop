動作検証用にS3、KMSを作成する。また、検証用の補助リソースとして、IAMロールを1つ作る。

※ `modules/s3-bucket` は Day 6 から複製して拡張している。Lifecycle は作成しない（`enable_lifecycle = false`）。Versioning と Public Access Block は Day 6 の既定値を引き継ぐ。

# 環境構築

```bash
cd day07-s3-security/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day07.tfplan
terraform apply day07.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | バケットの暗号化が `aws:kms`（KMSキーのARNが指定され、Bucket Keyが有効）。キーが `Enabled` で、ローテーションが有効、エイリアスが付いている。キーポリシーは、アカウントrootへの `kms:*` 許可のみで、ロールへの許可はない（IAMポリシーによる許可が有効になっている状態である）。バケットポリシーに `DenyInsecureTransport` がある |
| 2 | 管理者の認証情報で `s3 cp` し、`head-object` で暗号化の情報を確認。続けて `get-object` | `ServerSideEncryption` が `aws:kms`、`SSEKMSKeyId` がキーのARN、`BucketKeyEnabled` が `true`。取得もできる。暗号化は、アップロード時の指定がなくても、バケットのデフォルト暗号化で適用される |
| 3 | 下記の「ロールの認証情報の取得」を実行し、ロールで `s3 cp`（アップロード）、`s3 cp`（#2のオブジェクトを取得）、`s3 ls` を実行 | ロールのIAMポリシーに、S3とKMSの許可があるため、すべて成功する。キーポリシーにロールの記載はなく、KMSの利用はIAMポリシーの許可によって成立している |
| 4 | tfvars に `grant_kms_access = false` を書いて `plan` → `apply`。ロールで、#2のオブジェクトの取得とアップロード、`s3 ls` を実行（反映に数秒かかる場合は再実行）。確認後は tfvars を戻して `apply` | `plan` はロールのIAMポリシーの in-place 更新のみ。取得は `kms:Decrypt`、アップロードは `kms:GenerateDataKey` の不足で `AccessDenied` になる想定（エラーメッセージの内容を観察する）。S3の許可は残っているため、`s3 ls` は成功する。S3の権限だけでは、KMS暗号化オブジェクトにはアクセスできない |
| 5 | tfvars に `deny_test_role = true` を書いて `plan` → `apply`。ロールで、取得とアップロード、`s3 ls` を実行。管理者の認証情報でも、取得を実行する。確認後は tfvars を戻して `apply` | `plan` はバケットポリシーの in-place 更新のみ。ロールの取得とアップロードは、IAMポリシーで許可されていても、`AccessDenied` になる想定。エラーメッセージに、リソースベースポリシーの明示的な拒否が出るかを観察する。`s3 ls` は、Denyの対象外のため成功する想定。管理者は影響を受けない |
| 6 | 管理者の認証情報で、`--endpoint-url` に `http://` を指定して `get-object` を実行 | `DenyInsecureTransport` により、`AccessDenied` になる想定。HTTPSでの同じ操作は成功する（#2）。通信の暗号化（TLS）と、保存時の暗号化（SSE）は別であると確認する |
| 7 | **(a)** tfvars に `sse_algorithm = "AES256"` を書いて `plan` → `apply`。`get-bucket-encryption` で確認<br>**(b)** 新しいオブジェクトをアップロードし、新旧2つに `head-object`<br>**(c)** #2のオブジェクトを、`--sse AES256` で自分自身にコピーし、`head-object`<br>確認後は tfvars を戻して `apply` | **(a)** `plan` はバケット暗号化設定の in-place 更新のみ。KMSキー自体は残る。<br>**(b)** 新しいオブジェクトは `AES256`、既存のオブジェクトは `aws:kms` のまま。デフォルト暗号化の変更は、既存オブジェクトに遡及しない。<br>**(c)** 自分自身へのコピーが成功し、暗号化が `AES256` に変わるかを観察する（Versioning有効のため、新しいバージョンができる想定） |
| 8 | `plan -destroy` → `destroy`。続けて `terraform state list`、キー・エイリアス・バケット・ロールの残存を確認 | `terraform state list` が空。バケット、エイリアス、ロールは残っていない。KMSキーは、`KeyState` が `PendingDeletion` で、`DeletionDate` が7日後になる想定（即時には削除されない）。キーの削除待ちは、課金対象外であると、Day 20の残存確認につなげる |

```bash
# #1検証
# 構成確認（environments/dev で実行）
BUCKET=$(terraform output -raw bucket_id)
KEY_ID=$(terraform output -raw kms_key_id)
ROLE_ARN=$(terraform output -raw access_role_arn)

aws s3api get-bucket-encryption --bucket "${BUCKET}"
aws kms describe-key --key-id "${KEY_ID}" --query 'KeyMetadata.[KeyState,KeyManager]'
aws kms get-key-rotation-status --key-id "${KEY_ID}"
aws kms list-aliases --key-id "${KEY_ID}" --query 'Aliases[].AliasName'
aws kms get-key-policy --key-id "${KEY_ID}" --policy-name default --output text
aws s3api get-bucket-policy --bucket "${BUCKET}" --query Policy --output text
```

```bash
# #2検証
# 以降のコマンドは、#1で定義した変数を使う。ターミナルを開き直した場合は、#1の変数定義を再実行すること
echo "kms-test" > /tmp/enc-kms.txt
aws s3 cp /tmp/enc-kms.txt "s3://${BUCKET}/enc-kms.txt"
aws s3api head-object --bucket "${BUCKET}" --key enc-kms.txt \
  --query '[ServerSideEncryption,SSEKMSKeyId,BucketKeyEnabled]'
aws s3 cp "s3://${BUCKET}/enc-kms.txt" /tmp/out-admin.txt && cat /tmp/out-admin.txt
```

```bash
# ロールの認証情報の取得（#3〜#5で使う。有効期限は約1時間。切れたら再実行すること）
CREDS=$(aws sts assume-role --role-arn "${ROLE_ARN}" --role-session-name day07 \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
read -r RK RS RT <<< "${CREDS}"
role_aws() { AWS_ACCESS_KEY_ID="${RK}" AWS_SECRET_ACCESS_KEY="${RS}" AWS_SESSION_TOKEN="${RT}" aws "$@"; }

role_aws sts get-caller-identity --query Arn
```

```bash
# #3検証
echo "by-role" > /tmp/by-role.txt
role_aws s3 cp /tmp/by-role.txt "s3://${BUCKET}/by-role.txt"
role_aws s3 cp "s3://${BUCKET}/enc-kms.txt" /tmp/out-role.txt && cat /tmp/out-role.txt
role_aws s3 ls "s3://${BUCKET}/"
```

```bash
# #4検証
# tfvars 変更後に実行する
terraform plan -out=day07.tfplan
terraform apply day07.tfplan

role_aws s3 cp "s3://${BUCKET}/enc-kms.txt" /tmp/out-role.txt
role_aws s3 cp /tmp/by-role.txt "s3://${BUCKET}/by-role-2.txt"
role_aws s3 ls "s3://${BUCKET}/"
```

```bash
# #5検証
# tfvars 変更後に実行する
terraform plan -out=day07.tfplan
terraform apply day07.tfplan

role_aws s3 cp "s3://${BUCKET}/enc-kms.txt" /tmp/out-role.txt
role_aws s3 cp /tmp/by-role.txt "s3://${BUCKET}/by-role-3.txt"
role_aws s3 ls "s3://${BUCKET}/"
aws s3 cp "s3://${BUCKET}/enc-kms.txt" /tmp/out-admin.txt
```

```bash
# #6検証
aws s3api get-object --bucket "${BUCKET}" --key enc-kms.txt /tmp/out-http.txt \
  --endpoint-url "http://s3.ap-northeast-1.amazonaws.com"
```

```bash
# #7検証
# (a) tfvars 変更後
terraform plan -out=day07.tfplan
terraform apply day07.tfplan
aws s3api get-bucket-encryption --bucket "${BUCKET}"

# (b) 新旧のオブジェクトを比較する
echo "sse-s3-test" > /tmp/enc-s3.txt
aws s3 cp /tmp/enc-s3.txt "s3://${BUCKET}/enc-s3.txt"
for k in enc-kms.txt enc-s3.txt; do
  echo "${k}"
  aws s3api head-object --bucket "${BUCKET}" --key "${k}" \
    --query '[ServerSideEncryption,SSEKMSKeyId]'
done

# (c) 既存オブジェクトの暗号化を、自分自身へのコピーで変更する
aws s3 cp "s3://${BUCKET}/enc-kms.txt" "s3://${BUCKET}/enc-kms.txt" --sse AES256
aws s3api head-object --bucket "${BUCKET}" --key enc-kms.txt \
  --query '[ServerSideEncryption,SSEKMSKeyId]'
```

```bash
# #8検証
# #1で KEY_ID を取得していない場合は、destroy前に取得すること
KEY_ID=$(terraform output -raw kms_key_id)

terraform plan -destroy
terraform destroy

# 残存確認
terraform state list
aws kms describe-key --key-id "${KEY_ID}" --query 'KeyMetadata.[KeyState,DeletionDate]'
aws kms list-aliases --query "Aliases[?starts_with(AliasName,'alias/rehab-day07')].AliasName"
aws s3api list-buckets --query "Buckets[?starts_with(Name,'rehab-day07')].Name"
aws iam list-roles --query "Roles[?starts_with(RoleName,'rehab-day07')].RoleName"
```

- #4（IAMポリシー）と#5（バケットポリシー）は、変更が反映されるまで数秒かかることがある。期待どおりにならない場合は、少し待って再実行すること。

# 環境削除

#8検証の手順で削除する。