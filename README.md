# dotfiles (mise)

Arch + umbriel 工作站的全局 mise 配置，位于 `~/.config/mise`。`mise bootstrap` 按 [`conf.d/`] 的声明收敛工具、系统包、`/etc` 文件、服务、账号与家目录文件；[`tasks/`] 执行声明式配置覆盖不到的流程。

## 常用命令

```bash
mise run setup-all        # bootstrap（含 sudo pacman -Syu）+ 工具升级 + setup-* 同步任务
mise bootstrap            # 只做声明式收敛；写 /etc 与变更服务需要 sudo
mise bootstrap --dry-run  # 只打印将执行的改动
mise bootstrap status     # 各配置资源的当前状态
mise dot diff             # mise dot apply 将做的变更
mise tasks                # 全部任务与说明
mise ls                   # 已安装工具与当前版本
```

升级只走 `setup-all` 或完整的 `mise bootstrap`：`mise bootstrap packages upgrade`、`apply --update`、`use` 绕过 `pre-packages` hook 里的 `pacman -Syu`，只在同步库不新于系统时安全。细节见 [`docs/OPERATIONS.md`]。

## 改什么去哪里

| 要改 | 改哪里 | 生效 |
| --- | --- | --- |
| 家目录配置 | `dotfiles/` | `mise dot apply` |
| 纳管新路径 | `conf.d/dotfiles.toml` | `mise dot add ~/.config/xxx` |
| 工具版本 | `conf.d/tools.toml` | `mise install` / `mise upgrade` |
| 系统包 | `conf.d/packages.toml` | `mise bootstrap packages apply`；升级走 `setup-all` |
| `/etc` 文件、服务、账号、登录 shell | `conf.d/system.toml` | `mise bootstrap` 对应子命令 |
| 本机模板值 | `local/machine.toml` | `mise dot apply` |
| 镜像、超时、URL 替换 | `conf.d/mirrors.toml` | 下一条 mise 命令 |
| 密钥与明文 | `secrets/manifest.toml` | `mise run secrets-encrypt` / `mise run setup-secrets` |

部署模式、模板、镜像约束与 hooks 见 [`docs/CONFIGURATION.md`]。

## 新机器

```bash
sudo pacman -Syu git mise
git clone <repo> ~/.config/mise
cd ~/.config/mise
cp local/machine.example.toml local/machine.toml   # 按本机改 [mpv] 与 [[output]]
mise trust
mise bootstrap --yes
```

`local/machine.toml` 不入库，模板值改完由 `mise dot apply` 重新渲染。缺这个文件时模板只渲染静态部分并写入 `[err]` 注释，`pre-dotfiles` hook 打印 `[err]`，其余 dotfiles 条目照常应用。

## 目录

```text
~/.config/mise/
├── config.toml    # 根配置 [settings]
├── conf.d/        # 全局配置分片，mise config ls 逐个列出
├── dotfiles/      # 家目录源树，相对路径即 $HOME 下的目标路径
├── templates/     # template 模式源，值来自 local/machine.toml
├── local/         # machine.toml（不入库）与 machine.example.toml
├── secrets/       # age 密文、manifest.toml、recipient.txt
├── tasks/         # mise 任务，脚本名即任务名
├── post-install/  # 工具的 postinstall 脚本
├── lib/           # log.sh、mise-tool.sh
├── xray/          # 代理域：VPS 部署与 sing-box 客户端配置
├── docs/          # 详细文档
└── README.md
```

## 注意事项

- **REALITY 密钥只生成一次。** 重算等于换节点，已有客户端立即断连；`xray-gen-keys` 只在显式 `-- --force` 时覆盖。轮换后依次重跑 `mise run secrets-encrypt`、`mise run xray-deploy`、`mise run xray-gen-singbox`。
- **要备份的是 `~/.config/age/keys.txt`。** 私钥丢失后密文无法解开，只能到各家服务轮换密钥。
- **jj 工作副本里，运行 `prek` 前先执行 `jj status`。** 否则 hook 中的 `jj diff` 会更新 git index，prek 误报 `files were modified by this hook`。
- **`conf.d/system.toml` 的 `bootstrap.files` 写 `/etc` 需要 root，`bootstrap.directories` 缺父目录会中止 bootstrap。**

## 文档

- [`docs/OPERATIONS.md`]：setup-all 步骤与失败策略、只读检查、提交前扫描、任务。
- [`docs/CONFIGURATION.md`]：dotfiles 部署模式、本机模板、fx / systemd / postinstall、字体与镜像、不入库路径。
- [`docs/SECRETS.md`]：age 密钥、`secrets/` 流程、gh 与 ssh。
- [`docs/SYSTEM.md`]：桌面调优实测与限制、可移动设备挂载。
- [`docs/DESKTOP.md`]：Noctalia、显示布局、壁纸与 qb-open。
- [`xray/README.md`]：节点文件、部署、客户端与排障。
- [`dotfiles/.config/bash/README.md`]：bash 启动顺序、flyline、提示符。
- [`dotfiles/.local/bin/scripts/README.md`]：`run-vm`、`umu-game` 与其他脚本。
- [`dotfiles/.fx/AGENTS.md`]：fx 的全局指令。
- [`local/machine.example.toml`]：`local/machine.toml` 的字段示例。

[`conf.d/`]: conf.d/
[`tasks/`]: tasks/
[`docs/OPERATIONS.md`]: docs/OPERATIONS.md
[`docs/CONFIGURATION.md`]: docs/CONFIGURATION.md
[`docs/SECRETS.md`]: docs/SECRETS.md
[`docs/SYSTEM.md`]: docs/SYSTEM.md
[`docs/DESKTOP.md`]: docs/DESKTOP.md
[`xray/README.md`]: xray/README.md
[`dotfiles/.config/bash/README.md`]: dotfiles/.config/bash/README.md
[`dotfiles/.local/bin/scripts/README.md`]: dotfiles/.local/bin/scripts/README.md
[`dotfiles/.fx/AGENTS.md`]: dotfiles/.fx/AGENTS.md
[`local/machine.example.toml`]: local/machine.example.toml
