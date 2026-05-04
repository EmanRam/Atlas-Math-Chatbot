# ============================================================
# CISC 886 — Atlas Math Chatbot Deployment
# Sections 6 & 7: EC2 + Ollama + OpenWebUI
# ============================================================

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ============================================================
# DATA SOURCES — reference your existing VPC (25xbvh-vpc)
# ============================================================

data "aws_vpc" "main" {
  id = var.vpc_id
}

data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.main.id]
  }

  filter {
    name   = "tag:Type"
    values = ["public"]
  }
}

# Latest Ubuntu 22.04 LTS AMI (official Canonical)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ============================================================
# SECURITY GROUP
# ============================================================

resource "aws_security_group" "atlas_sg" {
  name        = "atlas-math-sg"
  description = "Security group for Atlas Math chatbot EC2 instance"
  vpc_id      = data.aws_vpc.main.id

  # SSH access
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Ollama API (Section 6 — curl test)
  ingress {
    description = "Ollama API"
    from_port   = 11434
    to_port     = 11434
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # OpenWebUI (Section 7 — browser interface)
  ingress {
    description = "OpenWebUI"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "atlas-math-sg"
    Project = "CISC886"
  }
}

# ============================================================
# IAM ROLE — allows EC2 to read from S3
# ============================================================

resource "aws_iam_role" "ec2_s3_role" {
  name = "atlas-math-ec2-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = {
    Project = "CISC886"
  }
}

resource "aws_iam_role_policy" "s3_read_policy" {
  name = "atlas-math-s3-read"
  role = aws_iam_role.ec2_s3_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:GetObject",
        "s3:ListBucket"
      ]
      Resource = [
        "arn:aws:s3:::${var.s3_bucket_name}",
        "arn:aws:s3:::${var.s3_bucket_name}/*"
      ]
    }]
  })
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "atlas-math-ec2-profile"
  role = aws_iam_role.ec2_s3_role.name
}

# ============================================================
# EC2 INSTANCE
# g4dn.xlarge = 4 vCPU, 16 GB RAM, 1x NVIDIA T4 GPU (16 GB VRAM)
# Recommended in the project resource guide for sub-10B models
# ============================================================

resource "aws_instance" "atlas_ec2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = tolist(data.aws_subnets.public.ids)[0]
  vpc_security_group_ids      = [aws_security_group.atlas_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_profile.name
  key_name                    = var.key_pair_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 50   # GB — enough for model + Docker images
    volume_type = "gp3"
  }

  # --------------------------------------------------------
  # USER DATA — runs once on first boot
  # This script covers ALL of Section 6 and Section 7
  # --------------------------------------------------------
  user_data = <<-EOF
    #!/bin/bash
    set -e
    exec > /var/log/atlas-setup.log 2>&1

    echo "=== [1/6] System update ==="
    apt-get update -y
    apt-get install -y curl unzip docker.io awscli

    # Enable Docker so it starts on reboot
    systemctl enable docker
    systemctl start docker
    usermod -aG docker ubuntu

    echo "=== [2/6] Install Ollama ==="
    curl -fsSL https://ollama.com/install.sh | sh

    # Enable Ollama as a systemd service (auto-start on reboot)
    systemctl enable ollama
    systemctl start ollama

    echo "=== [3/6] Download model from S3 ==="
    mkdir -p /home/ubuntu/models
    aws s3 cp s3://${var.s3_bucket_name}/models/${var.gguf_filename} \
      /home/ubuntu/models/${var.gguf_filename}

    echo "=== [4/6] Download Modelfile from S3 ==="
    aws s3 cp s3://${var.s3_bucket_name}/models/Modelfile \
      /home/ubuntu/models/Modelfile

    echo "=== [5/6] Register model with Ollama ==="
    # Wait for Ollama to be ready
    sleep 10
    cd /home/ubuntu/models
    ollama create atlas-math -f Modelfile

    echo "=== [6/6] Install OpenWebUI (Section 7) ==="
    # --restart always ensures it starts on server reboot (required by deliverable)
    docker run -d \
      --network=host \
      -e OLLAMA_BASE_URL=http://localhost:11434 \
      -v open-webui:/app/backend/data \
      --name open-webui \
      --restart always \
      ghcr.io/open-webui/open-webui:main

    echo "=== Setup complete ==="
    echo "Ollama API : http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):11434"
    echo "OpenWebUI  : http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):8080"
  EOF

  tags = {
    Name    = "atlas-math-chatbot"
    Project = "CISC886"
    Section = "6-and-7"
  }
}
