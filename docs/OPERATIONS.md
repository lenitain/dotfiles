# 运维

**bootstrap** 是 `mise bootstrap` 按全部配置声明把本机收敛到目标状态的流程；**dotfiles 条目** 是 [`conf.d/dotfiles.toml`] 里一条 `"<目标路径>" = {...}`，由 `mise dot apply` 从 [`dotfiles/`] 部署到 `$HOME`；**task** 是 [`tasks/`] 下通过 `mise run <name>` 执行的脚本。`mise dot` 是 `mise dotfiles` 的别名。

## setup-all

`mise run setup-all` 按顺序运行：

1. `mise bootstrap`：按 `mise bootstrap --help` 的阶段收敛。`pre-packages` hook 先跑 `sudo pacman -Syu --noconfirm`，并确保 `flatpak` 已装、用户的 `flathub` remote 指向 USTC 镜像（带 `--no-follow-redirect`）。hook 失败会中止 bootstrap。
2. `mise install`、`mise upgrade`：补齐并升级 `[tools]`。
3. `setup-tuning` → `setup-desktop` → `setup-build` → `setup-secrets`。

bootstrap 失败时（包括 `pacman -Syu` 失败）补跑 `mise bootstrap --skip packages`，跳过 packages 阶段与 hook，继续收敛其余部分。`mise install`、`mise upgrade` 和每个 `setup-*` 失败只 warn 并继续，`setup-all` 最终以 0 退出；失败项可用 `mise run <task>` 单独重跑。

**升级只通过 `setup-all` 或完整的 `mise bootstrap`。** `mise bootstrap packages upgrade`、`mise bootstrap packages apply --update`、`mise bootstrap packages use` 不运行 `pre-packages` hook，绕过 `pacman -Syu`，只在同步库不新于系统时安全。

旧机器更新工作副本用 `jj git fetch` 或 `git pull`；`setup-secrets` 只读工作副本，不拉远端。

## 只读检查

```bash
mise bootstrap --dry-run     # hook 与 bootstrap task 只打印
mise bootstrap status
mise bootstrap plan
mise dot diff
```

## 提交前扫描

[`.pre-commit-config.yaml`] 的 gitleaks hook 运行 `jj diff --git | gitleaks stdin`，扫描工作副本相对父提交的 diff。`.git/hooks/` 没有安装钩子，提交前手动运行：

```bash
jj status
prek run --all-files
```

先跑 `jj status` 让工作副本快照落定；否则 hook 里的 `jj diff` 会更新 git index，prek 误报 `files were modified by this hook`。`prek` 由 [`conf.d/packages.toml`] 的 `pacman:prek` 安装。

## 任务

`mise tasks` 列出全部任务及说明。`setup-all` 不运行 `xray-*` 与 `secrets-encrypt`，这些任务手动执行。`xray-deploy`、`xray-gen-singbox` 需要 `ansible-playbook`，`xray-gen-keys` 需要 `python3`、`python-yaml`、`python-cryptography`，都不随 `setup-all` 安装。

`setup-desktop` 拒绝 root 与 `HOME=/root`；需要系统权限的步骤内部走 sudo。日志函数来自 [`lib/log.sh`]：`info`、`ok`、`warn`（打印后继续）、`err`（调用方随后退出）。

实现：[`tasks/`]、[`conf.d/hooks.toml`]、[`.pre-commit-config.yaml`]。

[`conf.d/dotfiles.toml`]: ../conf.d/dotfiles.toml
[`conf.d/hooks.toml`]: ../conf.d/hooks.toml
[`conf.d/packages.toml`]: ../conf.d/packages.toml
[`dotfiles/`]: ../dotfiles/
[`tasks/`]: ../tasks/
[`lib/log.sh`]: ../lib/log.sh
[`.pre-commit-config.yaml`]: ../.pre-commit-config.yaml
