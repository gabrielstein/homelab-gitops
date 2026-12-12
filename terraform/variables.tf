variable "proxmox_node" {
  description = "Name of the Proxmox node that hosts the VMs."
  type        = string
  default     = "pve"
}

variable "proxmox_insecure_tls" {
  description = "Accept the self-signed Proxmox certificate. Set to false once you use a proper certificate."
  type        = bool
  default     = true
}

variable "template_vm_id" {
  description = "VM ID of the cloud-init template to clone (written for an Ubuntu 24.04 or openSUSE Leap 15.6 cloud image)."
  type        = number
}

variable "datastore" {
  description = "Proxmox storage for disks and cloud-init drives."
  type        = string
  default     = "local-lvm"
}

variable "bridge" {
  description = "Network bridge the VMs attach to."
  type        = string
  default     = "vmbr0"
}

variable "network_prefix" {
  description = "Prefix length of the lab network."
  type        = number
  default     = 24
}

variable "gateway" {
  description = "Default gateway of the lab network."
  type        = string
}

variable "dns_servers" {
  description = "DNS servers handed to the VMs."
  type        = list(string)
  default     = ["1.1.1.1", "9.9.9.9"]
}

variable "vm_user" {
  description = "Admin user created by cloud-init."
  type        = string
  default     = "ops"
}

variable "ssh_public_key_path" {
  description = "Public key that Ansible uses to log in."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "nodes" {
  description = "Cluster nodes. role is either server (control plane) or agent (worker)."
  type = map(object({
    vm_id  = number
    role   = string
    ip     = string
    cores  = number
    memory = number
    disk   = number
  }))

  validation {
    condition     = alltrue([for n in values(var.nodes) : contains(["server", "agent"], n.role)])
    error_message = "Every node role must be either \"server\" or \"agent\"."
  }

  validation {
    condition     = length([for n in values(var.nodes) : n if n.role == "server"]) >= 1
    error_message = "At least one node needs the role \"server\"."
  }
}
