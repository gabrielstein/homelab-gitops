# Credentials come from the environment, never from this repo:
#   export PROXMOX_VE_ENDPOINT="https://pve.lab.local:8006/"
#   export PROXMOX_VE_API_TOKEN="terraform@pve!homelab=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
provider "proxmox" {
  insecure = var.proxmox_insecure_tls

  ssh {
    agent    = true
    username = "root"
  }
}
