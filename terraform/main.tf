locals {
  servers = { for name, n in var.nodes : name => n if n.role == "server" }
  agents  = { for name, n in var.nodes : name => n if n.role == "agent" }
}

resource "proxmox_virtual_environment_vm" "node" {
  for_each = var.nodes

  name        = each.key
  description = "RKE2 ${each.value.role} - managed by Terraform (homelab-gitops)"
  node_name   = var.proxmox_node
  vm_id       = each.value.vm_id
  tags        = ["homelab", "rke2", each.value.role]
  on_boot     = true

  clone {
    vm_id = var.template_vm_id
    full  = true
  }

  agent {
    enabled = true
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    datastore_id = var.datastore
    interface    = "scsi0"
    size         = each.value.disk
    discard      = "on"
    ssd          = true
  }

  network_device {
    bridge = var.bridge
  }

  initialization {
    datastore_id = var.datastore

    ip_config {
      ipv4 {
        address = "${each.value.ip}/${var.network_prefix}"
        gateway = var.gateway
      }
    }

    dns {
      servers = var.dns_servers
    }

    user_account {
      username = var.vm_user
      keys     = [trimspace(file(pathexpand(var.ssh_public_key_path)))]
    }
  }

  lifecycle {
    # Cloud-init only runs on first boot; later key changes are Ansible's job.
    ignore_changes = [initialization]
  }
}

# Hand-off to Ansible: Terraform writes the inventory, Ansible configures the hosts.
resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory.ini"
  file_permission = "0644"
  content = templatefile("${path.module}/templates/inventory.ini.tftpl", {
    servers = local.servers
    agents  = local.agents
    vm_user = var.vm_user
  })
}
