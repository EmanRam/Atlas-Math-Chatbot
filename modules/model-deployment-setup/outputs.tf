# ============================================================
# outputs.tf — Values printed after terraform apply
# ============================================================

output "ec2_public_ip" {
  description = "Public IP of your EC2 instance"
  value       = aws_instance.atlas_ec2.public_ip
}

output "ec2_instance_id" {
  description = "EC2 instance ID (for the report)"
  value       = aws_instance.atlas_ec2.id
}

output "ami_id" {
  description = "AMI ID used (Ubuntu 22.04 LTS) — required for Section 6 report"
  value       = data.aws_ami.ubuntu.id
}

output "ami_name" {
  description = "AMI name — required for Section 6 report"
  value       = data.aws_ami.ubuntu.name
}

output "instance_type" {
  description = "EC2 instance type — required for Section 6 report"
  value       = aws_instance.atlas_ec2.instance_type
}

output "ollama_api_url" {
  description = "Ollama API endpoint (use this for curl test in Section 6)"
  value       = "http://${aws_instance.atlas_ec2.public_ip}:11434"
}

output "openwebui_url" {
  description = "OpenWebUI browser URL (Section 7)"
  value       = "http://${aws_instance.atlas_ec2.public_ip}:8080"
}

output "ssh_command" {
  description = "SSH command to connect to your instance"
  value       = "ssh -i ~/.ssh/${var.key_pair_name}.pem ubuntu@${aws_instance.atlas_ec2.public_ip}"
}
