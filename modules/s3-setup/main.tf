###############################################################
# Terraform S3 Setup (Bucket + Dataset Upload + Scripts Upload)
# Student: isb-user-25xbvh
# Region:  ca-central-1
###############################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  required_version = ">= 1.3.0"
}

provider "aws" {
  region = var.region
}

# -------------------
# 1. Folder Structure
# -------------------

resource "aws_s3_object" "folder_dataset_raw" {
  bucket  = var.bucket_name
  key     = "dataset/raw/"
  content = ""
}

resource "aws_s3_object" "folder_dataset_processed" {
  bucket  = var.bucket_name
  key     = "dataset/processed/"
  content = ""
}

resource "aws_s3_object" "folder_dataset_eda" {
  bucket  = var.bucket_name
  key     = "dataset/eda/"
  content = ""
}

resource "aws_s3_object" "folder_model_base" {
  bucket  = var.bucket_name
  key     = "model/base/"
  content = ""
}

resource "aws_s3_object" "folder_model_finetuned" {
  bucket  = var.bucket_name
  key     = "model/finetuned/"
  content = ""
}

resource "aws_s3_object" "folder_scripts" {
  bucket  = var.bucket_name
  key     = "scripts/"
  content = ""
}

resource "aws_s3_object" "folder_emr_logs" {
  bucket  = var.bucket_name
  key     = "emr-logs/"
  content = ""
}

# -----------------------
# 2. Upload Dataset Files
# -----------------------
# Upload the 3 atlas-math-sets JSONL files from local machine
# to the dataset/raw/ folder in S3

resource "aws_s3_object" "dataset_train" {
  bucket = var.bucket_name
  key    = "dataset/raw/atlas-math-train.jsonl"
  source = "${var.dataset_local_path}/atlas-math-train.jsonl"
  etag   = filemd5("${var.dataset_local_path}/atlas-math-train.jsonl")

  # etag ensures Terraform re-uploads if file content changes
}

resource "aws_s3_object" "dataset_val" {
  bucket = var.bucket_name
  key    = "dataset/raw/atlas-math-val.jsonl"
  source = "${var.dataset_local_path}/atlas-math-val.jsonl"
  etag   = filemd5("${var.dataset_local_path}/atlas-math-val.jsonl")
}

resource "aws_s3_object" "dataset_test" {
  bucket = var.bucket_name
  key    = "dataset/raw/atlas-math-test.jsonl"
  source = "${var.dataset_local_path}/atlas-math-test.jsonl"
  etag   = filemd5("${var.dataset_local_path}/atlas-math-test.jsonl")
}

# ----------------------
# 3. Upload PySpark Code
# ----------------------
# Upload the PySpark script so EMR can access it
# during the cluster step execution

resource "aws_s3_object" "pyspark_script" {
  bucket = var.bucket_name
  key    = "scripts/25xbvh_preprocessing.py"
  source = "${path.module}/25xbvh_preprocessing.py"
  etag   = filemd5("${path.module}/25xbvh_preprocessing.py")
}

# ----------------------
# 4. Upload Bootstrap Code
# ----------------------
# Upload the bootstrap script so EMR can access it

resource "aws_s3_object" "bootstrap_script" {
  bucket = var.bucket_name
  key    = "scripts/bootstrap.sh"
  source = "${path.module}/bootstrap.sh"
  etag   = filemd5("${path.module}/bootstrap.sh")
}

# --------------------------
# 5. Upload Fine-Tuning Script
# --------------------------
# Upload the Python fine-tuning script for GPU EC2 instance

resource "aws_s3_object" "finetune_script" {
  bucket = var.bucket_name
  key    = "scripts/finetune.py"
  source = "${path.module}/finetune.py"
  etag   = filemd5("${path.module}/finetune.py")
}
