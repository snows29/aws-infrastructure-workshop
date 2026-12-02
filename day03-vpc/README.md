動作検証用にVPC, Subnet, Internet Gateway, Route Tableを作成する

# 環境構築

```bash
cd day03-vpc/environments/dev
cp terraform.tfvars.example terraform.tfvars   # コピー後、profile名を環境に合わせて編集
terraform init
terraform fmt && terraform validate
terraform plan -out=day03.tfplan
terraform apply day03.tfplan
```

# 動作検証

| # | 操作 | 確認すること |
|---|---|---|
| 1 | `terraform state list` / `state show 'module.vpc.aws_subnet.public["<AZ名>"]'` | アドレスにモジュールパス（`module.vpc.`）と `for_each` のキーが付く |
| 2 | 下記のCLIでSubnetとRoute Tableを確認する | Publicのルートに `0.0.0.0/0` → IGW がある。Privateにはローカルルートしかない。どちらにも属さない暗黙のMain Route Tableが存在する |
| 3 | `modules/vpc/main.tf` の `aws_route.public_internet` をコメントアウトして `plan` → `apply`。`describe-route-tables` で確認し、元に戻して `apply` | `plan` は `- aws_route.public_internet`（Destroyのみ）。`apply` 後、Publicのデフォルトルートが消え、PublicとPrivateのRoute Tableの差がなくなる |
| 4 | `modules/vpc/main.tf` の `aws_route_table_association.public` をコメントアウトして `apply`。下記の `association.subnet-id` で確認し、元に戻して `apply` | Associationを外したSubnetは、暗黙のMain Route Tableに戻る。IGWへのルートが無くなり、Publicのつもりでも通信できない状態になる。`describe-route-tables` で、そのSubnetに紐づくRoute Tableが空になることから、原因を特定できる |
| 5 | `terraform.tfvars` に `public_subnet_cidrs = ["10.0.2.0/24", "10.0.1.0/24"]` を追加して `plan`（**applyしない**）。確認後、この行を削除する。次に `vpc_cidr = "10.1.0.0/16"`、`public_subnet_cidrs = ["10.1.0.0/24", "10.1.1.0/24"]`、`private_subnet_cidrs = ["10.1.10.0/24", "10.1.11.0/24"]` を追加して `plan`（**applyしない**）。確認後、追加分をすべて削除し、`plan` が `No changes` になることを確認する | **1段階目**: 1つ目のPublic Subnetの `cidr_block` は ForceNew で、`-/+`。そのRoute Table Associationも連鎖して再作成される。2つ目のSubnetとPrivate Subnetは影響を受けない。**2段階目**: VPCが `# forces replacement` で `-/+` になり、配下の全リソースが連鎖して `-/+` になる |

```bash
# #2検証
VPC_ID=$(terraform output -raw vpc_id)

# Subnet一覧
aws ec2 describe-subnets --filters "Name=vpc-id,Values=${VPC_ID}" \
  --query 'Subnets[].[Tags[?Key==`Name`]|[0].Value,AvailabilityZone,CidrBlock,MapPublicIpOnLaunch]' \
  --output table

# Route Table一覧（Name=nullが暗黙のMain Route Table）
aws ec2 describe-route-tables --filters "Name=vpc-id,Values=${VPC_ID}" \
  --query 'RouteTables[].[Tags[?Key==`Name`]|[0].Value,Routes[].[DestinationCidrBlock,GatewayId]]' \
  --output json
```
```bash
# #4検証
# 特定Subnetに紐づくRoute Table（空なら暗黙のMainに属している）
aws ec2 describe-route-tables \
  --filters "Name=association.subnet-id,Values=<Subnet ID>" \
  --query 'RouteTables[].RouteTableId'
```

#3と#4は modules/vpc/main.tf を一時的に書き換える検証で、確認後は必ず元に戻してから次に進むこと。#5は plan のみ。

# 環境削除

```bash
terraform destroy
terraform state list    # 空であること

aws ec2 describe-vpcs --filters "Name=tag:Day,Values=day03" --query 'Vpcs[].VpcId'
aws ec2 describe-subnets --filters "Name=tag:Day,Values=day03" --query 'Subnets[].SubnetId'
aws ec2 describe-internet-gateways --filters "Name=tag:Day,Values=day03" --query 'InternetGateways[].InternetGatewayId'
aws ec2 describe-route-tables --filters "Name=tag:Day,Values=day03" --query 'RouteTables[].RouteTableId'
```