variable "region" {
  type    = string
  default = "us-east-1"
}

variable "app_name" {
  type    = string
  default = "express-demo"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "node_version" {
  type    = string
  default = "24"
}
