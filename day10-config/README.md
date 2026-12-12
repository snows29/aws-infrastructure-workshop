動作検証用にAWS Config、S3（配信先バケット、検出対象バケット）、IAMロールを作成する。

※S3のモジュールはDay7の modules/s3-bucket を流用。

# 環境構築

```bash
cd day10-config/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt -recursive && terraform validate
terraform plan -out=day10.tfplan
terraform apply day10.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | 下記の「構成確認」を実行 | Recorder の記録対象が `AWS::S3::Bucket` のみ（`allSupported` が `false`）。記録状態が `recording: true`、`lastStatus` が `SUCCESS`。Delivery Channel の配信先が、配信バケット。ルールが2つ、`ConfigRuleState` が `ACTIVE`、スコープが対象バケット1つ。検出されたリソースに、2つのバケットが含まれる |
| 2 | 下記の「コンプライアンス確認」を実行（`apply` の数分後） | 評価直後は、評価結果なし（または `INSUFFICIENT_DATA`）の可能性がある（観察する）。評価が終わると、2つのルールとも `COMPLIANT`。評価の対象が、対象バケットのみになっている |
| 3 | 下記の「Configuration Itemと配信の確認」を実行 | 対象バケットのConfiguration Itemの履歴が、取得できる。`BucketVersioningConfiguration` に `Enabled` が入っている。`deliver-config-snapshot` の数分後に、配信バケットに、スナップショットのファイルが配信される想定（キーに、アカウントIDとリージョンを含むパスが入る） |
| 4 | 下記の「手動変更」を実行して、Versioningを停止し、バケットポリシーを削除する。続けて `terraform plan` を実行。数分待って、Configによる検出結果を確認する | `plan` が、Versioning（`Suspended` → `Enabled`）の in-place 更新と、バケットポリシーの作成を示す（Terraformが手動変更を検知できる）。Configは、数分以内に、新しいConfiguration Itemを記録し、Versioningが `Suspended` になる想定。2つのルールとも、`NON_COMPLIANT` になる想定（遷移までの時間を観察する）。評価対象が、対象バケットのみで、配信バケットが評価されていない |
| 5 | 下記の「CloudTrailとの比較」を実行（#4の15分以内に反映されない場合は、時間を空けて再実行） | `PutBucketVersioning` と `DeleteBucketPolicy` が、実行者と時刻とともに、CloudTrailのイベント履歴に出る想定。CloudTrailは、誰が・いつ・どのAPIを呼んだかの記録、Configは、リソースの設定の状態と、基準への準拠状況の記録で、役割が異なると確認する |
| 6 | `terraform plan` → `apply` で、手動変更を元に戻す。数分後に、コンプライアンスを確認。続けて `terraform plan` を実行 | `apply` で、Versioningが `Enabled` に戻り、バケットポリシーが再作成される。2つのルールが `COMPLIANT` に戻る想定。新しいConfiguration Itemが記録される。`plan` が `No changes` |
| 7 | `plan -destroy` → `destroy`。続けて、`terraform state list`、Recorder、Delivery Channel、ルール、IAMロール、バケットの残存を確認 | `terraform state list` が空。Recorder、Delivery Channel、ルール、IAMロール、バケットが残っていない。`destroy` が、記録の停止、Delivery Channel、Recorder の順で、エラーなく通るかを観察する |

```bash
# #1検証
# 構成確認（environments/dev で実行）
TARGET_BUCKET=$(terraform output -raw target_bucket_id)
DELIVERY_BUCKET=$(terraform output -raw delivery_bucket_id)
CHANNEL=$(terraform output -raw delivery_channel_name)
RULE_VERSIONING=$(terraform output -raw rule_versioning_name)
RULE_SSL=$(terraform output -raw rule_ssl_name)

aws configservice describe-configuration-recorders \
  --query 'ConfigurationRecorders[].[name,recordingGroup.allSupported,recordingGroup.resourceTypes]'
aws configservice describe-configuration-recorder-status \
  --query 'ConfigurationRecordersStatus[].[name,recording,lastStatus]' --output table
aws configservice describe-delivery-channels --query 'DeliveryChannels[].[name,s3BucketName]' --output table
aws configservice describe-config-rules \
  --query 'ConfigRules[].[ConfigRuleName,Source.SourceIdentifier,ConfigRuleState,Scope]'
aws configservice list-discovered-resources --resource-type AWS::S3::Bucket \
  --query "resourceIdentifiers[?starts_with(resourceName,'rehab-day10')].resourceName"
```

```bash
# #2検証
# コンプライアンス確認（apply の数分後に実行する）
aws configservice describe-compliance-by-config-rule --config-rule-names "${RULE_VERSIONING}" "${RULE_SSL}" \
  --query 'ComplianceByConfigRules[].[ConfigRuleName,Compliance.ComplianceType]' --output table
aws configservice get-compliance-details-by-config-rule --config-rule-name "${RULE_VERSIONING}" \
  --query 'EvaluationResults[].[EvaluationResultIdentifier.EvaluationResultQualifier.ResourceId,ComplianceType,ResultRecordedTime]' --output table
```

```bash
# #3検証
# Configuration Itemと配信の確認
aws configservice get-resource-config-history --resource-type AWS::S3::Bucket --resource-id "${TARGET_BUCKET}" \
  --limit 5 \
  --query 'configurationItems[].[configurationItemCaptureTime,configurationItemStatus,supplementaryConfiguration.BucketVersioningConfiguration]'

aws configservice deliver-config-snapshot --delivery-channel-name "${CHANNEL}"
# 数分後に実行する
aws s3 ls "s3://${DELIVERY_BUCKET}/" --recursive
```

```bash
# #4検証
# 手動変更（Versioningの停止と、バケットポリシーの削除）
aws s3api put-bucket-versioning --bucket "${TARGET_BUCKET}" --versioning-configuration Status=Suspended
aws s3api delete-bucket-policy --bucket "${TARGET_BUCKET}"

# Terraformによる差分の確認
terraform plan

# 数分後に実行する（Configによる検出結果）
aws configservice get-resource-config-history --resource-type AWS::S3::Bucket --resource-id "${TARGET_BUCKET}" \
  --limit 5 \
  --query 'configurationItems[].[configurationItemCaptureTime,configurationItemStatus,supplementaryConfiguration.BucketVersioningConfiguration]'
aws configservice describe-compliance-by-config-rule --config-rule-names "${RULE_VERSIONING}" "${RULE_SSL}" \
  --query 'ComplianceByConfigRules[].[ConfigRuleName,Compliance.ComplianceType]' --output table
aws configservice get-compliance-details-by-config-rule --config-rule-name "${RULE_VERSIONING}" \
  --compliance-types NON_COMPLIANT \
  --query 'EvaluationResults[].[EvaluationResultIdentifier.EvaluationResultQualifier.ResourceId,ComplianceType,ResultRecordedTime]' --output table
```

```bash
# #5検証
# CloudTrailとの比較
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=PutBucketVersioning \
  --max-results 3 --query 'Events[].[EventTime,EventName,Username]' --output table
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=DeleteBucketPolicy \
  --max-results 3 --query 'Events[].[EventTime,EventName,Username]' --output table
```

```bash
# #6検証
terraform plan -out=day10.tfplan
terraform apply day10.tfplan

# 数分後に実行する
aws configservice describe-compliance-by-config-rule --config-rule-names "${RULE_VERSIONING}" "${RULE_SSL}" \
  --query 'ComplianceByConfigRules[].[ConfigRuleName,Compliance.ComplianceType]' --output table
aws configservice get-resource-config-history --resource-type AWS::S3::Bucket --resource-id "${TARGET_BUCKET}" \
  --limit 5 \
  --query 'configurationItems[].[configurationItemCaptureTime,configurationItemStatus,supplementaryConfiguration.BucketVersioningConfiguration]'

terraform plan
```

```bash
# #7検証
terraform plan -destroy
terraform destroy

# 残存確認
terraform state list
aws configservice describe-configuration-recorders
aws configservice describe-delivery-channels
aws configservice describe-config-rules --query "ConfigRules[?starts_with(ConfigRuleName,'rehab-day10')].ConfigRuleName"
aws iam list-roles --query "Roles[?starts_with(RoleName,'rehab-day10')].RoleName"
aws s3api list-buckets --query "Buckets[?starts_with(Name,'rehab-day10')].Name"
```

- 2〜3分の待ち時間が、複数回ある。
- #4の `terraform plan` は、手動変更の直後に実行する。
- `apply` の直後は、IAMロールの反映待ちで、Recorder の作成が一時的に失敗する場合がある。その場合は、数十秒空けて再実行すること。

# 環境削除

#7検証の手順で削除する。