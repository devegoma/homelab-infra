# CI で Cloud-Init の設定を生成して検査するための合成データ。実機の値は書かない。
proxmox_node_name     = "pve-test"
vm_datastore_id       = "local-lvm"
image_datastore_id    = "local"
snippets_datastore_id = "local"
network_bridge        = "vmbr0"
vm_ipv4_address       = "192.0.2.53/24"
vm_ipv4_gateway       = "192.0.2.1"
vm_ssh_public_key     = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEXAMPLEEXAMPLEEXAMPLEEXAMPLEEXAMPLEEXAMPLE dns-vm"
