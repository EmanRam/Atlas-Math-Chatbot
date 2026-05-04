###############################
# Terraform Variables EMR Setup
# Student: isb-user-25xbvh
###############################

variable "region" {
  description = "AWS region — must match S3 bucket region"
  type        = string
  default     = "ca-central-1"
}

variable "bucket_name" {
  description = "S3 bucket name — must already exist (created by s3-setup)"
  type        = string
  default     = "25xbvh-bucket-project"
}

variable "key_pair_name" {
  description = "EC2 key pair name for EMR master node SSH access"
  type        = string
  default     = "25xbvh-keypair"
}

variable "master_instance_type" {
  description = "EC2 instance type for EMR master node"
  type        = string
  default     = "m4.large"
  # m5.xlarge = 4 vCPU, 16GB RAM — sufficient for job coordination
}

variable "core_instance_type" {
  description = "EC2 instance type for EMR core (worker) nodes"
  type        = string
  default     = "m4.large"
  # m5.xlarge = 4 vCPU, 16GB RAM — good balance of cost and performance
}

variable "core_instance_count" {
  description = "Number of core (worker) nodes in the EMR cluster"
  type        = number
  default     = 2
  # 2 workers is sufficient for preprocessing on this dataset size
}

variable "subnet_id" {
  description = "Subnet ID from 25xbvh-vpc"
  type        = string
}

variable "security_group_id" {
  description = "Security group ID from 25xbvh-vpc"
  type        = string
}

variable "service_access_sg_id" {
  description = "Service Access Security Group ID from 25xbvh-vpc (REQUIRED for private subnet)"
  type        = string
}
