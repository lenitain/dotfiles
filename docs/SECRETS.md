# 密钥与明文

**密钥** 指 [`secrets/manifest.toml`] 中列出的、位于 `$HOME` 下的一个文件，类型不限：环境变量、SSH 私钥、gh token、xray 节点身份与普通配置走同一条路径。明文留在本机，密文放在 [`secrets/`]，[`secrets/manifest.toml`] 的 `[secrets]` 表把密文文件名映射到 `$HOME` 下的相对路径。

| 做什么 | 命令 |
| --- | --- |
| 改了本地密钥，重新加密 | `mise run secrets-encrypt` |
| 新机器恢复明文 | `mise run setup-secrets` |
| 覆盖本机与密文不同的明文 | `mise run setup-secrets -- --force` |

## secrets-encrypt

`mise run secrets-encrypt` 不接受参数，加密哪些文件由 `[secrets]` 表决定，只写密文，不提交也不推送。新增密钥：明文放到 `$HOME` 下的目标路径，`[secrets]` 表加一条 `"<密文文件名>" = "<$HOME 相对路径>"`，运行 `mise run secrets-encrypt`。

密文与当前 [`secrets/recipient.txt`] 的收件人一致且解出的内容等于明文时跳过，否则用 `age -R` 重写对应的 `.age`；收件人改变时明文没变也会重写。清单由 [`secrets/manifest.py`] 解析，解析失败以非零退出并打印 `清单解析失败`。

## setup-secrets

`mise run setup-secrets` 只接受 `--force`。任务先把全部密文解到临时目录，任何一份缺失或解不开就在写盘前中止，不会留下部分更新；已有目标与密文不同时默认中止，`--force` 才覆盖。落盘复用已有文件权限，新文件 0600，新建 `~/.ssh` 时 `chmod 700`。任务只读工作副本的 `secrets/`，不拉远端。

## age

收件人公钥在 [`secrets/recipient.txt`]，类型 `mlkem768x25519`（ML-KEM-768 + X25519）；私钥在 `~/.config/age/keys.txt`（`AGE_IDENTITY` 可覆盖），不入库。**要备份的是这把私钥。** 私钥丢失后密文无法解开，只能到各家服务轮换密钥。[`conf.d/age.toml`] 设 `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT`：非后量子密钥无法加密，旧密文仍可解密。

## gh

`~/.config/gh/hosts.yml` 由 `secrets/gh-hosts.yml.age` 保管，`~/.config/gh/config.yml` 无密钥并入库。换 token 用 `gh auth login --insecure-storage`：默认 keyring 存储会删掉文件里的 `oauth_token`，随后 `secrets-encrypt` 会把无 token 的版本加密进仓库；之前用 keyring 登录过的机器先 `gh auth logout --no-revoke`。轮换后其他机器先删本地 `~/.config/gh/hosts.yml` 再运行 `mise run setup-secrets`，直接运行会被“与密文不一致”的守卫拦下。

## ssh

`~/.ssh` 的三个公开文件（`authorized_keys`、`id_ed25519.pub`、`known_hosts`）以 symlink 入库；私钥 `id_ed25519` 由 age 加密保管。`~/.ssh` 的 0700 权限由 `setup-secrets` 创建时 `chmod 700` 与 [`conf.d/dotfiles.toml`] 的 `permissions = "0700"` 保证，后者只收敛已存在的目录。新增入库文件要在 [`.gitignore`] 补白名单。

ssh 会把新主机密钥写进 `known_hosts`，经 symlink 落到源文件。删除条目时对源文件运行 `ssh-keygen -R <host> -f ~/.config/mise/dotfiles/.ssh/known_hosts`；`ssh-keygen -R` 会用普通文件替换 symlink，所以不要对 `~/.ssh/known_hosts` 运行。

bash 的 `~/.config/bash/conf.d/API_KEY.sh` 也由本清单恢复，加载方式见 [`dotfiles/.config/bash/README.md`]。

实现：[`secrets/manifest.toml`]、[`secrets/manifest.py`]、[`tasks/secrets-encrypt`]、[`tasks/setup-secrets`]、[`conf.d/age.toml`]、[`conf.d/dotfiles.toml`]、[`.gitignore`]。

[`secrets/`]: ../secrets/
[`secrets/manifest.toml`]: ../secrets/manifest.toml
[`secrets/manifest.py`]: ../secrets/manifest.py
[`secrets/recipient.txt`]: ../secrets/recipient.txt
[`tasks/secrets-encrypt`]: ../tasks/secrets-encrypt
[`tasks/setup-secrets`]: ../tasks/setup-secrets
[`conf.d/age.toml`]: ../conf.d/age.toml
[`conf.d/dotfiles.toml`]: ../conf.d/dotfiles.toml
[`.gitignore`]: ../.gitignore
[`dotfiles/.config/bash/README.md`]: ../dotfiles/.config/bash/README.md
