terraform {
  required_version = ">= 1.6.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.66"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # Local state is fine for a homelab. Swap in an S3/MinIO or Terraform Cloud
  # backend when you want shared, locked state.
  # backend "s3" {}
}
