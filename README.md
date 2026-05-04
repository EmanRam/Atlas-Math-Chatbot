# Atlas Math Chatbot

> End-to-end infrastructure and deployment of a fine-tuned Qwen2.5-1.5B math chatbot using AWS (VPC, S3, EMR, EC2) with Ollama and OpenWebUI.

---

## Repository Structure

```
.
├── modules/
│   ├── vpc-setup/                 # Network (VPC, subnets, NAT, IGW)
│   ├── s3-setup/                  # Storage + dataset upload
│   ├── emr-setup/                 # PySpark preprocessing cluster
│   └── model-deployment-setup/    # EC2 with Ollama + OpenWebUI
├── scripts/
│   └── fine_tune_notebook.ipynb   # LoRA fine-tuning
└── model/finetuned/               # Destination for GGUF model
    └── qwen2.5-1.5b-instruct.Q4_K_M.gguf
```

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Terraform | >= 1.3.0 | Infrastructure as Code |
| AWS CLI | Latest | AWS authentication |
| Python | >= 3.9 | Local preprocessing (optional) |

**AWS Requirements:**
- IAM user with admin permissions
- EC2 key pair named `25xbvh-keypair`
- Region: `ca-central-1`

---

## Deployment Guide

### Phase 1: Deploy VPC

```bash
cd modules/vpc-setup
terraform init
terraform apply -auto-approve
```

Record the outputs. You'll need these values for the next phases:
- `vpc_id` 
- `private_subnet_id` (for EMR)
- `sg_emr_id` (EMR security group)
- `sg_emr_service_id` (EMR service access security group)

---

### Phase 2: Deploy S3 & Upload Dataset

```bash
cd ../s3-setup
terraform apply -auto-approve
```

---

### Phase 3: Deploy EMR (Preprocessing)

```bash
cd ../emr-setup
```

Create/update `terraform.tfvars` with VPC outputs from Phase 1:

```hcl
# Private subnet ID where EMR cluster will be deployed (from Phase 1 output)
subnet_id = "subnet-094a64ad4a60817d6"

# EMR master/slave security group ID (from Phase 1 output)
security_group_id = "sg-0745cc8cdb31ba9f9"

# EMR service access security group ID (from Phase 1 output)
service_access_sg_id = "sg-0317abe92d8f84267"
```

Then deploy:

```bash
terraform apply -auto-approve
```

> ⏳ Wait approximately **15 minutes** for the cluster to complete.

---

### Phase 4: Fine-Tune Model

Run `scripts/fine_tune_notebook.ipynb` in a GPU environment (Colab T4 or Lightning AI).

The notebook will:
1. Download preprocessed data from S3
2. Apply LoRA to Qwen2.5-1.5B-Instruct
3. Export to GGUF (Q4_K_M quantization)
4. Upload the model to S3

**Model location after upload:** `s3://atlas-math-fine-tuned-model/model/finetuned/qwen2.5-1.5b-instruct.Q4_K_M.gguf`

---

### Phase 5: Deploy EC2 Instance

```bash
cd ../model-deployment-setup
```

Update `variables.tf` with all required configurations:

```hcl
# AWS Region (must match where your resources are deployed)
aws_region = "ca-central-1"

# Your VPC ID from Phase 1 vpc-setup output
vpc_id = "vpc-0204b11bae2ec0bab"

# EC2 instance type:
# - "g4dn.xlarge" for GPU (recommended, includes T4 GPU)
# - "t2.xlarge" for CPU-only (cheaper alternative)
instance_type = "g4dn.xlarge"

# Your EC2 key pair name for SSH access
key_pair_name = "25xbvh-keypair"

# S3 bucket name where your fine-tuned model is stored
s3_bucket_name = "atlas-math-fine-tuned-model"

# Exact GGUF filename in your S3 bucket's model/finetuned/ folder
gguf_filename = "qwen2.5-1.5b-instruct.Q4_K_M.gguf"
```

Then deploy:

```bash
terraform apply -auto-approve
```

Save the **EC2 public IP** from the output. You'll need it in Phase 6.

---

### Phase 6: Configure EC2 and Deploy Model

#### Step 1 — Connect to EC2

```bash
ssh -i ~/.ssh/25xbvh-keypair.pem ubuntu@<EC2_PUBLIC_IP>
```

Replace `<EC2_PUBLIC_IP>` with the IP from Phase 5 output.

#### Step 2 — Install Ollama

```bash
curl -fsSL https://ollama.ai/install.sh | sh
```

#### Step 3 — Verify Ollama Installation

```bash
sudo systemctl status ollama
```

Expected output: `active (running)`

#### Step 4 — Download Fine-tuned Model from S3

```bash
mkdir -p ~/models
aws s3 cp s3://atlas-math-fine-tuned-model/model/finetuned/qwen2.5-1.5b-instruct.Q4_K_M.gguf ~/models/ --region ca-central-1
```

#### Step 5 — Verify Model Downloaded

```bash
ls -lh ~/models/
```

Expected output: `qwen2.5-1.5b-instruct.Q4_K_M.gguf` with appropriate size

#### Step 6 — Create Modelfile

```bash
cd ~/models
cat > Modelfile << 'EOF'
FROM ./qwen2.5-1.5b-instruct.Q4_K_M.gguf
EOF
```

#### Step 7 — Load Model into Ollama

```bash
ollama create atlas-math -f Modelfile
```

#### Step 8 — Verify Model is Loaded

```bash
ollama list
```

Expected output: `atlas-math` listed in models

#### Step 9 — Start Ollama Service

```bash
sudo systemctl start ollama
sudo systemctl status ollama
```

#### Step 10 — Verify OpenWebUI Container

```bash
sudo docker ps
```

Expected output: `open-webui` container running on port `8080`

---

### Phase 7: Access the Chatbot

Open your browser and navigate to:

```
http://<EC2_PUBLIC_IP>:8080
```

Replace `<EC2_PUBLIC_IP>` with the IP from Phase 5.

**First-time setup:**
1. Create an admin account
2. Select model `atlas-math` from the dropdown
3. Start chatting with the math assistant 🎉

---

## Configuration Reference

### All Required Variables

| Variable | Module | Location | Example Value | Description |
|----------|--------|----------|---|---|
| `aws_region` | model-deployment-setup | `variables.tf` | `ca-central-1` | AWS region where resources are deployed |
| `vpc_id` | model-deployment-setup | `variables.tf` | `vpc-0204b11bae2ec0bab` | VPC ID from Phase 1 (vpc-setup output) |
| `instance_type` | model-deployment-setup | `variables.tf` | `g4dn.xlarge` | EC2 instance type (`g4dn.xlarge` for GPU, `t2.xlarge` for CPU) |
| `key_pair_name` | model-deployment-setup | `variables.tf` | `25xbvh-keypair` | EC2 key pair name for SSH access |
| `s3_bucket_name` | model-deployment-setup | `variables.tf` | `atlas-math-fine-tuned-model` | S3 bucket name containing fine-tuned model |
| `gguf_filename` | model-deployment-setup | `variables.tf` | `qwen2.5-1.5b-instruct.Q4_K_M.gguf` | Exact GGUF filename in S3 |
| `subnet_id` | emr-setup | `terraform.tfvars` | `subnet-094a64ad4a60817d6` | Private subnet ID from Phase 1 |
| `security_group_id` | emr-setup | `terraform.tfvars` | `sg-0745cc8cdb31ba9f9` | EMR security group ID from Phase 1 |
| `service_access_sg_id` | emr-setup | `terraform.tfvars` | `sg-0317abe92d8f84267` | EMR service access SG ID from Phase 1 |

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| EMR cluster fails to start | Check `terraform.tfvars` — verify subnet and security group IDs are correct |
| Cannot SSH into EC2 | Ensure key pair name matches `25xbvh-keypair` and file permissions are `400` |
| OpenWebUI not loading | Run `sudo docker restart open-webui` on EC2 instance |
| Ollama cannot find model | Re-run `ollama create atlas-math -f Modelfile` with correct path |
| S3 permission denied | Wait 1–2 minutes for IAM role propagation, then retry |
| EMR preprocessing fails | Check EMR logs in S3 bucket under `emr-logs/` folder |
| Model download from S3 fails | Verify S3 bucket name and file path match exactly |
| EC2 instance type not available | Change `instance_type` in `variables.tf` to `t2.xlarge` (CPU-only) |

---

## Cleanup

To avoid ongoing AWS charges, destroy resources **in reverse order**:

```bash
cd modules/model-deployment-setup && terraform destroy -auto-approve
cd ../emr-setup && terraform destroy -auto-approve
aws s3 rm s3://atlas-math-fine-tuned-model --recursive
cd ../s3-setup && terraform destroy -auto-approve
cd ../vpc-setup && terraform destroy -auto-approve
```

---

## Cost Summary

Approximate AWS spend per service during the project (Apr–May 2026, region: `ca-central-1`):

| Service | Approximate Cost |
|---------|-----------------|
| EC2 - Compute | $7.91 |
| EC2 - Other | $5.69 |
| Elastic MapReduce (EMR) | $0.50 |
| Virtual Private Cloud | $0.67 |
| S3 | $0.38 |
| Secrets Manager | $0.00 |
| Others | $1.57 |
| **Total** | **~$16.72** |

> 💡 EC2 Compute is the largest cost driver, reflecting GPU instance (`g4dn.xlarge`) usage during model deployment. Remember to run the [Cleanup](#cleanup) commands after use to avoid ongoing charges.

---

## License

MIT
