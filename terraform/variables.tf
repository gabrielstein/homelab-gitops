variable "libvirt_uri" {
  description = "libvirt connection URI."
  type        = string
  default     = "qemu:///system"
}

variable "storage_pool" {
  description = "libvirt storage pool for the base image, the node disks and the cloud-init ISOs. Must exist (virsh pool-list)."
  type        = string
  default     = "default"
}

variable "base_image_url" {
  description = "Cloud image every node is cloned from (qcow2 with cloud-init)."
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "network_name" {
  description = "Name of the libvirt NAT network created for the cluster."
  type        = string
  default     = "homelab"
}

variable "network_gateway" {
  description = "Host side address of the NAT network. Also serves DNS to the nodes."
  type        = string
  default     = "192.168.123.1"
}

variable "network_prefix" {
  description = "Prefix length of the NAT network."
  type        = number
  default     = 24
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
  description = "Cluster nodes. role is server (control plane) or agent (worker); memory in MiB, disk in GiB."
  type = map(object({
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
