# DNS 用 VM の作成に必要な入力値と権限

Terraform で DNS 用 VM を作成する前に、この文書の入力値と権限をそろえる。構成の方針は [Proxmox の管理名に専用 DNS を使う](../adr/0001-proxmox-lan-dns.md) に従う。

このリポジトリは公開している。LAN 内の IP アドレス、ノード名、API トークン、秘密鍵はリポジトリにコミットしない。入力値はローカルの `terraform.tfvars` に書き、秘密情報は環境変数で Terraform に渡す。`terraform/dns-vm/` に次のテンプレートを置いている。コピー先のファイルは `.gitignore` で除外している。

| テンプレート | コピー先 | 中身 |
| --- | --- | --- |
| `terraform.tfvars.example` | `terraform.tfvars` | ノード名、ストレージ、IP アドレスなどの入力値と、VM ログイン用の公開鍵 |
| `secrets.env.example` | `secrets.env` | API トークンなどの環境変数（bash 用） |
| `secrets.ps1.example` | `secrets.ps1` | API トークンなどの環境変数（PowerShell 7 用） |

## 1. Proxmox の構成を確認する

Proxmox ホストの root シェルで次のコマンドを実行し、結果を下の表に控える。

```sh
# Proxmox VE のバージョン。権限名とストレージの内容種別がバージョンで異なる。
pveversion

# 対象ノード名
pvesh get /nodes --output-format text

# ストレージの一覧と、各ストレージで扱える内容種別
pvesm status
cat /etc/pve/storage.cfg

# ネットワークブリッジ、Proxmox ホストの管理用 IPv4 アドレス、ゲートウェイ
ip -br addr show
ip route show default
```

| 入力値 | 確認方法 | Terraform での渡し方 |
| --- | --- | --- |
| Proxmox VE のバージョン | `pveversion`（8.4 以降が必要） | 記録のみ |
| 対象ノード名 | `pvesh get /nodes` | `proxmox_node_name` |
| VM ディスクのストレージ | `pvesm status` で `images` を扱うもの（例: `local-lvm`） | `vm_datastore_id` |
| Ubuntu イメージの保存先 | `storage.cfg` で `import` を扱うディレクトリ型（例: `local`） | `image_datastore_id` |
| Cloud-Init スニペットの保存先 | `storage.cfg` で `snippets` を扱うディレクトリ型（例: `local`） | `snippets_datastore_id` |
| ネットワークブリッジ | `ip -br addr show` の `vmbr*`（例: `vmbr0`） | `network_bridge` |
| Proxmox ホストの管理用 IPv4 アドレス | 管理画面を開いているアドレス | `PROXMOX_VE_ENDPOINT` |
| VM の固定 IPv4 アドレス（CIDR 表記） | 下の手順で空きを確認する | `vm_ipv4_address` |
| ゲートウェイ | `ip route show default` の `via` | `vm_ipv4_gateway` |

変数の定義は `terraform/dns-vm/variables.tf` にある。

イメージは内容種別 `import` の保存先にダウンロードし、VM のディスクに `import_from` で取り込む。`import` は Proxmox VE 8.4 以降で使える。`iso` の保存先から `file_id` で取り込む方法は使わない。この方法ではプロバイダーが SSH でディスクを取り込むため、「4. SSH 鍵を用意する」で絞った `sudo` の許可では足りない。

### スニペットとイメージの保存先を有効にする

保存先のストレージが `snippets` や `import` を扱っていない場合は、既存の内容種別を残したまま追加する。`--content` は指定した値で置き換わるため、`storage.cfg` の `content` 行にある値をすべて並べる。

```sh
# 例: local が iso,vztmpl,backup を扱っている場合
pvesm set local --content iso,vztmpl,backup,snippets,import
```

### VM の固定 IPv4 アドレスを決める

光BBユニットの DHCP で配布する範囲の外から、未使用のアドレスを選ぶ。DHCP の配布範囲は光BBユニットの管理画面で確認する。選んだアドレスに応答がないことを確認する。

```sh
ping -c 3 <VM の固定 IPv4 アドレス>
ip neigh show <VM の固定 IPv4 アドレス>
```

## 2. Ubuntu クラウドイメージを固定する

| 項目 | 値 |
| --- | --- |
| 配布元 | `https://cloud-images.ubuntu.com/releases/noble/release-20261017/` |
| ファイル | `ubuntu-24.04-server-cloudimg-amd64.img` |
| バージョン | Ubuntu 24.04 LTS（noble）、リリース `20261017` |
| SHA-256 | `04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94` |
| 署名鍵 | UEC Image Automatic Signing Key `D2EB 4462 6FDD C30B 513D 5BB7 1A5D 6C4C 7DB8 7C81` |

`latest` や `current` ではなく日付付きのリリースを指定し、再作成時にも同じイメージを使う。チェックサムは配布元の `SHA256SUMS` から取り、`SHA256SUMS.gpg` の署名を上の鍵で検証した。

イメージを更新するときは、新しいリリースで次の手順を実行し、上の表を書き換える。

```sh
release=release-YYYYMMDD
base=https://cloud-images.ubuntu.com/releases/noble/$release
curl -fsSLO "$base/SHA256SUMS"
curl -fsSLO "$base/SHA256SUMS.gpg"
gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys D2EB44626FDDC30B513D5BB71A5D6C4C7DB87C81
gpg --verify SHA256SUMS.gpg SHA256SUMS
grep 'ubuntu-24.04-server-cloudimg-amd64.img$' SHA256SUMS
```

`gpg --verify` が `Good signature` を表示し、鍵の指紋が上の表と一致することを確認する。

## 3. Proxmox の API トークンを用意する

Terraform 専用のユーザー、ロール、API トークンを作る。Proxmox ホストの root シェルで実行する。

```sh
# 1 の表で控えた値を入れる。
node=<ノード名>
vm_ds=<VM ディスクのストレージ>
image_ds=<イメージの保存先>
snippets_ds=<スニペットの保存先>
bridge=<ブリッジ名>
# ゲストエージェントの情報を読む権限。Proxmox VE 8 は VM.Monitor、9 は VM.GuestAgent.Audit（9 で VM.Monitor は廃止）。
agent_priv=VM.Monitor

pveum user add terraform@pve --comment "Terraform"

pveum role add TerraformDnsVm -privs "Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit Sys.Audit Sys.AccessNetwork SDN.Audit SDN.Use VM.Allocate VM.Audit VM.Config.CDROM VM.Config.Cloudinit VM.Config.CPU VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.PowerMgmt $agent_priv"

pveum user token add terraform@pve dns-vm --privsep 1

# 権限を分離したトークンの権限は、ユーザーとトークンに付けた権限の共通部分になる。両方にロールを付ける。
# ロールは / ではなく、VM、対象ノード、使うストレージ、使うブリッジにだけ付ける。
for path in /vms "/nodes/$node" "/storage/$vm_ds" "/storage/$image_ds" "/storage/$snippets_ds" "/sdn/zones/localnetwork/$bridge"; do
  pveum acl modify "$path" --users terraform@pve --roles TerraformDnsVm
  pveum acl modify "$path" --tokens 'terraform@pve!dns-vm' --roles TerraformDnsVm
done
```

`pveum user token add` が表示するシークレットは一度しか表示されない。表示されたらすぐに、「5. 秘密情報を Terraform に渡す」の手順で `secrets.env` または `secrets.ps1` に書く。

ロールの権限は、イメージのダウンロード（`Datastore.AllocateTemplate`、`Sys.AccessNetwork`）、VM の作成と設定（`VM.*`）、ディスクの割り当て（`Datastore.*`）、ノードとブリッジの参照（`Sys.Audit`、`SDN.Audit`、`SDN.Use`）、ゲストエージェントの情報の取得（`$agent_priv`）に絞った。`bpg/proxmox` プロバイダーの文書にある例は権限が広く、Proxmox VE 9 でしか使えない権限も含むため使わない。

イメージのダウンロードは、`/` の `Sys.Audit` と `Sys.Modify` でも許可される。ただし `/` に付けた権限はノードの設定変更などにも効くため、ノード単位で付けられる `Sys.AccessNetwork` を使う。同じ理由で、ロールは `/` に付けず、使う場所だけに付けた。実機に適用したときに権限不足の 403 エラーが出たら、エラーに示された権限とパスだけを追加する。

## 4. SSH 鍵を用意する

鍵は 2 組作る。どちらも Terraform を実行する端末で作り、秘密鍵はその端末から出さない。

| 鍵 | 用途 | 公開鍵の置き場所 |
| --- | --- | --- |
| `proxmox-terraform` | Terraform が Cloud-Init のスニペットを Proxmox に転送する | Proxmox ホストの `terraform` ユーザー |
| `dns-vm` | 運用者が DNS 用 VM にログインする | Cloud-Init で VM に設定する |

```sh
ssh-keygen -t ed25519 -f ~/.ssh/proxmox-terraform -C proxmox-terraform
ssh-keygen -t ed25519 -f ~/.ssh/dns-vm -C dns-vm
```

`proxmox-terraform` にはパスフレーズを付け、ssh-agent に読み込ませて Terraform に渡す。`bpg/proxmox` プロバイダーは、環境変数 `PROXMOX_VE_SSH_PRIVATE_KEY` で渡したパスフレーズ付きの鍵を読めない。ssh-agent を使わずに環境変数で渡す場合だけ、パスフレーズを空にして作る。

### スニペット転送用のユーザーを Proxmox に作る

Proxmox の API はスニペットのアップロードに対応していないため、プロバイダーは SSH で転送する。root ではなく専用の Linux ユーザーを使い、`sudo` で実行できるコマンドをプロバイダーが使う 2 つに限る。Proxmox ホストの root シェルで実行する。

```sh
apt install sudo   # 未導入の場合
useradd -m -s /bin/bash terraform
install -d -m 700 -o terraform -g terraform /home/terraform/.ssh
# proxmox-terraform.pub の内容を書き込む
cat > /home/terraform/.ssh/authorized_keys <<'EOF'
ssh-ed25519 AAAA... proxmox-terraform
EOF
chown terraform:terraform /home/terraform/.ssh/authorized_keys
chmod 600 /home/terraform/.ssh/authorized_keys

cat > /etc/sudoers.d/terraform <<'EOF'
terraform ALL=(root) NOPASSWD: /usr/sbin/pvesm apiinfo
terraform ALL=(root) NOPASSWD: /usr/bin/tee ^/var/lib/vz/snippets/[a-zA-Z0-9_][a-zA-Z0-9_.-]*$
EOF
chmod 440 /etc/sudoers.d/terraform
visudo -c
```

`qm` や `pvesm` 全体に `sudo` を許可すると root と同等の権限になるため、許可しない。プロバイダーの文書にある `tee /var/lib/vz/*` の許可も、任意のファイルの書き換えにつながるため使わない。2 行目のパスは `local` ストレージの既定のスニペット保存先である。別のストレージを使う場合は、そのパスに合わせる。イメージは `import_from` で API から取り込むため、ディスクの取り込みに `sudo` は使わない。

Terraform を実行する端末から接続を確認する。

```sh
ssh -i ~/.ssh/proxmox-terraform terraform@<Proxmox ホストの管理用 IPv4 アドレス> sudo /usr/sbin/pvesm apiinfo
```

## 5. 秘密情報を Terraform に渡す

API トークンなどの秘密情報は、テンプレートからコピーしたファイルに書き、Terraform を実行するシェルで読み込んで環境変数として渡す。スニペット転送用の秘密鍵はファイルに書かず、ssh-agent から渡す。

bash の場合:

```sh
cd terraform/dns-vm
cp secrets.env.example secrets.env
chmod 600 secrets.env
# secrets.env の <...> を実際の値に置き換える

eval "$(ssh-agent -s)"
ssh-add ~/.ssh/proxmox-terraform
. ./secrets.env
```

PowerShell 7 の場合:

```powershell
cd terraform\dns-vm
Copy-Item secrets.ps1.example secrets.ps1
# secrets.ps1 の <...> を実際の値に置き換える

Start-Service ssh-agent   # 停止している場合。サービスが無効なら管理者で Set-Service ssh-agent -StartupType Manual を先に実行する。
ssh-add $HOME\.ssh\proxmox-terraform
. .\secrets.ps1
```

`PROXMOX_VE_API_TOKEN` には、`terraform@pve!dns-vm=` に続けてトークンのシークレットを書く。

入力値は `terraform.tfvars.example` を `terraform.tfvars` にコピーして書く。VM ログイン用の公開鍵 `dns-vm.pub` は秘密情報ではないため、他の入力値と同じく `terraform.tfvars` に書く。

## 完了の確認

- [ ] 1 の表の入力値をすべて確認し、`terraform/dns-vm/terraform.tfvars` に書いた。
- [ ] Proxmox VE が 8.4 以降である。
- [ ] スニペットとイメージの保存先が、それぞれ `snippets` と `import` を扱う。
- [ ] VM の固定 IPv4 アドレスが DHCP の配布範囲外で、応答がない。
- [ ] API トークンを作り、`secrets.env` または `secrets.ps1` に書いた。
- [ ] `proxmox-terraform` の鍵を ssh-agent に読み込ませた。
- [ ] `terraform` ユーザーに SSH 鍵でログインし、`sudo /usr/sbin/pvesm apiinfo` を実行できた。
- [ ] VM ログイン用の鍵 `dns-vm` を作った。
