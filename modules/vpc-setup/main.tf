# VPC, Subnets, Internet Gateway, Route Tables, Security Groups

terraform {
  required_version = ">= 1.3.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Provider
provider "aws" {
  region = var.aws_region
}

# Variables
variable "aws_region" {
  description = "AWS region to deploy all resources"
  type        = string
  default     = "ca-central-1" 
}

variable "netid" {
  description = "My Queen's netID — used as a prefix for all resource names"
  type        = string
  default     = "25xbvh" 
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (EC2)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet (EMR)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "az" {
  description = "Availability zone to use for both subnets"
  type        = string
  default     = "ca-central-1a"
}

# VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true   # required for EMR and EC2 hostname resolution
  enable_dns_hostnames = true   # gives EC2 a public DNS name alongside its public IP

  tags = {
    Name    = "${var.netid}-vpc"
    Project = "CISC886"
    NetID   = var.netid
  }
}

# Internet Gateway
# Attached to the VPC so resources in the public subnet can send and receive traffic from the public internet.
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.netid}-igw"
    Project = "CISC886"
  }
}

# SUBNETS

# Public subnet: EC2 instance lives here.
# Auto-assigns a public IPv4 address to any instance launched, so EC2 is reachable by SSH, Ollama API, and OpenWebUI.
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = var.az
  map_public_ip_on_launch = true # equivalent to "auto-assign public IP" in console

  tags = {
    Name    = "${var.netid}-subnet-public"
    Project = "CISC886"
    Type    = "public"
  }
}

# Private subnet — EMR cluster lives here.
# No public IPs. Only reachable from within the VPC (i.e. from EC2).
# Outbound traffic to S3 goes through a NAT Gateway (optional) or
# through an S3 VPC Gateway Endpoint (free, preferred).
resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.private_subnet_cidr
  availability_zone       = var.az
  map_public_ip_on_launch = false

  tags = {
    Name    = "${var.netid}-subnet-private"
    Project = "CISC886"
    Type    = "private"
  }
}

# =============================================================
# ROUTE TABLES
# =============================================================

# Public route table — sends all internet-bound traffic through IGW.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name    = "${var.netid}-rt-public"
    Project = "CISC886"
  }
}

# Associate the public route table with the public subnet.
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Private route table — no IGW route, so no direct internet access.
# Stays isolated; only routes within the VPC are available by default.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.netid}-rt-private"
    Project = "CISC886"
  }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# =============================================================
# ELASTIC IP — required for NAT Gateway
# =============================================================
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name    = "${var.netid}-eip-nat"
    Project = "CISC886"
  }
}

# =============================================================
# NAT GATEWAY
# Must live in the PUBLIC subnet.
# Allows EMR (private subnet) to reach internet for pip installs.
# Blocks all inbound traffic — outbound only.
# =============================================================
resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  tags = {
    Name    = "${var.netid}-nat"
    Project = "CISC886"
  }

  depends_on = [aws_internet_gateway.igw]
}

# =============================================================
# NAT ROUTE — private subnet outbound goes through NAT
# =============================================================
resource "aws_route" "private_nat" {
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat.id
}

# =============================================================
# S3 VPC GATEWAY ENDPOINT
# Allows EMR (in the private subnet) to reach S3 without
# needing a NAT Gateway. Traffic stays inside AWS — faster,
# free, and more secure than routing through the internet.
# =============================================================
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.public.id,
    aws_route_table.private.id,
  ]

  tags = {
    Name    = "${var.netid}-vpce-s3"
    Project = "CISC886"
  }
}

# =============================================================
# SECURITY GROUP — EC2 (q1abc-sg-ec2)
# Attached to the EC2 instance running Ollama and OpenWebUI.
# =============================================================
resource "aws_security_group" "ec2" {
  name        = "${var.netid}-sg-ec2"
  description = "EC2 instance: Ollama (:11434) and OpenWebUI (:3000)"
  vpc_id      = aws_vpc.main.id

  # ── INBOUND ──────────────────────────────────────────────
  # Exposing port 22 to the world invites brute-force attacks.
  ingress {
    description = "SSH opens to all"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Ollama REST API open to all IPs.
  # Required so OpenWebUI (running on the same instance) and any
  # external client can reach the model inference endpoint.
  ingress {
    description = "Ollama API - model inference endpoint"
    from_port   = 11434
    to_port     = 11434
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # OpenWebUI browser interface open to all IPs.
  # Required so users and graders can access the chatbot from a browser.
  ingress {
    description = "OpenWebUI - browser chat interface"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

    ingress {
    description = "Jupyter Notebook - fine-tuning and data exploration"
    from_port   = 8888
    to_port     = 8888
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # ── OUTBOUND ─────────────────────────────────────────────
  # Allow all outbound traffic so EC2 can:
  #   - Pull packages from apt / pip
  #   - Download the GGUF model from S3
  #   - Communicate with EMR inside the VPC
  egress {
    description = "All outbound traffic allowed"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.netid}-sg-ec2"
    Project = "CISC886"
  }
}

# =============================================================
# SECURITY GROUP — EMR 
# Attached to the EMR master and core nodes.
# Lives in the private subnet — no public internet inbound.
# =============================================================
resource "aws_security_group" "emr" {
  name        = "${var.netid}-sg-emr"
  description = "EMR cluster: PySpark preprocessing in private subnet"
  vpc_id      = aws_vpc.main.id

  # ── INBOUND ──────────────────────────────────────────────
  # Allow all traffic from the EC2 security group.
  # EC2 needs to submit Spark Steps to the EMR master node
  # and monitor job progress — both go through this rule.
  ingress {
    description     = "All traffic from EC2 instance (job submission and monitoring)"
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.ec2.id]
  }

  # SSH from developer IP for direct EMR master node access
  # (log inspection, debugging failed Spark jobs).
  ingress {
    description = "SSH for EMR debugging"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Spark requires unrestricted internal communication between
  # master and core nodes for task scheduling and data shuffling.
  ingress {
    description = "Spark internal communication between EMR nodes"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true # allows traffic from other instances in this same SG
  }

  # ── OUTBOUND ─────────────────────────────────────────────
  # HTTPS to reach S3 (via the VPC Gateway Endpoint — stays inside AWS).
  # Used to read raw data and write processed output.
  egress {
    description = "HTTPS to S3 via VPC endpoint"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Spark shuffles data between nodes on ephemeral high ports.
  # Unrestricted internal egress is required for this to work.
  egress {
    description = "Spark internal data shuffle between nodes"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  tags = {
    Name    = "${var.netid}-sg-emr"
    Project = "CISC886"
  }
}

resource "aws_security_group" "emr_service_access" {
  name        = "${var.netid}-sg-emr-service"
  description = "EMR service access SG - required for private subnet clusters"
  vpc_id      = aws_vpc.main.id

  # AWS EMR manager communicates with cluster on port 9443
  ingress {
    description     = "EMR service access from master node"
    from_port       = 9443
    to_port         = 9443
    protocol        = "tcp"
    security_groups = [aws_security_group.emr.id]
  }

  egress {
    description = "All outbound allowed"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.netid}-sg-emr-service"
    Project = "CISC886"
  }
}


# =============================================================
# OUTPUTS
# Printed after `terraform apply` — copy these into your report.
# =============================================================
output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "Public subnet ID (EC2 goes here)"
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "Private subnet ID (EMR goes here)"
  value       = aws_subnet.private.id
}

output "internet_gateway_id" {
  description = "Internet Gateway ID"
  value       = aws_internet_gateway.igw.id
}

output "sg_ec2_id" {
  description = "Security Group ID for EC2"
  value       = aws_security_group.ec2.id
}

output "sg_emr_id" {
  description = "Security Group ID for EMR"
  value       = aws_security_group.emr.id
}

output "s3_vpc_endpoint_id" {
  description = "S3 VPC Gateway Endpoint ID"
  value       = aws_vpc_endpoint.s3.id
}

output "sg_emr_service_id" {
  description = "Security Group ID for EMR Service Access (required for private subnet)"
  value       = aws_security_group.emr_service_access.id
}

output "nat_gateway_id" {
  description = "NAT Gateway ID"
  value       = aws_nat_gateway.nat.id
}
