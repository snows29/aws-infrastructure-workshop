動作検証用にS3を作成する

# 環境構築

```bash
cd day06-s3/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day06.tfplan
terraform apply day06.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | Versioning が `Enabled`。Public Access Block の4項目がすべて `true`。バケット名が `rehab-day06-dev-<AWS ACCOUNT ID>` の形式である |
| 2 | 同じキーに2回 `s3 cp` して `list-object-versions`。続けて `s3 rm`（VersionId なし）をして、`list-object-versions`、`head-object`、`get-object` を実行 | 削除前は2バージョンあり、最新が v2。`s3 rm` 後は、バージョン自体は消えず、削除マーカーが最新（`IsLatest=true`）になる。`head-object` は 404、`get-object` は `NoSuchKey` で失敗する想定 |
| 3 | 削除マーカーを `delete-object --version-id` で削除して `get-object`。続けて旧バージョン（v1）を `--version-id` 指定で取得 | 削除マーカーを消すと、v2 が現行に戻って取得できる。v1 も VersionId 指定で取得できる。VersionId なしの削除は、データを消さず、削除マーカーを積むだけであると確認する |
| 4 | `get-bucket-lifecycle-configuration` を実行。`logs/app.log` を置き、`logs/app.log` と `hello.txt` に `head-object` を実行 | 2ルールが、変数の既定値およびモジュールのコードと一致すること。`tiering-and-expiry` は、プレフィックス `logs/`、30日で `STANDARD_IA` へ遷移、90日で現行バージョンを失効、非現行バージョンは30日で削除。`cleanup` は、期限切れ削除マーカーの削除が有効で、未完了のマルチパートアップロードは7日で中止。`head-object` の `Expiration`（失効予定日とルールID）が、`logs/app.log` にだけ出るかを観察する（出ない可能性もある）。遷移・失効の実行は日単位の非同期で、この時間内には見られない |
| 5 | **(a)** tfvars に `expiration_days = 60` を書き、`plan` → `apply`。`get-bucket-lifecycle-configuration` で確認<br>**(b)** tfvars を `expiration_days = 20` に変えて `plan`<br>**(c)** (b)の変更を戻したうえで、tfvars を `transition_days = 20` に変えて `plan`<br>確認後は tfvars を戻して `apply` する | **(a)** `plan` は Lifecycle の in-place 更新（作り直しではない）になる。変更後の値が反映される。<br>**(b)** `expiration_days` が `transition_days` 以下のため、`precondition` のエラーで `plan` が止まる。<br>**(c)** `transition_days` が30未満のため、`validation` のエラーで `plan` が止まる |
| 6 | `put-object-acl --acl public-read` を実行。続けて `get-object-acl` と `get-bucket-ownership-controls` を実行 | 既定でACLが無効なバケットのため、`put-object-acl` は拒否される想定（エラーコードの表記を観察する）。`get-object-acl` は所有者の `FULL_CONTROL` のみになる想定。`get-bucket-ownership-controls` の応答は、明示設定がないバケットでどう返るかを観察する。ACLを使わず、バケットポリシーとIAMで制御する前提になる |
| 7 | **(a)** 既定のまま、公開Principalのバケットポリシーを `put-bucket-policy`<br>**(b)** tfvars に `public_access_block` を書く（`block_public_policy = false`、他の3項目は `true`。4項目すべてを書くこと。記述例は `terraform.tfvars.example` を参照）。その後、`plan` → `apply`。`get-public-access-block` で確認し、(a)を再実行<br>**(c)** 匿名で `curl` する<br>**(d)** 後始末として `delete-bucket-policy` し、tfvars を戻して `apply` | **(a)** `block_public_policy = true` のため `AccessDenied` で拒否される想定。<br>**(b)** `plan` は Public Access Block のみの in-place 更新になる。`block_public_policy` が `false` になり、(a)のポリシーが登録できる想定。<br>**(c)** `restrict_public_buckets = true` のままなので、ポリシーを登録できても匿名アクセスは `403` になる想定（登録の可否と、公開が有効になるかは別の項目である）。<br>**(d)** ポリシーを削除し、`block_public_policy` が `true` に戻る |
| 8 | tfvars に `versioning_status = "Suspended"` を書き、`plan` → `apply`。`get-bucket-versioning` を確認し、`hello.txt` を `put` して `list-object-versions` を実行。確認後は `Enabled` に戻して `apply` | `plan` は in-place 更新。状態が `Suspended` になる。Suspended 後の `put` は、VersionId が `null` のバージョンとして作られ、既存のバージョンは残る想定。Versioning は、一度有効にすると、設定なしの状態には戻せない（`Suspended` までしか戻せない） |
| 9 | `list-object-versions` で残存数を確認。`plan -destroy` → `destroy`。続けて `terraform state list` とバケット一覧を確認 | オブジェクト・非現行バージョン・削除マーカーが残っていても、`force_destroy = true` により `destroy` が通る想定。`terraform state list` が空で、バケットが一覧に残っていない。Destroy前に `force_destroy` が `true` で `apply` 済みであることが前提である |

```bash
# #1検証
# 構成確認（environments/dev で実行）
BUCKET=$(terraform output -raw bucket_id)
BUCKET_ARN=$(terraform output -raw bucket_arn)

aws s3api get-bucket-versioning --bucket "${BUCKET}"
aws s3api get-public-access-block --bucket "${BUCKET}"
```

```bash
# #2検証
# 以降のコマンドは、#1で定義した BUCKET を使う。ターミナルを開き直した場合は、#1の変数定義を再実行すること
echo "v1" > /tmp/hello.txt
aws s3 cp /tmp/hello.txt "s3://${BUCKET}/hello.txt"
echo "v2" > /tmp/hello.txt
aws s3 cp /tmp/hello.txt "s3://${BUCKET}/hello.txt"
aws s3api list-object-versions --bucket "${BUCKET}" --prefix hello.txt \
  --query 'Versions[].[VersionId,IsLatest]' --output table

# VersionId を指定せずに削除する（削除マーカーが作られる）
aws s3 rm "s3://${BUCKET}/hello.txt"
aws s3api list-object-versions --bucket "${BUCKET}" --prefix hello.txt \
  --query '{Versions:Versions[].[VersionId,IsLatest],DeleteMarkers:DeleteMarkers[].[VersionId,IsLatest]}'
aws s3api head-object --bucket "${BUCKET}" --key hello.txt
aws s3api get-object --bucket "${BUCKET}" --key hello.txt /tmp/out.txt
```

```bash
# #3検証
# 削除マーカーを削除して、現行バージョンを復元する
DM_ID=$(aws s3api list-object-versions --bucket "${BUCKET}" --prefix hello.txt \
  --query 'DeleteMarkers[?IsLatest].VersionId | [0]' --output text)
aws s3api delete-object --bucket "${BUCKET}" --key hello.txt --version-id "${DM_ID}"
aws s3api get-object --bucket "${BUCKET}" --key hello.txt /tmp/out.txt && cat /tmp/out.txt

# 旧バージョン（v1）を VersionId 指定で取得する
V1_ID=$(aws s3api list-object-versions --bucket "${BUCKET}" --prefix hello.txt \
  --query 'Versions[?!IsLatest].VersionId | [0]' --output text)
aws s3api get-object --bucket "${BUCKET}" --key hello.txt --version-id "${V1_ID}" /tmp/out-v1.txt && cat /tmp/out-v1.txt
```

```bash
# #4検証
aws s3api get-bucket-lifecycle-configuration --bucket "${BUCKET}"

echo "log" > /tmp/app.log
aws s3 cp /tmp/app.log "s3://${BUCKET}/logs/app.log"
# Expiration の有無を比較する
aws s3api head-object --bucket "${BUCKET}" --key logs/app.log
aws s3api head-object --bucket "${BUCKET}" --key hello.txt
```

```bash
# #5検証
# (a) tfvars を変更したあとに実行する
terraform plan -out=day06.tfplan
terraform apply day06.tfplan
aws s3api get-bucket-lifecycle-configuration --bucket "${BUCKET}" \
  --query 'Rules[].[ID,Transitions,Expiration,NoncurrentVersionExpiration]'

# (b)(c) tfvars を不正な値にして実行する（apply はしない）
terraform plan
```

```bash
# #6検証
aws s3api put-object-acl --bucket "${BUCKET}" --key logs/app.log --acl public-read
aws s3api get-object-acl --bucket "${BUCKET}" --key logs/app.log
aws s3api get-bucket-ownership-controls --bucket "${BUCKET}"
```

```bash
# #7検証
# (a) 公開Principalのバケットポリシー（/tmp に置くこと。リポジトリ配下に置かない）
cat > /tmp/public-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PublicRead",
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:GetObject",
      "Resource": "${BUCKET_ARN}/*"
    }
  ]
}
EOF
aws s3api put-bucket-policy --bucket "${BUCKET}" --policy file:///tmp/public-policy.json

# (b) tfvars 変更後
terraform plan -out=day06.tfplan
terraform apply day06.tfplan
aws s3api get-public-access-block --bucket "${BUCKET}"
# (a)を再実行（今度は登録できる想定）
aws s3api put-bucket-policy --bucket "${BUCKET}" --policy file:///tmp/public-policy.json

# (c) 匿名アクセス（ステータスコードのみ表示）
curl -s -o /dev/null -w "%{http_code}\n" \
  "https://${BUCKET}.s3.ap-northeast-1.amazonaws.com/logs/app.log"

# (d) 後始末
aws s3api delete-bucket-policy --bucket "${BUCKET}"
```

```bash
# #8検証
# tfvars 変更後に実行する
terraform plan -out=day06.tfplan
terraform apply day06.tfplan
aws s3api get-bucket-versioning --bucket "${BUCKET}"

echo "v3-suspended" > /tmp/hello.txt
aws s3 cp /tmp/hello.txt "s3://${BUCKET}/hello.txt"
aws s3api list-object-versions --bucket "${BUCKET}" --prefix hello.txt \
  --query 'Versions[].[VersionId,IsLatest]' --output table
```

```bash
# #9検証
# 残存数の確認（Destroy前）
aws s3api list-object-versions --bucket "${BUCKET}" \
  --query '{Versions:length(Versions || `[]`),DeleteMarkers:length(DeleteMarkers || `[]`)}'

terraform plan -destroy
terraform destroy

# 残存確認
terraform state list
aws s3api list-buckets --query "Buckets[?starts_with(Name,'rehab-day06')].Name"
```

- #7は、バケットポリシーが残ったまま終わらないよう、(d)の後始末と tfvars の復元を確認してから次に進むこと。
- #2〜#8で使う `/tmp` 配下のファイルは、リポジトリ外のため、Git管理には影響しない。

# 環境削除

#9検証の手順で削除する。