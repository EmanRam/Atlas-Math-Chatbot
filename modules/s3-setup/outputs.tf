############################
# Terraform Outputs S3 Setup
# Student: isb-user-25xbvh
############################

output "bucket_name" {
  description = "Name of the created S3 bucket"
  value       = var.bucket_name
}

output "bucket_arn" {
  description = "ARN of the created S3 bucket"
  value       = "arn:aws:s3:::${var.bucket_name}"
}

output "bucket_region" {
  description = "Region where the bucket was created"
  value       = var.region
}

output "dataset_train_s3_path" {
  description = "S3 path of the training dataset"
  value       = "s3://${var.bucket_name}/dataset/raw/atlas-math-train.jsonl"
}

output "dataset_val_s3_path" {
  description = "S3 path of the validation dataset"
  value       = "s3://${var.bucket_name}/dataset/raw/atlas-math-val.jsonl"
}

output "dataset_test_s3_path" {
  description = "S3 path of the test dataset"
  value       = "s3://${var.bucket_name}/dataset/raw/atlas-math-test.jsonl"
}

output "pyspark_script_s3_path" {
  description = "S3 path of the PySpark preprocessing script"
  value       = "s3://${var.bucket_name}/scripts/25xbvh_preprocessing.py"
}

output "processed_output_path" {
  description = "S3 path where processed data will be saved by EMR"
  value       = "s3://${var.bucket_name}/dataset/processed/"
}
