# Express on AWS Elastic Beanstalk (Terraform)

Deploys a basic Express app to a single-instance Elastic Beanstalk environment.

## What gets created

- VPC with one public subnet, internet gateway and route table
- S3 bucket holding the zipped app
- IAM roles and instance profile for Elastic Beanstalk
- Elastic Beanstalk application, application version and environment (Amazon Linux 2023, Node.js)

## Layout

| Path | Purpose |
|---|---|
| `app/` | Express app (`/` and `/health`) |
| `main.tf` | S3, IAM and Elastic Beanstalk |
| `network.tf` | VPC and networking |
| `variables.tf` | Input variables |
| `outputs.tf` | App URL |
| `versions.tf` | Terraform and provider versions |
| `backend.tf` | Remote state in S3 |
| `backend.tfvars.example` | Template for the state bucket settings |

## Prerequisites

- Terraform 1.11 or later
- AWS CLI with credentials configured
- Permission to manage Elastic Beanstalk, EC2, S3 and IAM
- Read and write access to an S3 bucket for state
- Node.js, only to run the app locally

## State

State is stored in S3 with a lock file. The bucket details are kept out of Git:

```bash
cp backend.tfvars.example backend.tfvars   # then edit it
```

The bucket region is independent of the app's `region` variable. Enabling versioning on the bucket is recommended, so that earlier state can be recovered.

## Deploy

```bash
terraform init -backend-config=backend.tfvars
terraform plan
terraform apply
curl "$(terraform output -raw url)/health"
```

## Variables

| Name | Default | Description |
|---|---|---|
| `region` | `us-east-1` | Region for the app |
| `app_name` | `express-demo` | Prefix for resource names |
| `instance_type` | `t3.micro` | EC2 instance type |
| `node_version` | `24` | Node.js major version |

Override with, for example, `terraform apply -var="region=us-east-2"`.

## Update the app

Edit files in `app/`, then run `terraform apply`. A new application version is uploaded and deployed.

## Run locally

```bash
cd app
npm install
npm start   # http://localhost:8080
```

## Destroy

```bash
terraform destroy
```

This removes the resources above. The state bucket is not managed by this project and is kept.

## Notes

- The instance and its public IP are billed while running, unless covered by free tier or credits.
- The app is served over HTTP only. HTTPS needs a certificate, usually on a load balancer.
