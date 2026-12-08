# DNS 用 VM の作成計画を、Proxmox に接続せずに模擬プロバイダーで検査する。
# 入力値は合成データ。IP アドレスは文書用の範囲（RFC 5737）を使う。

mock_provider "proxmox" {
  # 計画の段階で ID を確定させ、VM への関連付けを作成計画のまま検査する。
  override_during = plan

  mock_resource "proxmox_download_file" {
    defaults = {
      id = "local:import/ubuntu-24.04-server-cloudimg-amd64-20261017.qcow2"
    }
  }

  mock_resource "proxmox_virtual_environment_file" {
    defaults = {
      id = "local:snippets/dns-vm-user-data.yaml"
    }
  }
}

variables {
  proxmox_node_name     = "pve-test"
  vm_datastore_id       = "local-lvm"
  image_datastore_id    = "local"
  snippets_datastore_id = "local"
  network_bridge        = "vmbr0"
  vm_ipv4_address       = "192.0.2.53/24"
  vm_ipv4_gateway       = "192.0.2.1"
  vm_ssh_public_key     = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEXAMPLEEXAMPLEEXAMPLEEXAMPLEEXAMPLEEXAMPLE dns-vm"
}

run "vm_uses_static_ipv4_address_and_gateway" {
  command = plan

  assert {
    condition     = proxmox_virtual_environment_vm.dns.initialization[0].ip_config[0].ipv4[0].address == "192.0.2.53/24"
    error_message = "VM の IPv4 アドレスが入力値と一致しない。"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.dns.initialization[0].ip_config[0].ipv4[0].gateway == "192.0.2.1"
    error_message = "VM のゲートウェイが入力値と一致しない。"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.dns.network_device[0].bridge == "vmbr0"
    error_message = "VM が入力値のブリッジに接続されない。"
  }
}

run "vm_starts_on_proxmox_boot" {
  command = plan

  assert {
    condition     = proxmox_virtual_environment_vm.dns.on_boot == true
    error_message = "Proxmox の起動時に VM が自動起動しない。"
  }
}

run "vm_boots_with_generated_cloud_init" {
  command = plan

  assert {
    condition     = proxmox_virtual_environment_vm.dns.initialization[0].user_data_file_id == proxmox_virtual_environment_file.user_data.id
    error_message = "VM に Cloud-Init のユーザーデータが関連付けられていない。"
  }

  assert {
    condition     = proxmox_virtual_environment_file.user_data.content_type == "snippets" && proxmox_virtual_environment_file.user_data.datastore_id == "local"
    error_message = "Cloud-Init のユーザーデータがスニペットの保存先に置かれない。"
  }

  assert {
    # yamlencode は長い文字列を折り返すため、文字列としてではなく YAML として読んで比べる。
    condition     = yamldecode(proxmox_virtual_environment_file.user_data.source_raw[0].data).ssh_authorized_keys == [var.vm_ssh_public_key]
    error_message = "Cloud-Init のユーザーデータにログイン用の公開鍵が含まれない。"
  }

  assert {
    condition     = startswith(proxmox_virtual_environment_file.user_data.source_raw[0].data, "#cloud-config\n")
    error_message = "ユーザーデータが cloud-config として認識される形式になっていない。"
  }
}

run "vm_disk_imports_pinned_ubuntu_image" {
  command = plan

  assert {
    condition     = proxmox_download_file.ubuntu.content_type == "import" && proxmox_download_file.ubuntu.datastore_id == "local"
    error_message = "Ubuntu イメージが import を扱う保存先にダウンロードされない。"
  }

  assert {
    condition     = proxmox_download_file.ubuntu.checksum == "04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94" && proxmox_download_file.ubuntu.checksum_algorithm == "sha256"
    error_message = "Ubuntu イメージのチェックサムが手順書で固定した値と一致しない。"
  }

  assert {
    condition     = proxmox_virtual_environment_vm.dns.disk[0].import_from == proxmox_download_file.ubuntu.id
    error_message = "VM のディスクが import_from で Ubuntu イメージを取り込まない。"
  }
}

run "rejects_ipv4_address_without_prefix" {
  command = plan

  variables {
    vm_ipv4_address = "192.0.2.53"
  }

  expect_failures = [var.vm_ipv4_address]
}

run "rejects_gateway_that_is_not_ipv4_address" {
  command = plan

  variables {
    vm_ipv4_gateway = "192.0.2.1/24"
  }

  expect_failures = [var.vm_ipv4_gateway]
}

run "rejects_value_that_is_not_ssh_public_key" {
  command = plan

  variables {
    vm_ssh_public_key = "-----BEGIN OPENSSH PRIVATE KEY-----"
  }

  expect_failures = [var.vm_ssh_public_key]
}
