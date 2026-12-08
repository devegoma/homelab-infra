# 接続先、API トークン、スニペット転送用の SSH 接続は、すべて環境変数（PROXMOX_VE_*）から渡す。
# 値の用意のしかたは docs/dns-vm/prerequisites.md の「5. 秘密情報を Terraform に渡す」を参照する。
# 公開リポジトリに LAN の構成と秘密情報を残さないため、ここには値を書かない。
provider "proxmox" {}
