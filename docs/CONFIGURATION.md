# 配置参考

[`conf.d/`] 的每个文件拥有自己声明的表，按名称即可定位：`dotfiles.toml` 家目录文件清单，`tools.toml` 工具与 postinstall，`packages.toml` pacman / flatpak-user 包，`system.toml` `/etc` 文件、服务、账号与登录 shell，`mirrors.toml` 镜像与超时，`hooks.toml` bootstrap hooks，`fx.toml` fx 配置目录，`age.toml` age 策略。

## 写入位置

`config.toml` 的 `write_targets.dotfiles` 指向 [`conf.d/dotfiles.toml`]，`mise dot add` 写入那里。`write_targets.tools` 与 `write_targets.packages` 未设置，`mise use -g` / `mise bootstrap packages use -g` 会写进根 `config.toml`；要维持 `conf.d/` 分层，直接编辑已有声明，`mise use -g <tool>@<version>` 对已声明工具会更新原来的全局配置文件。

## dotfiles 部署

- `symlink`（省 `mode` 的空表）：源文件软链到目标，改源即生效；`mise dot add <已托管路径>` 把本机编辑回存源树。
- `symlink-each` + `manifest = "git"`：目标保持真实目录，只把 git 索引里的文件逐个软链，运行时产物留在真实目录。
- `template`：源在 [`templates/`]，值取自 [`local/machine.toml`]，apply 时渲染成真实文件；同目录的 `symlink-each` 用 `exclude` 排除它，避免两个条目声明同一个目标。

模式说明与完整清单见 [`conf.d/dotfiles.toml`] 的注释。

## 本机模板

`local/machine.toml` 不入库，从 [`local/machine.example.toml`] 复制后按本机填写。模板 [`templates/mpv/mpv.conf.tera`] 读 `[mpv]`，[`templates/umbriel/outputs.toml.tera`] 读 `[[output]]`，改值后 `mise dot apply` 重新渲染。缺这个文件时模板只渲染静态部分并写入 `[err]` 注释，`pre-dotfiles` hook 打印 `[err]`，其余条目照常应用。

## fx、systemd 与 postinstall

`~/.fx` 不走 dotfiles：[`conf.d/fx.toml`] 把 `FX_HOME` 指向源树里的真实目录 `dotfiles/.fx`，原因与入库范围在文件注释里。`~/.config/systemd/user` 的三个单元以 `symlink-each` + `manifest = "git"` 部署，行为见各单元文件。`[tools]` 中三个带 postinstall 的工具是 `github:intel/intel-one-mono`、`github:amzxyz/rime-wanxiang`、`github:nota-daw/nota`，落地逻辑在 [`post-install/`]，目录与版本定位由 [`lib/mise-tool.sh`] 提供；`when = "always"` 让每次 `mise install` 能补回被删的目标，脚本按 marker 幂等跳过。

## 字体与镜像

字体顺序由 [`dotfiles/.config/fontconfig/fonts.conf`] 固定：界面与中文回退用 Sarasa Gothic SC / Sarasa Mono SC，等宽主字体 Intel One Mono，Nerd 图标回退 MesloLGMDZ Nerd Font。

[`conf.d/mirrors.toml`] 设置各语言下载镜像、超时与 `url_replacements`，修改前先读文件注释里的实测记录与约束（`node.mirror_url` 末尾斜杠、`GOSUMDB`、`MISE_GO_SKIP_CHECKSUM`）。[`conf.d/hooks.toml`] 的四个 hook 与注意事项也在文件注释里；`bootstrap.files` 写 `/etc` 需要 root，`bootstrap.directories` 必须显式声明父目录，缺父目录会中止 bootstrap。

## 不入库的路径

| 路径或模式 | 原因 |
| --- | --- |
| `xray/node.yml`、`xray/inventory.yml` | 节点身份与真实 VPS 地址；密文在 `secrets/`，模板入库 |
| `local/machine.toml` | 本机描述；示例入库 |
| `dotfiles/.fx/**` | fx 运行时产物；放行 `AGENTS.md`、`mcp.json`、`settings.json`、`themes/**` |
| `dotfiles/.config/bash/conf.d/*KEY.sh` | 密钥明文兜底 |
| `dotfiles/.config/gh/hosts.yml` | gh OAuth token |
| `dotfiles/.ssh/**` | ssh 白名单，放行 `authorized_keys`、`id_ed25519.pub`、`known_hosts` |
| `.DS_Store`、`*.swp`、`*.tmp`、`*.log`、`*.png`、`*.jpg`、`*.jpeg`、`__pycache__/`、`.ruff_cache/` | 编辑器杂项、缓存、壁纸 PNG |

`symlink-each` 的目标是真实目录，运行时产物留在真实目录，所以没有对应的 ignore 行。`secrets/` 的 `.age` 密文、`recipient.txt`、`manifest.toml` 入库，明文只在 `$HOME`。完整规则见 [`.gitignore`] 与 [`conf.d/dotfiles.toml`]。

实现：[`config.toml`]、[`conf.d/`]、[`.gitignore`]、[`templates/`]、[`post-install/`]。

[`config.toml`]: ../config.toml
[`conf.d/`]: ../conf.d/
[`conf.d/dotfiles.toml`]: ../conf.d/dotfiles.toml
[`conf.d/fx.toml`]: ../conf.d/fx.toml
[`conf.d/hooks.toml`]: ../conf.d/hooks.toml
[`conf.d/mirrors.toml`]: ../conf.d/mirrors.toml
[`.gitignore`]: ../.gitignore
[`templates/`]: ../templates/
[`templates/mpv/mpv.conf.tera`]: ../templates/mpv/mpv.conf.tera
[`templates/umbriel/outputs.toml.tera`]: ../templates/umbriel/outputs.toml.tera
[`local/machine.toml`]: ../local/machine.toml
[`local/machine.example.toml`]: ../local/machine.example.toml
[`dotfiles/.config/fontconfig/fonts.conf`]: ../dotfiles/.config/fontconfig/fonts.conf
[`post-install/`]: ../post-install/
[`lib/mise-tool.sh`]: ../lib/mise-tool.sh
