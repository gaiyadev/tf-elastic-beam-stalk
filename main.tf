data "aws_caller_identity" "current" {}

# Latest Amazon Linux 2023 platform for the chosen Node.js version
data "aws_elastic_beanstalk_solution_stack" "node" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Node\\.js ${var.node_version}$"
}

# ---------- App bundle ----------

data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/app"
  output_path = "${path.module}/build/app.zip"
  excludes    = ["node_modules"] # Beanstalk runs npm install on the instance
}

resource "aws_s3_bucket" "app" {
  bucket        = "${var.app_name}-${data.aws_caller_identity.current.account_id}-${var.region}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "app" {
  bucket                  = aws_s3_bucket.app.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "app" {
  bucket = aws_s3_bucket.app.id
  key    = "app-${data.archive_file.app.output_md5}.zip"
  source = data.archive_file.app.output_path
}

# ---------- IAM ----------

# Role used by the EC2 instances
resource "aws_iam_role" "ec2" {
  name = "${var.app_name}-eb-ec2"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ec2" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${var.app_name}-eb-ec2"
  role = aws_iam_role.ec2.name
}

# Role used by the Elastic Beanstalk service itself
resource "aws_iam_role" "service" {
  name = "${var.app_name}-eb-service"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
      Condition = { StringEquals = { "sts:ExternalId" = "elasticbeanstalk" } }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "service" {
  for_each = toset([
    "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth",
    "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy",
  ])

  role       = aws_iam_role.service.name
  policy_arn = each.value
}

# ---------- Elastic Beanstalk ----------

resource "aws_elastic_beanstalk_application" "app" {
  name = var.app_name
}

resource "aws_elastic_beanstalk_application_version" "app" {
  name        = "v-${data.archive_file.app.output_md5}"
  application = aws_elastic_beanstalk_application.app.name
  bucket      = aws_s3_bucket.app.id
  key         = aws_s3_object.app.key

  lifecycle {
    create_before_destroy = true
  }
}

locals {
  settings = {
    "aws:ec2:vpc" = {
      VPCId                    = aws_vpc.app.id
      Subnets                  = aws_subnet.public.id
      AssociatePublicIpAddress = "true"
    }
    "aws:autoscaling:launchconfiguration" = {
      IamInstanceProfile = aws_iam_instance_profile.ec2.name
      InstanceType       = var.instance_type
      DisableIMDSv1      = "true"
    }
    "aws:elasticbeanstalk:environment" = {
      EnvironmentType = "SingleInstance" # no load balancer, cheapest option
      ServiceRole     = aws_iam_role.service.arn
    }
    "aws:elasticbeanstalk:healthreporting:system" = {
      SystemType = "enhanced"
    }
    "aws:elasticbeanstalk:application" = {
      "Application Healthcheck URL" = "/health"
    }
    "aws:elasticbeanstalk:application:environment" = {
      NODE_ENV = "production"
    }
  }
}

resource "aws_elastic_beanstalk_environment" "env" {
  name                = "${var.app_name}-env"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.node.name
  version_label       = aws_elastic_beanstalk_application_version.app.name

  dynamic "setting" {
    for_each = merge([
      for namespace, options in local.settings : {
        for name, value in options : "${namespace}/${name}" => {
          namespace = namespace
          name      = name
          value     = value
        }
      }
    ]...)

    content {
      namespace = setting.value.namespace
      name      = setting.value.name
      value     = setting.value.value
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.ec2,
    aws_iam_role_policy_attachment.service,
    aws_route_table_association.public, # instance needs internet access to boot
  ]
}
