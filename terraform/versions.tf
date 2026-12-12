terraform {
  required_version = ">= 1.6.0"

  required_providers {
    # v0.9 is a rewrite: its schema mirrors the libvirt XML and is NOT compatible with v0.8 examples.
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.9.9"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
