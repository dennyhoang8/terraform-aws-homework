# AWS infrastructure with Terraform

This project deploys a VPC in `us-east-1` with one public and one private subnet in each of two Availability Zones. Each public subnet hosts an Apache EC2 server with a public IPv4 address. An internet-facing Application Load Balancer forwards HTTP requests to both servers. A single-AZ Amazon RDS MySQL instance uses a subnet group that spans both private subnets. The web security group allows TCP port 80 from anywhere over IPv4. The database security group allows TCP port 3306 only from the web security group. RDS manages the database password in AWS Secrets Manager.

## Verification results

| Check | Observed result |
| --- | --- |
| Terraform plan | 30 to add, 0 to change, 0 to destroy |
| Terraform apply | 30 resources added |
| EC2 web servers | Both public IPs returned HTTP 200 and displayed different backend hostnames |
| Application Load Balancer | Eight requests returned HTTP 200, with four responses from each backend |
| Target health | Both EC2 instances were healthy on port 80 |
| RDS MySQL | Available, publicly inaccessible, and configured with private subnets in `us-east-1a` and `us-east-1b` |
| Security groups | Public IPv4 HTTP access on port 80 and MySQL access on port 3306 limited to the web security group |
| Cleanup | All 30 resources were destroyed, and `terraform state list` returned no resources |

[GitHub Actions](https://github.com/dennyhoang8/terraform-aws-homework/actions/runs/47920445567/job/146981699512) also passed Terraform validation and all three mocked infrastructure tests.

## Run local checks

Install Terraform 1.7 or newer and run these commands from the project directory:

```powershell
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform test
```

The mocked tests check subnet routing, EC2 instance names and placement, load balancer configuration, database security, and Terraform output references. They create no AWS resources.

## Deploy

Configure the AWS CLI and Terraform to use the same AWS account and profile. The commands below use the default region and project name, `us-east-1` and `terraform-hw`. If you change them, use the same values in the verification and cleanup commands.

```powershell
aws sts get-caller-identity --region us-east-1 --no-cli-pager
terraform init
terraform plan '-var=instance1_name=web-server-1' '-var=instance2_name=web-server-2' '-out=homework.tfplan'
```

Review the plan before applying it:

```powershell
terraform apply .\homework.tfplan
```

## Capture live evidence

After the deployment finishes, run these commands from the project directory in PowerShell:

```powershell
terraform output | Tee-Object -FilePath verification-live.log

$ip1 = terraform output -raw instance1_public_ip
$ip2 = terraform output -raw instance2_public_ip
$alb = terraform output -raw load_balancer_endpoint
$tg = terraform output -raw target_group_arn

aws elbv2 wait target-in-service --target-group-arn "$tg" --region us-east-1 --no-cli-pager

& {
    curl.exe -fsS -w "`nHTTP %{http_code}`n" "http://$ip1/"
    curl.exe -fsS -w "`nHTTP %{http_code}`n" "http://$ip2/"

    aws elbv2 describe-target-health --target-group-arn "$tg" --region us-east-1 --query 'TargetHealthDescriptions[].{Instance:Target.Id,Port:Target.Port,State:TargetHealth.State}' --output table --no-cli-pager

    1..8 | ForEach-Object {
        curl.exe -fsS -w "`nHTTP %{http_code}`n" "http://$alb/"
    }

    aws rds describe-db-instances --db-instance-identifier terraform-hw-mysql --region us-east-1 --query 'DBInstances[0].{Engine:Engine,Status:DBInstanceStatus,Public:PubliclyAccessible,Subnets:DBSubnetGroup.Subnets[].{ID:SubnetIdentifier,AZ:SubnetAvailabilityZone.Name}}' --output json --no-cli-pager

    aws ec2 describe-security-groups --filters 'Name=group-name,Values=terraform-hw-web,terraform-hw-db' --region us-east-1 --query 'SecurityGroups[].{Name:GroupName,ID:GroupId,Ingress:IpPermissions}' --output json --no-cli-pager
} | Tee-Object -FilePath verification-live.log -Append
```

Compare the backend hostnames in the direct EC2 responses with those in the load balancer responses. Confirm both targets are healthy and RDS reports `"Public": false`. The database security group’s port `3306` rule should reference the web security group and list no public CIDR ranges.

## Remove AWS resources

Run cleanup after verification or if an apply stops after creating some resources. Reuse the same variable values you supplied at deployment. The homework database is configured to skip a final snapshot.

```powershell
terraform destroy '-var=instance1_name=web-server-1' '-var=instance2_name=web-server-2'
terraform state list
```

Review the destroy plan before confirming it. Save the final destroy summary for the report and confirm that `terraform state list` prints no resources.

Commit the Terraform source and provider lock file. Keep AWS credentials, Terraform state, saved plans, and live verification logs local.
