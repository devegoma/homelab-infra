locals {
  # docs/dns-vm/prerequisites.md の「2. Ubuntu クラウドイメージを固定する」と同じ値にする。
  ubuntu_image = {
    url    = "https://cloud-images.ubuntu.com/releases/noble/release-20261017/ubuntu-24.04-server-cloudimg-amd64.img"
    sha256 = "04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94"
    # import の保存先は拡張子で形式を判定するため、配布物の .img ではなく実際の形式の .qcow2 にする。
    file_name = "ubuntu-24.04-server-cloudimg-amd64-20261017.qcow2"
  }

  # 文字列を組み立てず yamlencode で生成し、公開鍵の内容で YAML が壊れないようにする。
  cloud_init_user_data = "#cloud-config\n${yamlencode({
    hostname   = var.vm_name
    ssh_pwauth = false
    users      = ["default"]
    ssh_authorized_keys = [
      trimspace(var.vm_ssh_public_key),
    ]
    # Proxmox から VM の状態を読むためにゲストエージェントを入れる。
    package_update = true
    packages       = ["qemu-guest-agent"]
    runcmd = [
      ["systemctl", "enable", "--now", "qemu-guest-agent"],
    ]
  })}"
}

resource "proxmox_download_file" "ubuntu" {
  node_name          = var.proxmox_node_name
  datastore_id       = var.image_datastore_id
  content_type       = "import"
  url                = local.ubuntu_image.url
  file_name          = local.ubuntu_image.file_name
  checksum           = local.ubuntu_image.sha256
  checksum_algorithm = "sha256"
}

resource "proxmox_virtual_environment_file" "user_data" {
  node_name    = var.proxmox_node_name
  datastore_id = var.snippets_datastore_id
  content_type = "snippets"

  source_raw {
    # ファイル名は sudoers で tee を許可したパターン（英数字、_、.、-）に収める。
    file_name = "${var.vm_name}-user-data.yaml"
    data      = local.cloud_init_user_data
  }
}

resource "proxmox_virtual_environment_vm" "dns" {
  node_name = var.proxmox_node_name
  name      = var.vm_name
  tags      = ["dns", "terraform"]

  on_boot = true
  started = true

  agent {
    enabled = true
  }

  operating_system {
    type = "l26"
  }

  cpu {
    cores = 1
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = 1024
  }

  disk {
    datastore_id = var.vm_datastore_id
    # file_id で取り込むとプロバイダーが SSH で qm を実行し、sudoers で絞った許可では足りない。
    import_from = proxmox_download_file.ubuntu.id
    interface   = "virtio0"
    iothread    = true
    discard     = "on"
    size        = 10
  }

  network_device {
    bridge = var.network_bridge
    model  = "virtio"
  }

  initialization {
    datastore_id      = var.vm_datastore_id
    user_data_file_id = proxmox_virtual_environment_file.user_data.id

    ip_config {
      ipv4 {
        address = var.vm_ipv4_address
        gateway = var.vm_ipv4_gateway
      }
    }
  }

  # Ubuntu のクラウドイメージはシリアルコンソールに起動ログを出す。
  serial_device {}
}
