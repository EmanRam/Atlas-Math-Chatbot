#############################
# Terraform Outputs EMR Setup
# Student: isb-user-25xbvh
#############################

output "emr_cluster_id" {
  description = "The ID of the EMR cluster — use this to monitor the job in AWS Console"
  value       = aws_emr_cluster.cluster_25xbvh_emr.id
}

output "emr_cluster_name" {
  description = "The name of the EMR cluster"
  value       = aws_emr_cluster.cluster_25xbvh_emr.name
}

output "emr_master_public_dns" {
  description = "Public DNS of the EMR master node — use this to SSH if needed"
  value       = aws_emr_cluster.cluster_25xbvh_emr.master_public_dns
}

output "emr_log_uri" {
  description = "S3 path where EMR logs are stored"
  value       = aws_emr_cluster.cluster_25xbvh_emr.log_uri
}

output "processed_output_path" {
  description = "S3 path where processed data will be saved"
  value       = "s3://${var.bucket_name}/dataset/processed/"
}
