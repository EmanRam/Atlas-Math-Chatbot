##############################
# Terraform Variables S3 Setup
# Student: isb-user-25xbvh
##############################

variable "region" {
  description = "AWS region for the S3 bucket"
  type        = string
  default     = "ca-central-1"
}

variable "bucket_name" {
  description = "Name of the S3 bucket"
  type        = string
  default     = "25xbvh-bucket-project"
}

variable "dataset_local_path" {
  description = "Local path to the atlas-math-sets dataset folder"
  type        = string
  default     = "/home/sherouk/Downloads/atlas-math-sets"
}
