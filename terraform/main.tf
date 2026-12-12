locals {
  servers = { for name, n in var.nodes : name => n if n.role == "server" }
  agents  = { for name, n in var.nodes : name => n if n.role == "agent" }
  ssh_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

# ---------------------------------------------------------------------------
# Disks: one downloaded base image, one copy-on-write disk per node
# ---------------------------------------------------------------------------
resource "libvirt_volume" "base" {
  name = "homelab-base.qcow2"
  pool = var.storage_pool

  target = {
    format = {
      type = "qcow2"
    }
  }

  create = {
    content = {
      url = var.base_image_url
    }
  }
}

resource "libvirt_volume" "disk" {
  for_each = var.nodes

  name     = "${each.key}.qcow2"
  pool     = var.storage_pool
  capacity = each.value.disk * 1024 * 1024 * 1024 # GiB -> bytes; cloud-init grows the root partition

  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path = libvirt_volume.base.path
    format = {
      type = "qcow2"
    }
  }
}

# ---------------------------------------------------------------------------
# Cloud-init: user, SSH key and a static address per node
# ---------------------------------------------------------------------------
resource "libvirt_cloudinit_disk" "init" {
  for_each = var.nodes

  name = "${each.key}-cloudinit"

  meta_data = <<-EOF
    instance-id: ${each.key}
    local-hostname: ${each.key}
  EOF

  user_data = <<-EOF
    #cloud-config
    users:
      - name: ${var.vm_user}
        groups: [sudo]
        shell: /bin/bash
        sudo: "ALL=(ALL) NOPASSWD:ALL"
        lock_passwd: true
        ssh_authorized_keys:
          - ${local.ssh_key}
    ssh_pwauth: false
    disable_root: true
    package_update: true
    packages:
      - qemu-guest-agent
    runcmd:
      - systemctl enable --now qemu-guest-agent
  EOF

  # Matches the first virtio NIC whatever its name (enp1s0 on q35).
  network_config = <<-EOF
    version: 2
    ethernets:
      primary:
        match:
          name: "en*"
        addresses:
          - ${each.value.ip}/${var.network_prefix}
        routes:
          - to: default
            via: ${var.network_gateway}
        nameservers:
          addresses:
            - ${var.network_gateway}
  EOF
}

resource "libvirt_volume" "cloudinit" {
  for_each = var.nodes

  name = "${each.key}-cloudinit.iso"
  pool = var.storage_pool

  create = {
    content = {
      url = libvirt_cloudinit_disk.init[each.key].path
    }
  }
}

# ---------------------------------------------------------------------------
# Virtual machines
# ---------------------------------------------------------------------------
resource "libvirt_domain" "node" {
  for_each = var.nodes

  name        = each.key
  type        = "kvm"
  memory      = each.value.memory
  memory_unit = "MiB"
  vcpu        = each.value.cores
  autostart   = true
  running     = true

  cpu = {
    mode = "host-passthrough"
  }

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
  }

  devices = {
    disks = [
      {
        source = {
          volume = {
            pool   = libvirt_volume.disk[each.key].pool
            volume = libvirt_volume.disk[each.key].name
          }
        }
        target = {
          bus = "virtio"
          dev = "vda"
        }
        driver = {
          type = "qcow2"
        }
      },
      {
        device = "cdrom"
        source = {
          volume = {
            pool   = libvirt_volume.cloudinit[each.key].pool
            volume = libvirt_volume.cloudinit[each.key].name
          }
        }
        target = {
          bus = "sata"
          dev = "sda"
        }
      }
    ]

    interfaces = [
      {
        type  = "network"
        model = { type = "virtio" }
        source = {
          network = {
            network = libvirt_network.homelab.name
          }
        }
      }
    ]

    # Local VNC only, for debugging a node that does not come up on SSH.
    graphics = [
      {
        vnc = {
          auto_port = true
          listen    = "127.0.0.1"
        }
      }
    ]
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

  depends_on = [libvirt_domain.node]
}
