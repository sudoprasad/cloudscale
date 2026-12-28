terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "5.100.0"
    }
  }
}
variable "account" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account))
    error_message = "Use your intended 12 digit AWS lab account ID."
  }
}
variable "ssh_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.ssh_cidr)) && endswith(var.ssh_cidr, "/32")
    error_message = "Use one public IPv4 address with /32."
  }
}
variable "subnet_id" { type = string }
variable "key_path" { type = string }
provider "aws" {
  region              = "ap-south-1"
  allowed_account_ids = [var.account]
  default_tags {
    tags = { Project = "CloudScaleLab" }
  }
}
data "aws_subnet" "demo" { id = var.subnet_id }
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}
resource "aws_key_pair" "lab" {
  key_name_prefix = "cloudscale-lab-"
  public_key      = file(pathexpand(var.key_path))
}
resource "aws_security_group" "lab" {
  name_prefix = "cloudscale-lab-"
  vpc_id      = data.aws_subnet.demo.vpc_id
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_ecr_repository" "lab" {
  name                 = "cloudscale-results-lab"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
}
resource "aws_instance" "lab" {
  ami                                  = data.aws_ami.ubuntu.id
  instance_type                        = "t3.small"
  subnet_id                            = var.subnet_id
  associate_public_ip_address          = true
  vpc_security_group_ids               = [aws_security_group.lab.id]
  key_name                             = aws_key_pair.lab.key_name
  instance_initiated_shutdown_behavior = "terminate"
  credit_specification { cpu_credits = "standard" }
  metadata_options { http_tokens = "required" }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 12
    delete_on_termination = true
    encrypted             = true
  }
  user_data = <<-BOOT
    #!/bin/bash
    set -eu
    shutdown -P +90 'CloudScale lab expiry'
    export DEBIAN_FRONTEND=noninteractive
    apt-get -o Acquire::Retries=3 update
    apt-get -o Acquire::Retries=3 install -y docker.io docker-compose-v2
    systemctl enable --now docker
  BOOT
  tags      = { Name = "cloudscale-lab" }
}
output "ip" { value = aws_instance.lab.public_ip }
output "instance" { value = aws_instance.lab.id }
output "repository" { value = aws_ecr_repository.lab.repository_url }
