# Dedicated NAT network for the cluster. Nodes get static addresses through
# cloud-init; libvirt's dnsmasq on the gateway address answers DNS.
resource "libvirt_network" "homelab" {
  name      = var.network_name
  autostart = true

  forward = {
    mode = "nat"
  }

  ips = [
    {
      address = var.network_gateway
      netmask = cidrnetmask("${var.network_gateway}/${var.network_prefix}")
    }
  ]
}
