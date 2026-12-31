# Xray — VLESS + REALITY + Vision

`node.yml` 是节点身份 + 服务端参数，`inventory.yml` 是节点地址；`deploy.yml` 把身份装到
VPS，`gen-singbox.yml` 把身份配到本地客户端。密钥只生成一次，改 IP 不用碰密钥。
本仓库只描述一台 VPS；多台需要先把身份拆到 `host_vars/<host>.yml`。
所有 xray 任务都手动执行，`setup-all` 不跑它们。

## 目录

```
xray/
├── deploy.yml                  # 服务端：装 xray、写配置、开 systemd/防火墙
├── roles/xray/                 # 服务端 role
├── node.yml                    # 实际身份（gitignore）
├── node.template.yml           # 身份模板
├── inventory.yml               # 实际地址（gitignore）
├── inventory.template.yml      # 地址模板
├── gen-singbox.yml             # 客户端：生成 ~/.config/sing-box/config.json
├── config.template.json.j2     # 客户端配置模板
└── scripts/gen-keys.py         # 生成/轮换 REALITY 密钥
```

`xray/` 根目录的模板统一以 `.template` 标记，Jinja 模板再加 `.j2`：`node.template.yml`、
`inventory.template.yml`、`config.template.json.j2`。

## 文件

**明文（本地，gitignore，密文在 `secrets/`）**

| 文件            | 是什么                                                                           |
| --------------- | -------------------------------------------------------------------------------- |
| `node.yml`      | 节点身份：REALITY 私钥/uuid/short_id，加服务端参数（端口 8443、dest、SNI、flow） |
| `inventory.yml` | VPS 地址：哪台机器                                                               |

**模板（入库，空的/占位）**

| 文件                      | 是什么                                             |
| ------------------------- | -------------------------------------------------- |
| `node.template.yml`       | `node.yml` 的空模板，新节点从这里初始化            |
| `inventory.template.yml`  | `inventory.yml` 的空模板                           |
| `config.template.json.j2` | `~/.config/sing-box/config.json` 的 Ansible 模板   |

**脚本（入库）**

| 文件                  | 是什么                                                           |
| --------------------- | ---------------------------------------------------------------- |
| `deploy.yml`          | 把 xray 装到 VPS 上，写配置、开 systemd、开防火墙。读 `node.yml` |
| `roles/xray/`         | deploy 的具体动作                                                |
| `gen-singbox.yml`     | 用 `config.template.json.j2` 生成客户端配置。纯本地，不连 VPS    |
| `scripts/gen-keys.py` | 生成新密钥。只在 `--force` 时覆盖已有密钥                        |

**产物（不入库）**

`~/.config/sing-box/config.json` —— 客户端用的配置，由 `gen-singbox.yml` 生成出来。
每个字段都能在 `node.yml` / `inventory.yml` 找到出处。

## 依赖

这些是可选依赖，不随 `setup-all` 安装；第一次用对应任务前装一次：

```bash
sudo pacman -S ansible                          # xray-deploy / xray-gen-singbox
sudo pacman -S python-yaml python-cryptography  # xray-gen-keys
```

`setup-all` 只会通过通用的 `setup-secrets` 恢复 `node.yml` / `inventory.yml` 两份明文，
不连接 VPS，也不生成客户端配置。没有 VPS 时，把 `secrets/manifest.toml` 里两条
`xray-*.age` 条目删掉即可，其他密钥不受影响。

## 最小完整流程

已有节点身份时：

```bash
mise run xray-deploy       # 服务端
mise run xray-gen-singbox  # 本地客户端配置
```

客户端起代理：

```bash
proxy-on
```

## 日常的四种情况

**新本地机器**（VPS 不变）

```bash
jj git fetch              # 先让工作副本跟上远端（setup-secrets 只读工作副本的 secrets/）
mise run setup-secrets     # 解密出 node.yml + inventory.yml
mise run xray-gen-singbox  # 本地生成
proxy-on
```

**换 VPS**（同一套密钥）

```bash
# 改 xray/inventory.yml 里的 IP
mise run secrets-encrypt
mise run xray-deploy
mise run xray-gen-singbox
```

**换密钥**（客户端全部断连，平时别做）

```bash
mise run xray-gen-keys -- --force
mise run secrets-encrypt
mise run xray-deploy
mise run xray-gen-singbox
```

**首次部署新 VPS**

```bash
cp xray/inventory.template.yml xray/inventory.yml   # 填真实 IP
mise run xray-gen-keys                              # 已有密钥时会拒绝覆盖
mise run secrets-encrypt
mise run xray-deploy
mise run xray-gen-singbox
```

## 几处要知道的

**单节点。** `inventory.yml` 只能有一台 VPS；`deploy.yml` 和 `gen-singbox.yml` 都会
assert。多台 VPS 需要先把 `node.yml` 拆成 `host_vars/<host>.yml`，让每台有自己的身份；
当前结构不支持。

**密钥只生成一次。** deploy 时原样推到 VPS，并在 `/etc/xray/reality_keys.yml` 留一份灾备
副本；每次 deploy 都会覆盖这份副本，轮换后不会留下旧密钥。角色不会自动生成密钥：生成出来
的密钥只有服务端自己知道，客户端不知道，结果是节点静默换身份、所有连接立即失效。

**服务端实际参数写在 `node.yml` 里；role 的 defaults 只是初装默认值。** defaults 的 443 是初装默认值，
这台节点线上是 8443。defaults 只影响从未部署过的主机，改它不会改到已部署节点；但 `node.yml`
若不写死实际值，重跑 deploy 就会把线上端口改回默认，客户端随即失联。

**客户端配置是派生文件。** `gen-singbox.yml` 生成后跑一次 `sing-box check`，不通过就中止。
模板里 `public_key` 转成 URL-safe base64 无填充（`+`→`-`、`/`→`_`、去掉 `=`），这是 REALITY
客户端唯一需要的格式转换，其余值原样使用。生成任务不会打印 uuid / 私钥 / short_id。

## 故障排查

| 现象                                      | 处理                                                                                                          |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| 连接报 `reality verification failed`      | uuid/SNI/short_id 三处对不上（逐字比对两边）；或 xray ≥26.3.27 版本门槛（本角色已设 `minClientVer: "0.0.0"`） |
| `handshake did not complete successfully` | dest 别用 `www.microsoft.com`（TLS 证书记录超大会卡死握手），默认 `www.cloudflare.com`                        |
| xray 启动报 `invalid "privateKey"`        | 密钥必须 URL-safe 无填充（角色已自动转换）                                                                    |
| 外部连不上                                | 查防火墙/安全组，`nc -vz <IP> <port>`                                                                         |

## 安全

- 私钥只在本机的 `node.yml`（0600）和 VPS 的 `/etc/xray/reality_keys.yml`（0600）各一份，
  仓库里是 age 密文；客户端永远不需要私钥
- uuid 泄露 = 节点被免费使用；当前单节点，不跨机复用
- `inventory.yml` 与 `node.yml` 的密文文件名是中性的，公开仓库看不出节点地址
