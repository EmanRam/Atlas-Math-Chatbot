# ============================================================
# variables.tf — Edit these values before running terraform apply
# ============================================================

variable "aws_region" {
  description = "AWS region where your resources are deployed"
  type        = string
  default     = "ca-central-1"   # Change to match your S3 bucket region
}

variable "vpc_id" {
  description = "Your existing VPC ID (25xbvh-vpc)"
  type        = string
  default     = "vpc-0204b11bae2ec0bab"
}

variable "instance_type" {
  description = "EC2 instance type. g4dn.xlarge has T4 GPU (recommended by project guide)"
  type        = string
  default     = "t2.xlarge"
  # Cheaper CPU-only alternative if GPU budget is a concern:
  # default = "t2.xlarge"  
}

variable "key_pair_name" {
  description = "Name of your existing AWS EC2 key pair for SSH access"
  type        = string
  # Set this to your actual key pair name, e.g. "my-aws-key"
  default = "25xbvh-keypair"
}

variable "s3_bucket_name" {
  description = "Your S3 bucket name where the model is stored"
  type        = string
  default     = "atlas-math-fine-tuned-model"
}

variable "gguf_filename" {
  description = "The exact GGUF filename in your S3 models/ folder"
  type        = string
  default     = "qwen2.5-1.5b-instruct.Q4_K_M.gguf"
}
