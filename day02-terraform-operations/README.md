動作検証用にS3、IAM Role/Policyを作成する

# 環境構築

```bash
cd day02-terraform-operations
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt && terraform validate
terraform plan -out=day02.tfplan
terraform apply day02.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `extra_tags = { Owner = "testuser" }` を tfvars に追加して `plan` | `~ update in-place`。`tags` と `tags_all` の両方が差分に出る |
| 2 | `role_max_session_duration = 7200` に変更して `plan` | Roleのみ In-place |
| 3 | `bucket_purposes` に `"archive"` を追加、次に `"logs"` を削除して `plan` | 対象のキーだけが `+` / `-` になり、他は影響を受けない |
| 4 | `environment = "stg"` に変更して `plan`（**applyしない**）。エラーを確認後、`protected` の `prevent_destroy` を一時的に `false` にして再度 `plan` | **1回目**: `Instance cannot be destroyed`（`aws_s3_bucket.protected`）のエラーになる。ReplaceのDestroyにも `prevent_destroy` が効くことと、エラー時は他リソースの差分が表示されないことを確認する。**2回目**: `this` 全件・`protected` のバケット、Role、Policy Attachmentが `-/+` になる。`# forces replacement` が付くのは、バケットの `bucket`、Roleの `name`、Attachmentの `role`（Roleの再作成に連動）。確認後は `environment` と `prevent_destroy` を元に戻す |
| 5 | `aws iam update-role --role-name rehab-day02-dev-reader --description "manual"` を実行して `plan`。次に `ignore_changes` を一時的に外して `plan` | 1回目は差分なし（`ignore_changes` が手動変更を無視する）。2回目は `description` が `"manual"` → `"Day2 reader role"` の In-place Update として出る。確認後は `ignore_changes` を戻す |
| 6 | `terraform destroy` を実行。エラーを確認後、`protected` の `prevent_destroy` を一時的に `false` にして `terraform plan -destroy` を実行 | **destroy**: `Instance cannot be destroyed` で実行前にエラーとなり、何も削除されない。**`prevent_destroy = false` にした後の `plan -destroy`**: `aws_s3_bucket.protected` を含む全リソースのDestroyが計画され、エラーにならない。確認後は `prevent_destroy` を元に戻す |
| 7 | 下記のコマンドを実行する | **mv**: コード（リソース名と `outputs.tf` の参照）を直してから `state mv` すると、`plan` が `No changes` になる。コードを直さずに `plan` すると、旧アドレスのDestroyと新アドレスの作成が計画される。`prevent_destroy` はコードにないリソースには効かないので、`apply` すると実体が削除される。**rm**: 実リソースは残ったまま、`plan` で `+ create` になる。このまま `apply` すると、同名バケットが既に存在するためエラーになる。**import**: `plan` の差分は `force_destroy: false -> true` のみ。`force_destroy` はAWS APIに存在しないTerraform固有の設定なので、`import` では復元されない。`apply` 後の `plan` は `No changes` |

```bash
# #7の実行コマンド
# 一覧と詳細（事前確認）
terraform state list
terraform state show aws_s3_bucket.protected
terraform state show 'aws_s3_bucket.this["data"]'   # for_eachのキー付きアドレスはシングルクォートで囲む

# アドレス変更
# main.tf の resource "aws_s3_bucket" "protected" を "protected_renamed" に修正し、
# outputs.tf の aws_s3_bucket.protected.id も aws_s3_bucket.protected_renamed.id に修正する
terraform plan -out=day02.tfplan   # No changes ではないことを確認
terraform state mv aws_s3_bucket.protected aws_s3_bucket.protected_renamed
terraform plan -out=day02.tfplan

# アドレス変更後、元に戻す
terraform state mv aws_s3_bucket.protected_renamed aws_s3_bucket.protected
# main.tf と outputs.tf の protected を戻す
terraform plan -out=day02.tfplan

# Stateから外す（実リソースは残る）
terraform state rm 'aws_s3_bucket.this["data"]'
terraform plan -out=day02.tfplan

# 復旧
terraform import 'aws_s3_bucket.this["data"]' "$(terraform output -json bucket_names | jq -r .data)"
terraform plan -out=day02.tfplan
terraform apply day02.tfplan
terraform plan   # No changes を確認
```

#1〜#4と#6は、plan のみで確認する検証である（apply しない）。tfvarsと prevent_destroy の変更は、確認後に元へ戻すこと。

# 環境削除

```bash
# destroyする前に、main.tf の prevent_destroy を false へ変更すること
terraform destroy
terraform state list    # 空であること

aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab-day02')].Name"
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day02')].RoleName"
```