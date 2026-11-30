動作検証用にS3、IAM Role/Policyを作成する

# 環境構築

```bash
cd day01-terraform-basics
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt && terraform validate
terraform plan -out=day01.tfplan
terraform apply day01.tfplan
```

# 構築後の検証

```bash
terraform state list
terraform state show aws_s3_bucket.this
jq '.resources[] | {mode, type, name}' terraform.tfstate   # ResourceとData Sourceの記録を確認
aws s3api head-bucket --bucket "$(terraform output -raw bucket_name)"
aws iam get-role --role-name rehab-day01-s3-rw-role
aws iam list-attached-role-policies --role-name rehab-day01-s3-rw-role
```

# IAM動作検証（assume-role してS3操作）

```bash
BUCKET=$(terraform output -raw bucket_name)
ROLE_ARN=$(terraform output -raw role_arn)

CREDS=$(aws sts assume-role --role-arn "$ROLE_ARN" \
  --role-session-name day01 --query Credentials --output json)
export AWS_ACCESS_KEY_ID=$(echo "$CREDS" | jq -r .AccessKeyId)
export AWS_SECRET_ACCESS_KEY=$(echo "$CREDS" | jq -r .SecretAccessKey)
export AWS_SESSION_TOKEN=$(echo "$CREDS" | jq -r .SessionToken)
unset AWS_PROFILE

aws sts get-caller-identity   # assumed-role になっていることを確認
echo hello | aws s3 cp - "s3://${BUCKET}/test.txt"
aws s3 ls "s3://${BUCKET}/"
```

# 環境削除

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export AWS_PROFILE=<your profile name> # 環境に合わせてプロファイル名を設定
aws sts get-caller-identity   # 認証情報が切り替わっていること

terraform destroy
terraform state list    # 空であること

aws s3api list-buckets --query "Buckets[?starts_with(Name, 'rehab-day01')].Name"
aws iam list-roles --query "Roles[?starts_with(RoleName, 'rehab-day01')].RoleName"
aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName, 'rehab-day01')].PolicyName"
```