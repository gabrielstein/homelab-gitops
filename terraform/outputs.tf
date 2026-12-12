output "server_ips" {
  description = "Control-plane node addresses."
  value       = { for name, n in local.servers : name => n.ip }
}

output "agent_ips" {
  description = "Worker node addresses."
  value       = { for name, n in local.agents : name => n.ip }
}

output "ansible_inventory" {
  description = "Path of the generated Ansible inventory."
  value       = local_file.ansible_inventory.filename
}
