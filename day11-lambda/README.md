動作検証用にLambdaを作成する。

# 環境構築

```bash
cd day11-lambda/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day11.tfplan
terraform apply day11.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | `state list` に `module.lambda.aws_cloudwatch_log_group.this` が含まれる（Log Group が Terraform 管理）。Log Group の保持期間が `7`（環境側の既定値）。関数が `python3.13`、`arm64`、Timeout `10`、MemorySize `128`（モジュールと環境側の既定値）。`LoggingConfig.LogGroup` が `/aws/lambda/<関数名>`。環境変数が `APP_ENV=dev`、`GREETING=hello`。信頼ポリシーの Principal が `lambda.amazonaws.com`。インラインポリシー `logs` の Resource が、`terraform output` の Log Group ARN に `:*` を付けた値で、`:*:*` になっていない。`git check-ignore` が `**/.terraform/*` のルールを表示し、zip が Git 管理対象外である |
| 2 | `invoke` で `{"action":"hello"}` を実行。5秒待って `aws logs tail` で Log Group のログを表示 | `invoke` が `200 None`（StatusCode 200、FunctionError なし）を返す。ペイロードに `version` が `v1`、`app_env` が `dev`、`message` が `hello` で含まれる。ログに `START` / `END` / `REPORT` と、アプリケーションログ `start action=hello` が出る。`REPORT` に `Duration`、`Memory Size: 128 MB`、`Max Memory Used` が出る。コールドスタートの初回は `Init Duration` が付く想定（観察する） |
| 3 | `identity` を `invoke`。`list-role-policies` を実行。`list_buckets` を `invoke`。続けてログを確認 | `identity` の `arn` が `assumed-role/<ロール名>/<関数名>` の形式になり、Lambda が実行ロールを引き受けて動いている。ロールのインラインポリシーは `logs` のみ。`list_buckets` は `200 Unhandled` になり、ペイロードの `errorType` が `ClientError` で `errorMessage` に `AccessDenied` を含む想定。ログに `list_buckets failed: AccessDenied` が出る想定（エラーコードの表記を観察する） |
| 4 | **(a)** tfvars に `enable_s3_list_permission = true` を追記し、`plan` → `apply`。`list-role-policies` を確認し、`list_buckets` を `invoke`<br>**(b)** tfvars の行を削除して `plan` → `apply`。`list-role-policies` を確認 | **(a)** `plan` の差分が `module.lambda.aws_iam_role_policy.extra[0]` の追加のみ（`1 to add`）で、関数は変更されない。`list-role-policies` に `extra` が加わる。`list_buckets` が `200 None` で成功し、`bucket_count` が返る。直後は IAM の反映待ちで失敗する場合があり、数秒後に再実行する。<br>**(b)** `extra` が削除（`1 to destroy`）され、`list-role-policies` が `logs` のみに戻る |
| 5 | `sts get-caller-identity` で呼び出し元を確認。`lambda get-policy` を実行 | `get-policy` が `ResourceNotFoundException` で失敗する（関数にリソースベースポリシーがない）。つまり、これまでの `invoke` が成功していたのは、呼び出し元（`get-caller-identity` の ARN）の IAM 権限によるものである。実行ロールは、関数の中身が AWS を呼ぶときに Lambda が引き受けるロールで、呼び出し権限とは別である。他のサービスから呼ばせる場合はリソースベースポリシー（Lambda Permission）が必要になり、Day 12 で扱う |
| 6 | **(a)** 既定の Timeout のまま `sleep` 5秒を `invoke`<br>**(b)** tfvars に `timeout = 3` を追記し、`plan` → `apply`。`get-function-configuration` で Timeout を確認し、`sleep` 5秒を `invoke`。続けてログを確認<br>**(c)** tfvars の行を削除して `plan` → `apply`。Timeout を確認 | **(a)** Timeout が10秒のため `200 None` で成功し、ペイロードに `slept` が `5.0` で返る。<br>**(b)** `plan` は `~ timeout` の in-place update（作り直しではない）になる。変更後の Timeout が `3`。`invoke` は `200 Unhandled` で、ペイロードの `errorMessage` に `Task timed out after 3.00 seconds` が含まれる想定。ログにもタイムアウトの記録が出る（`REPORT` 行の表記は観察する）。<br>**(c)** Timeout が `10` に戻る |
| 7 | tfvars に `memory_size = 256` を追記し、`plan` → `apply`。`get-function-configuration` で MemorySize を確認し、`hello` を `invoke`。5秒待ってログの `REPORT` 行を確認。確認後は tfvars の行を削除して `plan` → `apply` | `plan` は `~ memory_size` の in-place update になる。MemorySize が `256` になる。`REPORT` の `Memory Size` が `256 MB` になる。戻した後は MemorySize が `128` に戻る。`Max Memory Used` と `Duration` を #2 と比べて観察する（メモリに比例して CPU も増えるため、Duration が短くなる可能性があるが、確証はない） |
| 8 | tfvars に `greeting = "hello from tfvars"` を追記し、`plan` → `apply`。`hello` を `invoke`。確認後は tfvars の行を削除して `plan` → `apply` | `plan` は `~ environment` の in-place update になる（関数の作り直しではない）。`invoke` のペイロードの `message` が `hello from tfvars` になる。コードは変えず、設定だけで挙動が変わる。戻した後は `message` が `hello` に戻る |
| 9 | 現在の `CodeSha256` を確認。`sed` でソースの `VERSION` を `v2` に変更し、`plan` → `apply`。`CodeSha256` を再確認し、`hello` を `invoke`。確認後は `v1` に戻して `plan` → `apply` | `plan` の差分に `source_code_hash` が出る in-place update になる（作り直しではない）。`apply` 後に `CodeSha256` が変わり、ペイロードの `version` が `v2` になる。戻した後は `version` が `v1` に戻り、`CodeSha256` が最初の値と一致する（同じソースから同じ zip が作られる想定。一致しない場合は観察して原因を確認する） |
| 10 | `plan -destroy` → `destroy`。続けて `state list`、関数・ロール・Log Group の一覧を確認 | `plan -destroy` が `4 to destroy`（Log Group、IAM ロール、インラインポリシー `logs`、関数）になる想定。`destroy` 後に `state list` が空。関数・ロール・Log Group の一覧がいずれも `[]` で、`/aws/lambda/rehab-day11` で始まる Log Group が残っていない（Terraform 管理にしたため、保持期間も含めて削除される） |

```bash
# 準備（セッションを切った場合は再実行する）
cd day11-lambda/environments/dev
FUNC=$(terraform output -raw function_name)
LOG_GROUP=$(terraform output -raw log_group_name)
ROLE=$(terraform output -raw role_name)

invoke() {
  aws lambda invoke \
    --function-name "$FUNC" \
    --cli-binary-format raw-in-base64-out \
    --payload "$1" \
    --query '[StatusCode,FunctionError]' --output text \
    /tmp/day11-out.json
  cat /tmp/day11-out.json; echo
}
```

```bash
# #1検証（構成確認）
terraform state list
aws logs describe-log-groups \
  --log-group-name-prefix "/aws/lambda/$FUNC" \
  --query 'logGroups[].[logGroupName,retentionInDays]' --output text
aws lambda get-function-configuration --function-name "$FUNC" \
  --query '[Runtime,Architectures,Timeout,MemorySize,LoggingConfig.LogGroup,Environment.Variables]'
aws iam get-role --role-name "$ROLE" \
  --query 'Role.AssumeRolePolicyDocument.Statement[].Principal'

# Log Group の ARN と、ポリシーの Resource（ARN + ":*"）を見比べる
terraform output -raw log_group_arn; echo
aws iam get-role-policy --role-name "$ROLE" --policy-name logs \
  --query 'PolicyDocument.Statement[].Resource'

# zip が Git 管理対象外であること
git check-ignore -v ".terraform/${FUNC}.zip"
```

```bash
# #2検証（実行テストとログ）
invoke '{"action":"hello"}'
sleep 5; aws logs tail "$LOG_GROUP" --since 5m
```

```bash
# #3検証（実行ロールの権限）
invoke '{"action":"identity"}'
aws iam list-role-policies --role-name "$ROLE"

invoke '{"action":"list_buckets"}'
sleep 5; aws logs tail "$LOG_GROUP" --since 2m | grep -E "list_buckets|ERROR"
```

```bash
# #4検証（実行権限の追加）
# (a) tfvars に enable_s3_list_permission = true を書いたあとに実行する
terraform plan -out=day11.tfplan   # extra[0] の追加のみ（1 to add）であること
terraform apply day11.tfplan
aws iam list-role-policies --role-name "$ROLE"
invoke '{"action":"list_buckets"}'   # 失敗する場合は数秒後に再実行する

# (b) tfvars の enable_s3_list_permission の行を削除する
terraform plan -out=day11.tfplan   # extra[0] の削除（1 to destroy）
terraform apply day11.tfplan
aws iam list-role-policies --role-name "$ROLE"
```

```bash
# #5検証（呼び出し権限と実行権限の違い）
aws sts get-caller-identity --query Arn --output text   # 呼び出し元
aws lambda get-policy --function-name "$FUNC"            # ResourceNotFoundException
```

```bash
# #6検証（Timeout）
# (a) 既定の Timeout（10秒）で sleep 5秒
invoke '{"action":"sleep","seconds":5}'

# (b) tfvars に timeout = 3 を書いたあとに実行する
terraform plan -out=day11.tfplan   # ~ timeout の in-place update
terraform apply day11.tfplan
aws lambda get-function-configuration --function-name "$FUNC" --query 'Timeout'
invoke '{"action":"sleep","seconds":5}'
sleep 5; aws logs tail "$LOG_GROUP" --since 2m

# (c) tfvars の timeout の行を削除する
terraform plan -out=day11.tfplan
terraform apply day11.tfplan
aws lambda get-function-configuration --function-name "$FUNC" --query 'Timeout'
```

```bash
# #7検証（Memory）
# tfvars に memory_size = 256 を書いたあとに実行する
terraform plan -out=day11.tfplan   # ~ memory_size の in-place update
terraform apply day11.tfplan
aws lambda get-function-configuration --function-name "$FUNC" --query 'MemorySize'
invoke '{"action":"hello"}'
sleep 5; aws logs tail "$LOG_GROUP" --since 1m | grep REPORT

# tfvars の memory_size の行を削除する
terraform plan -out=day11.tfplan
terraform apply day11.tfplan
aws lambda get-function-configuration --function-name "$FUNC" --query 'MemorySize'
```

```bash
# #8検証（環境変数）
# tfvars に greeting = "hello from tfvars" を書いたあとに実行する
terraform plan -out=day11.tfplan   # ~ environment の in-place update
terraform apply day11.tfplan
invoke '{"action":"hello"}'

# tfvars の greeting の行を削除する
terraform plan -out=day11.tfplan
terraform apply day11.tfplan
invoke '{"action":"hello"}'
```

```bash
# #9検証（デプロイパッケージの更新）
aws lambda get-function --function-name "$FUNC" \
  --query 'Configuration.CodeSha256' --output text

sed -i 's/VERSION = "v1"/VERSION = "v2"/' src/hello/lambda_function.py
terraform plan -out=day11.tfplan   # source_code_hash の in-place update
terraform apply day11.tfplan
aws lambda get-function --function-name "$FUNC" \
  --query 'Configuration.CodeSha256' --output text
invoke '{"action":"hello"}'

# 戻す
sed -i 's/VERSION = "v2"/VERSION = "v1"/' src/hello/lambda_function.py
terraform plan -out=day11.tfplan
terraform apply day11.tfplan
aws lambda get-function --function-name "$FUNC" \
  --query 'Configuration.CodeSha256' --output text
invoke '{"action":"hello"}'
```

```bash
# #10検証（Destroyと残存確認）
terraform plan -destroy
terraform destroy
terraform state list

aws lambda list-functions \
  --query "Functions[?starts_with(FunctionName, 'rehab-day11')].FunctionName"
aws iam list-roles \
  --query "Roles[?starts_with(RoleName, 'rehab-day11')].RoleName"
aws logs describe-log-groups \
  --log-group-name-prefix /aws/lambda/rehab-day11 \
  --query 'logGroups[].logGroupName'
```

- 待ち時間のある操作はなく、ログの反映は数秒、IAM ポリシーの反映は数秒〜十数秒程度が目安。
- 一時的に失敗することがある。ロール作成直後の `apply` で、「The role defined for the function cannot be assumed by Lambda」のようなエラーが出ることがある。IAM の反映待ちが原因なので、数秒おいて `apply` を再実行すること。

# 環境削除

#10検証の手順で削除する。