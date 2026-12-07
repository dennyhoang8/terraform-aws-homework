# AWS infrastructure with Terraform

The configuration creates a VPC with one public and one private subnet in each of two Availability Zones. Each public subnet hosts an Apache EC2 server with a public IPv4 address. An internet-facing Application Load Balancer forwards HTTP requests to the two servers. A single-AZ RDS MySQL instance uses a subnet group spanning both private subnets. Its security group accepts TCP 3306 from the web security group only. The web security group accepts TCP 80 from anywhere over IPv4.

## Local verification

Install Terraform 1.7 or newer. Run these commands from the project directory.

```powershell
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform test
```

The Terraform tests use a mocked AWS provider and check subnet routing, instance names and placement, load balancer targets, database security, and the required Terraform outputs. They create no AWS resources.

## Deploy and capture live evidence

Configure the AWS CLI and Terraform for the same AWS account and profile. The default region is `us-east-1`. Use a distinct project name for each deployment in the same account and region. RDS manages the database password in AWS Secrets Manager.

```powershell
aws sts get-caller-identity
terraform init
terraform plan -var="instance1_name=web-server-1" -var="instance2_name=web-server-2" -out=homework.tfplan
terraform apply homework.tfplan
```

After a successful apply, run the following from PowerShell. If you customize the project name or region, use the same settings in the AWS CLI commands.

```powershell
terraform output | Tee-Object -FilePath verification-live.log

$ip1 = terraform output -raw instance1_public_ip
$ip2 = terraform output -raw instance2_public_ip
$alb = terraform output -raw load_balancer_endpoint
$tg = terraform output -raw target_group_arn

curl.exe -fsS --retry 8 "http://$ip1/" | Tee-Object -FilePath verification-live.log -Append
curl.exe -fsS --retry 8 "http://$ip2/" | Tee-Object -FilePath verification-live.log -Append

aws elbv2 wait target-in-service --target-group-arn $tg --region us-east-1
aws elbv2 describe-target-health --target-group-arn $tg --region us-east-1 --query "TargetHealthDescriptions[].{Instance:Target.Id,Port:Target.Port,State:TargetHealth.State}" --output table | Tee-Object -FilePath verification-live.log -Append
1..10 | ForEach-Object { curl.exe -fsS "http://$alb/" } | Tee-Object -FilePath verification-live.log -Append

aws rds describe-db-instances --db-instance-identifier terraform-hw-mysql --region us-east-1 --query "DBInstances[0].{Engine:Engine,State:DBInstanceStatus,Public:PubliclyAccessible,Endpoint:Endpoint,SubnetGroup:DBSubnetGroup.Subnets[].{Id:SubnetIdentifier,AZ:SubnetAvailabilityZone.Name},SecurityGroups:VpcSecurityGroups[].VpcSecurityGroupId}" --output json | Tee-Object -FilePath verification-live.log -Append

$dbGroup = aws rds describe-db-instances --db-instance-identifier terraform-hw-mysql --region us-east-1 --query "DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId" --output text
aws ec2 describe-security-groups --group-ids $dbGroup --region us-east-1 --query "SecurityGroups[0].IpPermissions" --output json | Tee-Object -FilePath verification-live.log -Append
```

Check that both direct IPs return HTTP pages with different backend hostnames. Check that the ALB has two healthy targets and serves responses showing both hostnames. RDS should report MySQL, two subnets in different Availability Zones, and `Public: false`. Its inbound rule should have TCP 3306, a web security group reference, and empty IP ranges. Include the captured output in the report for Canvas.

## Remove AWS resources

Run cleanup even if apply stops partway after creating resources. Reuse any variables supplied at deployment. The database is configured without a final snapshot for this homework.

```powershell
terraform destroy -var="instance1_name=web-server-1" -var="instance2_name=web-server-2"
terraform state list
```

Keep the destroy summary as evidence and verify the state list has no resources. Commit the source and provider lock file. Keep AWS credentials, Terraform state, saved plans, and live command logs local.
