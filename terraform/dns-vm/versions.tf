terraform {
  # 模擬プロバイダーの override_during（作成計画の段階で ID を確定させる指定）は 1.11 から使える。
  required_version = ">= 1.11"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.125.1"
    }
  }
}
