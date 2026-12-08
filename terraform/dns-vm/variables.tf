variable "proxmox_node_name" {
  description = "DNS 用 VM を作成する Proxmox のノード名。"
  type        = string
}

variable "vm_datastore_id" {
  description = "VM ディスクと Cloud-Init ドライブを置くストレージ。images を扱うもの（例: local-lvm）。"
  type        = string
}

variable "image_datastore_id" {
  description = "Ubuntu イメージをダウンロードするストレージ。import を扱うディレクトリ型（例: local）。"
  type        = string
}

variable "snippets_datastore_id" {
  description = "Cloud-Init のユーザーデータを置くストレージ。snippets を扱うディレクトリ型（例: local）。"
  type        = string
}

variable "network_bridge" {
  description = "VM を接続するネットワークブリッジ（例: vmbr0）。"
  type        = string
}

variable "vm_ipv4_address" {
  description = "VM の固定 IPv4 アドレス。CIDR 表記で書く（例: 192.0.2.53/24）。"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+/[0-9]+$", var.vm_ipv4_address)) && can(cidrhost(var.vm_ipv4_address, 0))
    error_message = "vm_ipv4_address は 192.0.2.53/24 のように、IPv4 アドレスとプレフィックス長を CIDR 表記で書く。"
  }
}

variable "vm_ipv4_gateway" {
  description = "VM のゲートウェイの IPv4 アドレス。"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.vm_ipv4_gateway)) && can(cidrhost("${var.vm_ipv4_gateway}/32", 0))
    error_message = "vm_ipv4_gateway は 192.0.2.1 のように、プレフィックス長を付けずに IPv4 アドレスだけを書く。"
  }
}

variable "vm_ssh_public_key" {
  description = "VM にログインするための SSH 公開鍵（~/.ssh/dns-vm.pub の 1 行）。"
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ecdsa-sha2-nistp(256|384|521)|ssh-rsa) [A-Za-z0-9+/=]+( .*)?$", trimspace(var.vm_ssh_public_key)))
    error_message = "vm_ssh_public_key には、ssh-ed25519 などで始まる公開鍵を 1 行で書く。秘密鍵は書かない。"
  }
}

variable "vm_name" {
  description = "VM の名前。Cloud-Init でホスト名にも使う。"
  type        = string
  default     = "dns-vm"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.vm_name))
    error_message = "vm_name は英小文字で始め、英小文字、数字、ハイフンだけで 63 文字以内にする。"
  }
}
