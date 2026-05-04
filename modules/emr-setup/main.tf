#############################
# Terraform Main EMR Setup
# Student: isb-user-25xbvh
#############################

resource "aws_emr_cluster" "cluster_25xbvh_emr" {
  name          = "25xbvh-emr"
  release_label = "emr-6.15.0"
  applications  = ["Spark", "Hadoop"]
  service_role  = aws_iam_role.emr_service_role.arn
  log_uri       = "s3://${var.bucket_name}/emr-logs/"
  
  # Bootstrap Action - Initial setup
  bootstrap_action {
    name = "Install Python Dependencies"
    path = "s3://${var.bucket_name}/scripts/bootstrap.sh"
  }
  
  master_instance_group {
    name           = "25xbvh-emr-master"
    instance_type  = var.master_instance_type
    instance_count = 1
    ebs_config {
      size                 = 32
      type                 = "gp2"
      volumes_per_instance = 1
    }
  }
  
  core_instance_group {
    name           = "25xbvh-emr-core"
    instance_type  = var.core_instance_type
    instance_count = var.core_instance_count
    ebs_config {
      size                 = 32
      type                 = "gp2"
      volumes_per_instance = 1
    }
  }
  
  ec2_attributes {
    key_name          = var.key_pair_name
    instance_profile  = aws_iam_instance_profile.emr_ec2_profile.arn
    subnet_id         = var.subnet_id
  }
  
  configurations_json = jsonencode([
    {
      Classification = "spark"
      Properties = {
        "maximizeResourceAllocation" = "true"
      }
    },
    {
      Classification = "spark-defaults"
      Properties = {
        "spark.sql.shuffle.partitions" = "200"
        "spark.executor.memory"        = "4g"
        "spark.driver.memory"          = "4g"
        "spark.dynamicAllocation.enabled" = "true"
      }
    }
  ])
  
  keep_job_flow_alive_when_no_steps = true
  
  # Step 0: S3 connection verification
  step {
    name              = "00-test-s3-connection"
    action_on_failure = "TERMINATE_CLUSTER"
  
    hadoop_jar_step {
      jar = "command-runner.jar"
      args = [
        "bash",
        "-c",
        "curl -I https://s3.ca-central-1.amazonaws.com && echo 'S3 reachable' || echo 'S3 NOT reachable'"
      ]
    }
  }

  # Step 1: Install dependencies with verification
  step {
    name              = "01-install-dependencies"
    action_on_failure = "TERMINATE_CLUSTER"
    
    hadoop_jar_step {
      jar = "command-runner.jar"
      args = [
        "bash",
        "-c",
        "pip3 install --user pandas numpy scikit-learn boto3 && python3 -c 'import pandas, numpy, sklearn, boto3; print(\"All dependencies installed successfully\")'"
      ]
    }
  }
  
  # Step 2: Data preprocessing (depends on step 1)
  step {
    name              = "02-data-preprocessing"
    action_on_failure = "TERMINATE_CLUSTER"
    
    hadoop_jar_step {
      jar = "command-runner.jar"
      args = [
        "spark-submit",
        "--deploy-mode", "cluster",
        "--executor-memory", "3g",
        "--driver-memory", "3g",
        "s3://${var.bucket_name}/scripts/25xbvh_preprocessing.py"
      ]
    }
  }
  
  tags = {
    Name    = "25xbvh-emr"
    Project = "CISC886"
    Student = "25xbvh"
  }
}
