output "vm_id" {
  description = "作成した VM の ID。"
  value       = proxmox_virtual_environment_vm.dns.vm_id
}

output "vm_ipv4_address" {
  description = "VM に SSH でログインするときの固定 IPv4 アドレス。"
  value       = split("/", var.vm_ipv4_address)[0]
}
