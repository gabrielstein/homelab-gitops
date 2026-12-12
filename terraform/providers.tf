# qemu:///system           - run Terraform on the KVM host itself
# qemu+ssh://user@host/system - run it from your workstation over SSH
provider "libvirt" {
  uri = var.libvirt_uri
}
