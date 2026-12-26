# dotfiles (mise)

本仓库是 Arch + umbriel 工作站的全局 mise 配置，位于 `~/.config/mise`。`mise bootstrap` 按 [`config.toml`] 与 [`conf.d/`] 中的声明收敛工具、系统包、`/etc` 文件、服务、账号和家目录文件；[`tasks/`] 执行声明式段落之外需要立即应用、编译、解密或远端操作的工作；[`post-install/`] 把 mise 装好的工具数据落到用户目录；[`xray/`] 与 [`post-install/zrythm/`] 是两个有独立文档的域。

文中 **bootstrap** 指 `mise bootstrap` 按全部配置声明把本机收敛到目标状态的流程；**dotfiles 条目** 是 [`conf.d/dotfiles.toml`] 的 `[dotfiles]` 表里一条 `"<目标路径>" = {...}` 声明，由 `mise dot apply` 从 [`dotfiles/`] 源树部署到 `$HOME`，`mode` 取 `symlink`、`symlink-each` 或 `template`（规则见“修改配置”）；**task** 是 [`tasks/`] 下通过 `mise run <name>` 执行的脚本；**postinstall** 是 [`conf.d/tools.toml`] 的 `[tools]` 条目在工具安装或升级后运行的钩子，脚本在 `post-install/<tool>/`。`mise dot` 是 `mise dotfiles` 的别名，`mise bootstrap dotfiles` 与 `mise dotfiles` 等价。

常用入口：

```bash
mise run setup-all     # 声明式收敛 + 全量升级 + 同步任务
mise bootstrap         # 只做声明式收敛；写 /etc 与变更服务时需要 sudo
mise tasks             # 权威任务列表
mise ls                # 已安装工具与当前版本
```

## 目录与职责

```text
~/.config/mise/
├── config.toml           # 根配置：[settings]（全局默认与 write_targets）
├── conf.d/               # 全局配置分片；mise config ls 逐个列出
│   ├── age.toml          #   [env]                 age 的后量子策略（AGE_PQC_REQUIRED）
│   ├── dotfiles.toml     #   [dotfiles]            家目录文件清单
│   ├── fx.toml           #   [env]                 fx 的配置目录 FX_HOME
│   ├── hooks.toml        #   [bootstrap.hooks]     声明式段覆盖不到的命令
│   ├── mirrors.toml      #   [env] + [settings]    下载镜像与 URL 替换
│   ├── packages.toml     #   [bootstrap.packages]  pacman / flatpak-user 包
│   ├── system.toml       #   [bootstrap.*]         文件、目录、服务、账号、登录 shell
│   └── tools.toml        #   [tools]               版本化工具与 postinstall
├── dotfiles/             # 家目录源树：相对路径即 $HOME 下的目标路径
├── templates/            # mode = "template" 的模板源，值来自 local/machine.toml
├── local/                # machine.toml（不入库）与 machine.example.toml（入库）
├── lib/                  # 共用库：log.sh（日志）与 mise-tool.sh（postinstall 定位）
├── post-install/         # 工具落地脚本：intel-one-mono、rime-wanxiang、zrythm
├── secrets/              # 密钥密文、manifest.toml、manifest.py、recipient.txt
├── tasks/                # mise 任务；脚本名即任务名
├── xray/                 # 代理域：VPS 部署与本地 sing-box 客户端配置
└── README.md
```

`conf.d/` 的每个文件拥有自己声明的表；`tasks/` 拥有可执行流程；`post-install/` 拥有工具落地实现；`dotfiles/` 拥有家目录源文件；`templates/` 拥有渲染模板。`xray/` 与 `post-install/zrythm/` 的详细说明属于各自 README，根 README 只保留入口和跨域约束。

实现入口：[`config.toml`]、[`conf.d/`]、[`tasks/`]、[`post-install/`]、[`lib/log.sh`]。

## 收敛与升级

`mise run setup-all` 是唯一聚合入口，按以下顺序运行：

1. `mise bootstrap`：按 `mise bootstrap --help` 列出的阶段收敛；[`conf.d/hooks.toml`] 的 `pre-packages` hook 在 packages 阶段前运行 `sudo pacman -Syu --noconfirm`、确保 `flatpak` 已安装，并把用户的 `flathub` remote 指向 `https://mirrors.ustc.edu.cn/flathub` 并带 `--no-follow-redirect`（USTC 是对象缓存，未命中的对象由 302 回源）。
2. `mise install`、`mise upgrade`：安装缺失工具并升级到配置请求的版本。
3. `setup-tuning` → `setup-desktop` → `setup-build` → `setup-secrets` → `setup-zrythm`：依次运行同步任务。

`mise bootstrap` 失败时（包括 `pacman -Syu` 失败中止 bootstrap），`setup-all` 补跑 `mise bootstrap --skip packages`，跳过 packages 阶段和 `pre-packages` hook，继续收敛账号、文件、服务与 dotfiles。`mise install`、`mise upgrade` 以及每个 `setup-*` 步骤失败都只打印 `[warn]` 并继续，`setup-all` 最终仍以 0 退出；失败项留在 warn 输出里，可单独用 `mise run <task>` 重跑。`setup-zrythm` 排在 `setup-secrets` 之后，因为 MCP 阶段读取 `setup-secrets` 解出的 `ZRYTHM_MCP_SECRET`。

**升级只通过 `setup-all` 或完整的 `mise bootstrap` 做。** `pre-packages` hook 把同步库与系统整体升级放在 mise 发 `pacman -S --needed` 之前；`mise bootstrap packages upgrade`、`mise bootstrap packages apply --update` 与 `mise bootstrap packages use` 都不运行这个 hook：`upgrade` 刷新 metadata 后只升级声明中已安装的包，`apply --update` 刷新 metadata 后只装缺包，`use` 与不带 `--update` 的 `apply` 发 `pacman -S --needed`；这些命令绕过了整体升级，只在同步库不新于系统时安全。`setup-all` 的 `bootstrap` 步骤把 `sudo pacman -Syu` 放在 `pre-packages` hook 里，任务本身不再单独调用 pacman。

新机器从空目录开始：

```bash
sudo pacman -Syu git mise
git clone <repo> ~/.config/mise
cd ~/.config/mise
cp local/machine.example.toml local/machine.toml   # 按本机改 [mpv] 与 [[output]]
mise trust
mise bootstrap --yes
```

`local/machine.toml` 不入库；`cp` 之后把 `[mpv]` 的 `gpu_api` / `hwdec` 与 `[[output]]` 的输出名、模式、缩放、位置改成实际值。`mise bootstrap --yes` 跳过确认提示，并执行 `pre-packages` hook 中的系统升级。旧机器更新工作副本用 `jj git fetch`（jj 仓库）或 `git pull`（纯 git 仓库）；`setup-secrets` 只读工作副本里的 `secrets/`，不拉取远端。

不改动任何东西的检查：

```bash
mise bootstrap --dry-run     # 打印将执行的改动；hook 与 bootstrap task 只打印
mise bootstrap status        # 列出每个配置资源的当前状态
mise bootstrap plan          # 并排显示当前与期望
mise dot diff                # 列出 mise dot apply 将做的变更
```

[`.pre-commit-config.yaml`] 只定义一个 gitleaks hook，entry 为 `jj diff --git | gitleaks stdin`；扫描范围是 jj 工作副本相对父提交的 diff，`.git/hooks/` 没有安装这个钩子，提交前手动运行：

```bash
jj status
prek run --all-files
```

**在 jj 工作副本里，运行 `prek` 前先执行 `jj status`。** `jj status` 让工作副本快照落定；否则 hook 中的 `jj diff` 会更新 git index，prek 会误报 `files were modified by this hook` 并失败。`prek` 由 [`conf.d/packages.toml`] 的 `pacman:prek` 安装。

实现入口：[`tasks/setup-all`]、[`conf.d/hooks.toml`]、[`.pre-commit-config.yaml`]。

## 修改配置

| 要改什么 | 改哪里 | 应用方式 |
| --- | --- | --- |
| 家目录配置 | `dotfiles/` 源树 | `mise dot apply` |
| 纳管新路径 | `conf.d/dotfiles.toml` | `mise dot add ~/.config/xxx` |
| 工具版本 | `conf.d/tools.toml` | `mise install` / `mise upgrade` |
| 系统包 | `conf.d/packages.toml` | `mise bootstrap packages apply`；升级走 `setup-all` |
| `/etc` 文件、服务、账号、登录 shell | `conf.d/system.toml` | `mise bootstrap files apply`、`services apply`、`accounts apply`、`user apply` |
| 本机模板值 | `local/machine.toml` | `mise dot apply` |
| 镜像、超时、URL 替换 | `conf.d/mirrors.toml` | 下一次 mise 命令加载配置时生效 |
| 密钥与明文 | `secrets/manifest.toml` | `mise run secrets-encrypt` / `mise run setup-secrets`（见“密钥与明文”） |

`config.toml` 的 `write_targets.dotfiles` 让 `mise dot add` 把新条目写进 `conf.d/dotfiles.toml`。`write_targets.tools` 与 `write_targets.packages` 未设置，因此新工具的 `mise use -g` 与新包的 `mise bootstrap packages use -g` 写入根 `config.toml`；要保持 `conf.d/` 分层，直接编辑 `conf.d/tools.toml` / `conf.d/packages.toml` 中已有的声明（`mise use -g <tool>@<version>` 对已声明工具会更新声明它的全局配置文件）。

`conf.d/dotfiles.toml` 中省略 `mode` 的空表条目（`"~/.config/bat" = {}`）以 `symlink` 部署：`dotfiles/` 下的源文件软链到目标路径，改源即生效，`mise dot add <已托管路径>` 把本机编辑回存源树。`mode = "symlink-each"` 与 `manifest = "git"` 让目标保持真实目录，只把 git 索引中已跟踪的文件逐个软链过去，程序运行时产物因此留在真实目录而不进入源树；完整清单见 [`conf.d/dotfiles.toml`]。`mode = "template"` 的源在 [`templates/`]，值从 `local/machine.toml` 读取，apply 时渲染成真实文件；同目录的 `symlink-each` 条目用 `exclude` 排除该目标（`~/.config/mpv` 排除 `mpv.conf`，`~/.config/umbriel` 排除 `outputs.toml`），否则两个条目声明同一个目标会冲突。

`local/machine.toml` 不入库，新机器按 [`local/machine.example.toml`] 复制后填实际值。模板 [`templates/mpv/mpv.conf.tera`] 读取 `[mpv]` 的 `gpu_api` / `hwdec`；模板 [`templates/umbriel/outputs.toml.tera`] 读取 `[[output]]` 的 `name` / `internal` / `mode` / `scale` / `position` / `comment`；改值后由 `mise dot apply` 重新渲染。**缺 `local/machine.toml` 时模板只渲染静态部分并写入 `[err]` 注释，[`conf.d/hooks.toml`] 的 `pre-dotfiles` hook 打印 `[err]`，其余 dotfiles 条目照常应用。**

`~/.fx`（fx coding agent）不进入 `[dotfiles]` 表：[`conf.d/fx.toml`] 设置 `FX_HOME="$HOME/.config/mise/dotfiles/.fx"`，让 fx 直接使用源树里的真实目录。fx 用 `O_NOFOLLOW` 打开 `settings.json` 并要求链接计数为 1，目录本身是 symlink 时会报 `durable_path_unsafe`，所以 `~/.fx` 不软链；`dotfiles/.fx` 只入库 `AGENTS.md`、`mcp.json`、`settings.json`、`themes/`，会话、日志、历史等运行时产物由根 `.gitignore` 排除。fx 启动时把该目录收紧为 0700、`settings.json` 收紧为 0600，工作副本与仓库里的权限位不同属正常。

`~/.config/systemd/user` 随 dotfiles 以 `symlink-each` + `manifest = "git"` 部署，单元不在 `[bootstrap.linux.systemd.units]` 声明：[`dotfiles/.config/systemd/user/qb-server.service`] 由 `graphical-session.target` 拉起（`After` 等 Wayland 环境就绪，`PartOf` 随会话停止，`SuccessExitStatus=130 143`）；[`dotfiles/.config/systemd/user/sing-box.service`] 没有 `[Install]`，只由 `proxy-on` / `proxy-off` 手动 `start` / `stop`，从不 `enable`；[`dotfiles/.config/systemd/user/removable-mount@.service`] 由 udev 的 `SYSTEMD_USER_WANTS` 拉起。

[`conf.d/tools.toml`] 的 `[tools]` 按来源分五类：语言运行时（`core:*`）、GitHub Release 成品（`aqua:*` / `github:*`）、语言生态工具（`npm:` / `go:` / `cargo:`）、纯资产（GitHub Release zip + postinstall）与用户级配置应用（GitHub Release + postinstall + setup task）。三项带 postinstall 的工具是：`github:intel/intel-one-mono`（`when = "always"`，[`post-install/intel-one-mono/install.sh`] 把 `IntelOneMono-*.ttf` 硬链接或复制到 `~/.local/share/fonts/intel-one-mono`，`fc-cache`，`OFL.txt` 从安装目录、`gh api` 或 raw.githubusercontent.com 获取，失败只 warn，marker 跳过已最新）；`github:amzxyz/rime-wanxiang`（`when = "always"`，[`post-install/rime-wanxiang/install.sh`] 复制 YAML、词库、OpenCC 与 Lua 到 `~/.local/share/fcitx5/rime`，`rime_deployer --build`，并在 fcitx5 停止时把 `rime` 注册进 `~/.config/fcitx5/profile`，构建失败 warn 且不写 `.wanxiang-version` 标记以便下次重试）；`github:zrythm/zrythm`（`when = "install"` 加 `|| true`，只在真正安装 / 升级后刷新桌面项，失败不回滚 AppImage；日常收敛用 `setup-zrythm -- desktop`）。[`lib/mise-tool.sh`] 用 `MISE_TOOL_INSTALL_PATH` / `MISE_TOOL_VERSION` 定位安装目录，手动运行时回退 `mise where`。

字体顺序由 [`dotfiles/.config/fontconfig/fonts.conf`] 固定：中文界面用 `pacman:ttf-sarasa-gothic` 的 Sarasa UI SC，等宽主字体是 Intel One Mono（0.614em 一格），中文回退 Sarasa Mono SC，Nerd 图标回退 MesloLGMDZ Nerd Font。

[`conf.d/mirrors.toml`] 在 `[env]` 设置 Go / Rust / Node / npm / PyPI 下载镜像与 HTTP 超时，在 `[settings]` 设置 `node.mirror_url`、`fetch_remote_versions_timeout = "60s"` 与 `pypi.registry_url`，并在 `[settings.url_replacements]` 把 GitHub、raw.githubusercontent.com 与 crates.io index 重写到镜像。改动时必须保留两条约束：`node.mirror_url` 的末尾斜杠不能删，缺斜杠时 mise 的 URL join 会吞掉路径末段并得到 404；不要设置 `GOSUMDB`，`GOPROXY` 可用时 go 会自动走 `<proxy>/sumdb/`，手写 `GOSUMDB=sum.golang.org` 会改为请求 `<proxy>/tile/...` 而 404。`MISE_GO_DOWNLOAD_MIRROR` 指向的 aliyun `/golang` 不提供 `.sha256`，因此必须同时保留 `MISE_GO_SKIP_CHECKSUM=1`，代价是 Go 工具链包跳过 SHA-256 校验；换回官方下载源时两项一起删除。完整的镜像实测记录在文件注释里。

[`conf.d/hooks.toml`] 定义四个 `[bootstrap.hooks]`：`pre-dotfiles` 在 `local/machine.toml` 缺失时打印 `[err]` 后继续；`post-dotfiles` 运行 `bat cache --build`（失败忽略）；`pre-packages` 执行 `pacman -Syu` 并配置 flatpak remote；`final` 重载 udev 规则并运行 `flatpak update --user -y`，两者失败只 `[warn]`。`bootstrap.files` 写 `/etc` 需要 root，`bootstrap.directories` 必须显式声明父目录，缺父目录会中止 bootstrap。

实现入口：[`conf.d/dotfiles.toml`]、[`conf.d/tools.toml`]、[`conf.d/system.toml`]、[`conf.d/mirrors.toml`]、[`conf.d/hooks.toml`]、[`config.toml`]。

## 任务

`mise tasks` 列出全部任务，下表按工作流顺序排列。

| 任务 | 作用 | 运行身份 |
| --- | --- | --- |
| `setup-all` | 聚合入口，按“收敛与升级”的顺序运行 | 用户；系统写入由内部 sudo 提权 |
| `setup-tuning` | 立即应用桌面调优并体检，幂等 | 用户；内部 sudo |
| `setup-desktop` | dconf 写 GTK / GSettings 5 项；按 `user-dirs.dirs` 建 XDG 目录；删除空的本地化旧目录 | 用户（拒绝 root 与 `HOME=/root`） |
| `setup-build` | 编译 `qb-open`（musl 静态）并导出壁纸 PNG；成品已存在时跳过对应构建 | 用户 |
| `setup-secrets` | 把 `secrets/` 密文解密回 `$HOME` 各路径；冲突默认中止，`-- --force` 覆盖 | 用户 |
| `setup-zrythm` | Zrythm 桌面项与 MCP 设置；`-- desktop` / `-- mcp` 可单独运行 | 用户；Zrythm 运行中时 mcp 段失败 |
| `secrets-encrypt` | 把 `secrets/manifest.toml` 里的明文加密成 age 密文；只写文件 | 用户 |
| `xray-deploy` | 部署 / 收敛 VPS 上的 xray；要求 `node.yml` 与 `inventory.yml` 已存在 | 用户运行 ansible，远端以 root 执行 |
| `xray-gen-keys` | 生成 / 轮换 REALITY 密钥；`-- --force` 才覆盖已有身份 | 用户 |
| `xray-gen-singbox` | 从 `node.yml` / `inventory.yml` 生成并校验 `~/.config/sing-box/config.json`；不连 VPS | 用户 |

`setup-all` 不运行 `xray-*` 与 `secrets-encrypt`，这些任务手动执行；`xray-deploy` 与 `xray-gen-singbox` 需要 `ansible-playbook`，`xray-gen-keys` 需要 `python3`、`python-yaml` 与 `python-cryptography`，这些依赖不随 `setup-all` 安装。`setup-secrets` 只读工作副本中的 `secrets/`：缺 `secrets/manifest.toml` 时提示先同步工作副本，缺某份密文时提示生成或同步工作副本。

[`lib/log.sh`] 是 `tasks/` 与域脚本共用的日志定义：`info` 表示进行中，`ok` 表示成功，`warn` 表示可恢复失败（打印后继续），`err` 表示不可恢复失败（调用方随后 `exit 1`）。任务的单行说明来自脚本头部的 `#MISE description`。

实现入口：[`tasks/`]、[`lib/log.sh`]。

## 密钥与明文

**密钥** 在本仓库指 `secrets/manifest.toml` 中列出的、位于 `$HOME` 下的一个文件，类型不限：环境变量文件、SSH 私钥、gh token、xray 节点身份与普通配置都走同一条路径。明文留在本机，密文放在 [`secrets/`]，[`secrets/manifest.toml`] 的 `[secrets]` 表把密文文件名映射到 `$HOME` 下的相对路径。

| 做什么 | 命令 |
| --- | --- |
| 改了本地密钥，重新加密 | `mise run secrets-encrypt` |
| 新机器恢复密钥明文 | `mise run setup-secrets` |
| 覆盖本机与密文不同的明文 | `mise run setup-secrets -- --force` |

`secrets-encrypt` 不接受参数，加密哪些文件完全由 `[secrets]` 表决定。新增密钥的流程是：明文放在 `$HOME` 下的目标路径，`[secrets]` 表加入一条 `"<密文文件名>" = "<$HOME 相对路径>"`，然后运行 `mise run secrets-encrypt`。清单由 [`secrets/manifest.py`] 解析：非法 TOML、缺少 `[secrets]` 表、值不是字符串、名字或目标为空，都会在解析阶段以非零退出并打印 `清单解析失败`。加密时对每条记录检查密文是否已最新：密文头中的收件人 stanza 与当前 [`secrets/recipient.txt`] 生成的一致，且用私钥解出的内容等于明文时跳过；收件人改变时即使明文没变也会重写密文；密文存在但缺少私钥时 warn 跳过；明文不存在时 warn 跳过；其余情况用 `age -R` 重写对应的 `.age` 文件。

`setup-secrets` 只接受 `--force` 一个参数。任务先解析清单，再把每条密文解到临时目录；任何密文缺失或解密失败都会在执行第二遍前中止，因此不会出现部分目标已更新、部分未更新的半成品状态。已有目标与密文内容不同时，未加 `--force` 会打印 `与密文不一致，没有覆盖（确认丢弃本地改动就加 --force）` 并中止；`--force` 时打印 `[warn] 覆盖 <target>` 后覆盖。第二遍落盘时复用已有文件权限，新文件默认 0600；`~/.ssh` 目录在创建时 `chmod 700`。任务读工作副本的 `secrets/`，不碰 git、不拉远端；缺 `secrets/manifest.toml` 时报告工作副本未同步到位，提示 jj 仓库让工作副本跟上远端、git 仓库执行 `git pull`。

age 的收件人公钥在 [`secrets/recipient.txt`]，类型是 `mlkem768x25519`（ML-KEM-768 + X25519 混合，后量子安全）；私钥在 `~/.config/age/keys.txt`（可用 `AGE_IDENTITY` 指定其他路径），只在本机、不入库。**要备份的是 `~/.config/age/keys.txt`。** 私钥丢失后密文无法解开，只能到各家服务轮换密钥。`conf.d/age.toml` 设置 `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT`：用非后量子（X25519）密钥加密会被 age 直接拒绝，解密非后量子旧密文仍允许；设成 `YES` 会连解密一起禁掉。

gh 的登录凭据按文件纳管：`~/.config/gh/hosts.yml` 对应 `secrets/gh-hosts.yml.age`，`~/.config/gh/config.yml` 无密钥并入库。换 token 时用 `gh auth login --insecure-storage`：默认的 keyring 存储会删掉文件里的 `oauth_token`，之后的 `secrets-encrypt` 就会把没有 token 的版本加密进仓库；之前用 keyring 登录过的机器先执行 `gh auth logout --no-revoke`，否则写入的明文 token 会被 keyring 里的旧凭据盖住。轮换凭据后，其他机器删除本地 `~/.config/gh/hosts.yml` 后运行 `mise run setup-secrets`，直接运行会被“与密文不一致”的守卫拦下。

`secrets-encrypt` 只写密文，不提交也不推送；密文入库走正常的 jj / git 流程。

实现入口：[`secrets/manifest.toml`]、[`secrets/manifest.py`]、[`tasks/secrets-encrypt`]、[`tasks/setup-secrets`]、[`conf.d/age.toml`]。

## ssh

`~/.ssh` 中三个文件由 dotfiles 以软链部署并入库，私钥单独由 age 加密保管。

| 路径 | 部署方式 | 入库 |
| --- | --- | --- |
| `~/.ssh/known_hosts` | symlink → `dotfiles/.ssh/known_hosts` | 是 |
| `~/.ssh/id_ed25519.pub` | symlink → `dotfiles/.ssh/id_ed25519.pub` | 是 |
| `~/.ssh/authorized_keys` | symlink → `dotfiles/.ssh/authorized_keys` | 是 |
| `~/.ssh/id_ed25519` | 明文在 `$HOME`；密文 `secrets/id_ed25519.age` | 否 |
| `~/.ssh/` | 目录权限 `0700` | — |

`~/.ssh` 的 0700 权限由两处保证：`setup-secrets` 创建目录时 `chmod 700`，[`conf.d/dotfiles.toml`] 的 `"~/.ssh" = { permissions = "0700" }` 在每次 apply 时收敛；permissions 条目只收敛已存在的目录，不负责创建目录。根 [`.gitignore`] 对 `dotfiles/.ssh/**` 使用白名单，只放行上面三个文件，新增文件默认不入库，要入库必须在 `.gitignore` 补一条 `!dotfiles/.ssh/<文件>`。

ssh 连接新主机时会把主机密钥追加进 `known_hosts`，经 symlink 直接落到源文件，`git status` 能看到改动。主机密钥变化或换 VPS 后删除条目，对源文件执行 `ssh-keygen -R <host> -f ~/.config/mise/dotfiles/.ssh/known_hosts`；`ssh-keygen -R` 会用普通文件替换 symlink，所以不要对 `~/.ssh/known_hosts` 运行这条命令。改的是源文件，链接过去即为新内容，不需要 `mise dot apply`。

实现入口：[`conf.d/dotfiles.toml`]、[`.gitignore`]、[`tasks/setup-secrets`]。

## 不入库的路径

根 [`.gitignore`] 忽略以下路径：

| 路径或模式 | 原因 |
| --- | --- |
| `xray/node.yml`、`xray/inventory.yml` | 节点身份（REALITY 私钥 / uuid / short_id 与服务端参数）和真实 VPS 地址；密文在 `secrets/`，模板 `node.template.yml` / `inventory.template.yml` 入库 |
| `local/machine.toml` | 本机描述；示例 `local/machine.example.toml` 入库 |
| `dotfiles/.fx/**` | fx 运行时产物与凭据；放行 `AGENTS.md`、`mcp.json`、`settings.json`、`themes/**` |
| `dotfiles/.config/bash/conf.d/*KEY.sh` | 密钥明文兜底；实际的 `API_KEY.sh` 落在 symlink-each 的真实目录 `~/.config/bash/conf.d/`，这条规则只兜底源树中出现同名文件 |
| `dotfiles/.config/gh/hosts.yml` | gh OAuth token；`config.yml` 无密钥并入库 |
| `dotfiles/.ssh/**` | ssh 白名单；放行 `authorized_keys`、`id_ed25519.pub`、`known_hosts` |
| `.DS_Store`、`*.swp`、`*.tmp`、`*.log`、`*.png`、`*.jpg`、`*.jpeg`、`__pycache__/`、`.ruff_cache/` | 编辑器与系统杂项、缓存、壁纸 PNG |

`symlink-each` 条目的目标是真实目录，程序运行时产物留在真实目录而不进入源树，因此没有对应的 ignore 行：`~/.config/bash/conf.d/API_KEY.sh`、`~/.config/jj/repos/`、`~/.config/nvim/lazy-lock.json`、`~/.config/qutebrowser/qsettings/`、`~/.local/bin/scripts/qb-open`、`~/.local/share/wallpapers/` 下的 SVG 与 PNG。`qutebrowser` 的 `bookmarks/urls` 与 `quickmarks` 是入库文件，浏览器经软链直接改源文件，`git status` 能看到改动。`~/.config/go/env` 不由 dotfiles 部署，而是 `go env -w` 写出的运行时文件；Go 镜像由 [`conf.d/mirrors.toml`] 的 `[env]` 注入。

`manifest = "git"` 的 `symlink-each` 条目只部署 git 索引中已跟踪的文件；新增到这些目录的文件在进入索引前不会软链到真实目录。`secrets/` 中的 `.age` 密文、`secrets/recipient.txt` 与 `secrets/manifest.toml` 入库，明文只在 `$HOME`。

实现入口：[`.gitignore`]、[`conf.d/dotfiles.toml`]。

## 代理域 xray

[`xray/`] 管理 VPS 端的 xray（VLESS + REALITY + Vision）与本地客户端配置。`xray/node.yml` 保存节点身份（REALITY 私钥、公钥、uuid、short_id）与服务端参数（端口 8443、dest、SNI、flow）；`xray/inventory.yml` 保存真实 VPS 地址，单节点，`ansible.cfg` 指定 `inventory = inventory.yml`。两份文件不入库，密文在 `secrets/xray-node.yml.age` 与 `secrets/xray-inventory.yml.age`，换机器用 `mise run setup-secrets` 恢复；模板 [`xray/node.template.yml`] 与 [`xray/inventory.template.yml`] 入库，不含真实值。

**REALITY 密钥只能生成一次。** 它是节点身份，重算等于换节点，已有客户端会立即断连；`xray-gen-keys` 在四个密钥字段已填满时拒绝覆盖，只有显式加 `-- --force` 才轮换（字段未填满时补全），轮换后必须重跑 `xray-deploy` 与 `xray-gen-singbox`。

首次使用这些任务前手动安装依赖：`sudo pacman -S ansible`（`xray-deploy` / `xray-gen-singbox`）、`sudo pacman -S python-yaml python-cryptography`（`xray-gen-keys`）；这些依赖不随 `setup-all` 安装。`setup-all` 只通过通用 `setup-secrets` 恢复两份节点明文，不连接 VPS，也不生成客户端配置。

已有一台 VPS 的节点身份时：

```bash
mise run xray-deploy       # 部署 / 收敛 VPS；单节点断言
mise run xray-gen-singbox  # 本地生成并校验 ~/.config/sing-box/config.json
proxy-on                   # 启动 sing-box 并设置 qb-server 的 content.proxy
```

新本地机器只需要客户端时：`mise run setup-secrets` → `mise run xray-gen-singbox` → `proxy-on`。换 VPS 时改 `xray/inventory.yml` 的地址，再按 [`xray/README.md`] 的“换 VPS”步骤重跑 `mise run secrets-encrypt`、`mise run xray-deploy` 与 `mise run xray-gen-singbox`；换密钥是 `mise run xray-gen-keys -- --force` → `mise run secrets-encrypt` → `mise run xray-deploy` → `mise run xray-gen-singbox`。完整文件表、四种日常场景、服务端参数与故障排查见 [`xray/README.md`]。

`~/.config/sing-box/config.json` 是派生文件，由 `xray-gen-singbox` 从 `node.yml` / `inventory.yml` 渲染并运行 `sing-box check` 校验，不通过就中止；每个字段的源头都在两份明文里，所以它不入库也不进密文库。生成时若 `sing-box` 用户单元正在运行，任务重启它以加载新配置，重启失败只 warn。`xray-deploy` 与 `xray-gen-singbox` 都断言 `inventory.yml` 只有一台主机，多节点需要先把身份拆到 `xray/host_vars/<host>.yml`，当前结构不支持多台。

实现入口：[`xray/README.md`]、[`tasks/xray-deploy`]、[`tasks/xray-gen-singbox`]、[`tasks/xray-gen-keys`]、[`dotfiles/.local/bin/scripts/proxy-on`]、[`dotfiles/.local/bin/scripts/proxy-off`]。

## Zrythm

[`post-install/zrythm/`] 管理 Zrythm 2.0 alpha AppImage 的桌面资源与 MCP server 设置；完整契约、token 轮换与使用步骤在 [`post-install/zrythm/README.md`]。`mise run setup-zrythm` 运行两个阶段，`-- desktop` 或 `-- mcp` 可以单独运行：

- `desktop`：[`post-install/zrythm/desktop.sh`] 从 AppImage 抽出 `share/` 里的 `.desktop`、图标与 MIME 到 `~/.local/share`，把 `Exec` 改为 `~/.local/bin/scripts/zrythm`，并刷新桌面与 MIME 缓存；不需要密钥。
- `mcp`：[`post-install/zrythm/mcp.py`] 从 stdin 读取 `ZRYTHM_MCP_SECRET`（来自 `API_KEY.sh`，由 `setup-secrets` 解出），只把 SHA-256 写进 `~/.config/Zrythm.org/Zrythm.conf` 的 `[General]` 段：`mcpEnabled=true`、`mcpPort=7777`、`mcpTokens=fx|full|<sha256>`。其他 section 与 token 保持不变，`fx` token 被替换。Zrythm 运行时会用内存里的旧设置覆盖文件，所以 `mcp` 段检测到 Zrythm 正在运行时直接失败并提示关闭后重跑。

**`setup-zrythm -- mcp` 需要 `ZRYTHM_MCP_SECRET` 已解密且 Zrythm 已退出。** `setup-all` 在 `setup-secrets` 之后运行 `setup-zrythm`，失败只 warn。`conf.d/tools.toml` 的 postinstall 只负责安装或升级后刷新 `desktop` 段（`when = "install"` 加 `|| true`，失败不回滚 AppImage）；日常收敛用 `mise run setup-zrythm -- desktop`。

实现入口：[`tasks/setup-zrythm`]、[`post-install/zrythm/README.md`]、[`conf.d/tools.toml`]。

## 桌面外壳（Noctalia）

通知、顶栏、启动器、剪贴板、电源菜单、锁屏、壁纸与 polkit 认证由 Noctalia 提供，配置在 [`dotfiles/.config/noctalia/`]；[`dotfiles/.config/noctalia/config.toml`] 是 `[include]` 索引，`autoload = false` 时只加载其中列出的文件。umbriel 的 [`dotfiles/.config/umbriel/`] 中，[`dotfiles/.config/umbriel/session.toml`] 的 `[general].autostart` 只保留 `foot --server` 与 `env TERMINAL=footclient noctalia`，其他外壳功能迁到 Noctalia。

启动器 `Mod+Space`、剪贴板 `Mod+V`、电源菜单 `Mod+P` 经 `noctalia msg panel-toggle <panel>` 打开；音量、麦克风、媒体键与亮度键走 `noctalia msg`。`Mod+I` 用 `noctalia msg screenshot-region --annotate` 截图到 `~/pictures/Screenshots`，`Mod+Shift+G` 用 `noctalia msg color-pick` 取色；`Mod+G` 仍调用 `~/.config/umbriel/scripts/ocr-select`（用 `slurp-wrapper` 框选、`grim` 抓图、`tesseract -l chi_sim+eng` 识别，结果复制到剪贴板）。[`dotfiles/.config/umbriel/scripts/`] 继续保存 `ocr-select`、`slurp-wrapper`、`record`、`resize-workspace`、`toggle-tab-bar` 与 Lua 状态模块；`record` 也用 `slurp-wrapper` 与 xdg-desktop-portal 选择录制源。

「保持唤醒」（Caffeine）默认开启：[`dotfiles/.config/noctalia/hooks.toml`] 的 `[hooks].started` 在 Noctalia IPC 就绪后执行 `noctalia msg caffeine-enable`；在控制中心手动关闭只对当前会话有效。

`~/.config/noctalia/*.toml` 是手写配置的真源。Noctalia 会把 GUI 与部分 IPC 的改动写入 `~/.local/state/noctalia/settings.toml`，那一层优先级高于 `~/.config/noctalia/*.toml`；在 GUI 里调完参数后要把值搬回 [`dotfiles/.config/noctalia/`] 并删掉 `settings.toml` 里的对应条目，手写配置才会生效。剪贴板历史与通知历史只在本机 `~/.local/state/noctalia` 保存，不进 dotfiles、不跨机器同步；加密用的 master key 只在本机 `~/.local/share/noctalia/storage-key`（0600），不进 `secrets/` 清单。[`dotfiles/.config/xdg-desktop-portal-umbriel/config.toml`] 是 umbriel 桌面门户的后端配置。

实现入口：[`dotfiles/.config/noctalia/`]、[`dotfiles/.config/umbriel/session.toml`]、[`dotfiles/.config/umbriel/keybinds.toml`]、[`dotfiles/.config/xdg-desktop-portal-umbriel/config.toml`]。

## 桌面调优

[`conf.d/system.toml`] 声明桌面调优的五个项与对应服务，`mise bootstrap` 把脚本、systemd 单元、udev 规则与配置文件写入 `/etc` 与 `/usr/local/bin`；[`tasks/setup-tuning`] 让这些项立即生效并体检，幂等，不修改 `/etc` 里的声明文件。

| 内容 | 落点 | 行为 |
| --- | --- | --- |
| 关 Wi-Fi 省电 | `/usr/local/bin/wifi-powersave-off`、`/etc/systemd/system/wifi-powersave-off.service`、`/etc/udev/rules.d/99-wifi-powersave.rules` | 对每个无线接口执行 `iw dev <iface> set power_save off`；服务 `After=NetworkManager.service`，无线网卡热插拔时由 udev 重跑 |
| 电源档位随供电走 | `/usr/local/bin/power-profile`、`/etc/systemd/system/power-profile.service`、`/etc/udev/rules.d/99-power-profile.rules` | 插电用 `performance`（`powerprofilesctl set performance` 与 governor `performance`），电池用 `balanced`（`powerprofilesctl set balanced` 与 governor `schedutil`）；供电状态变化由 udev 重跑，`power-profiles-daemon` 常驻 |
| NVMe 调度器 `none` | `/etc/udev/rules.d/70-nvme-scheduler.rules` | `queue/rotational == 0` 的 NVMe 盘设置 `scheduler=none` |
| THP → `madvise` | `/etc/tmpfiles.d/thp.conf` | `transparent_hugepage/enabled` 写 `madvise`，`defrag` 写 `defer+madvise` |
| journald 500M | `/etc/systemd/journald.conf.d/99-journal-size.conf` | `SystemMaxUse=500M` |

拥塞控制保持内核默认 `cubic`，`setup-tuning` 会把运行中的值对齐到 `net.ipv4.tcp_congestion_control=cubic` 与 `net.core.default_qdisc=fq_codel`。在同一镜像、五轮交错、每轮 6 秒的实测中：

| CC | 吞吐中位数 | ping 平均 / 峰值 | 重传 |
| --- | --- | --- | --- |
| cubic | 131.7 Mbps | 9.3 / 19.6 ms | 0.000% |
| bbr | 130.6 Mbps | 10.1 / 28.8 ms | 0.000% |

吞吐差落在噪声内，bbr 的延迟反而更差（长驻队列）。路径是 130 Mbps 瓶颈、丢包 0、RTT 9 ms，BBR 擅长的高丢包与高 RTT 条件都不成立。`tcp_bbr3` 在本内核另一个模块的同名 kfunc 与 `tcp_bbr` 互斥，运行中无法切换；真要试必须重启并把默认设成 `bbr3`。旧机器上若还留着旧的 `/etc/sysctl.d/99-net-tuning.conf` 或手写的 `99-bbr.conf`，需要手工删除一次（迁移动作，不在 `setup-tuning` 中）：

```bash
sudo rm -f /etc/sysctl.d/99-net-tuning.conf /etc/sysctl.d/99-bbr.conf
```

两个已知限制：本机 `power-profiles-daemon` 只驱动 firmware 的 `platform_profile`，不碰 cpufreq governor，所以 `power-profile` 脚本直接用 `cpupower frequency-set` 写 governor；`amd_pstate=active` 需要固件暴露 CPPC（本机没有 `acpi_cppc`），启用它要改引导配置并重编 initramfs，`setup-tuning` 不碰 `/boot`。

`conf.d/system.toml` 还声明了 greetd（`/etc/greetd/config.toml` 用 `tuigreet --remember --remember-user-session`，greetd 没有 reload，改动下次开机生效）、`/etc/vconsole.conf` 的 `XKBLAYOUT=cn`、`bootstrap.user.login_shell = "/bin/bash"`、`bootstrap.users.lenitain` 的附加组 `input`、`/etc/systemd/logind.conf.d/keep-running.conf` 的合盖不挂起（重启生效）、`upower` 常驻（状态面板读取 `Percentage` 时不必等 D-Bus 激活）、`/etc/udev/rules.d/70-hidraw-access.rules`（hidraw 节点 `GROUP="input", MODE="0660"`，规则不回溯已插设备，需要重插）。

实现入口：[`conf.d/system.toml`]、[`tasks/setup-tuning`]。

## 可移动设备挂载

`conf.d/system.toml` 的 `/etc/udev/rules.d/90-usb-automount.rules` 在插上 USB 存储设备时设置 `TAG+="systemd"` 与 `ENV{SYSTEMD_USER_WANTS}+="removable-mount@%k.service"`，systemd 拉起一次性用户单元，挂完即退，空闲时没有常驻进程。

| 内容 | 落点 |
| --- | --- |
| 触发规则 | `/etc/udev/rules.d/90-usb-automount.rules`（[`conf.d/system.toml`]） |
| 一次性单元 | `~/.config/systemd/user/removable-mount@.service`（[`dotfiles/.config/systemd/user/removable-mount@.service`]） |
| 挂载脚本 | `~/.local/bin/scripts/usb-mount`（[`dotfiles/.local/bin/scripts/usb-mount`]） |

规则只在 `ACTION=="add"`、`SUBSYSTEM=="block"`、`ENV{ID_BUS}=="usb"`、`ENV{ID_FS_USAGE}=="filesystem"` 且 `ENV{UDISKS_IGNORE}!="1"` 时触发。`usb-mount` 先用 `findmnt` 检查设备是否已挂载（同一次插入的多个 uevent 因此安静退出），再执行 `udisksctl mount --no-user-interaction -b /dev/$1`，成功与失败都通过 `notify-send` 通知；拔盘不卸载时由 udisks2 清理。设备挂到 `/run/media/<用户>/<卷标>`，yazi 的 `g u` 跳到 `/run/media`（[`dotfiles/.config/yazi/keymap.toml`]）。这套规则不提供 LUKS 密码框，加密盘不会自动挂载；需要自动挂载加密盘时要安装 udiskie。

实现入口：[`conf.d/system.toml`]、[`dotfiles/.local/bin/scripts/usb-mount`]、[`dotfiles/.config/systemd/user/removable-mount@.service`]。

## 显示布局与模板

[`templates/umbriel/outputs.toml.tera`] 渲染 `~/.config/umbriel/outputs.toml`，[`dotfiles/.config/umbriel/config.toml`] 通过 `[include.optional]` 引入它。输出名、模式、缩放与位置写在 `local/machine.toml` 的 `[[output]]` 中，按本机手写具体值；`position` 用逻辑像素（按各屏 `scale` 缩放后计算），主屏显式固定在原点。本机（联想 81YN）内屏 `eDP-1` 固定在 `(0, 0)`，外屏 `HDMI-A-1` 放在 `(-32, -900)`（主屏正上方并水平居中）。改值后由 `mise dot apply` 重新渲染。

`[[output]]` 中标 `internal = true` 的输出是内屏，模板据此生成 `[events]` 的 `lid_close = "umbriel msg output-disable <输出名>"` 与 `lid_open = "umbriel msg output-enable <输出名>"`；台式机没有内屏，不给任何一项写 `internal`，整段不生成。模板对所有输出统一写 `tearing = true` 与 `bit_depth = 10`，硬件不支持时由 umbriel 回退。`~/.config/umbriel/session.toml` 只含 `[general]`，不含随机器而变的内容，所以作为普通纳管文件软链到源树，不经过模板渲染。

实现入口：[`templates/umbriel/outputs.toml.tera`]、[`templates/mpv/mpv.conf.tera`]、[`dotfiles/.config/umbriel/config.toml`]、[`local/machine.example.toml`]。

## 壁纸与 qb-open

[`tasks/setup-build`] 管理两个本地产物，产物已存在时跳过对应构建：`qb-open` 在 `~/.local/bin/scripts/qb-open` 可执行时跳过编译；壁纸分别检查 SVG 与 PNG 是否存在，存在则跳过对应生成或导出。

[`dotfiles/.local/share/wallpapers/`] 是 `symlink-each` 源树，部署为真实目录 `~/.local/share/wallpapers/`；[`build_all.py`] 调用 `build_starry_sky.py` 生成 `starry-night-sky.svg`，[`derive.sh`] 用 `resvg` 导出 3840×2160 PNG 并用 `oxipng` 压缩。产物落在部署目录，不入库（PNG 也匹配根 `.gitignore` 的 `*.png`）。**`build_all.py` 用 `Path(__file__).absolute().parent` 定位输出目录，不解析软链**：解析后路径会指回源树，产物会停在 `dotfiles/`，部署目录看不到。Noctalia 的 [`dotfiles/.config/noctalia/wallpaper.toml`] 把默认壁纸指向 `~/.local/share/wallpapers/starry-night-sky.png`。手动重建：

```bash
cd ~/.local/share/wallpapers && python3 build_all.py && ./derive.sh
```

[`dotfiles/.local/bin/scripts/qb-open.c`] 与 [`dotfiles/.local/bin/scripts/Makefile`] 构建 qutebrowser 的毫秒级启动器 `qb-open`：它往常驻 `qb-server` 的 IPC socket 写 JSON，不启动 Python 或 Qt；`qb-server` 没跑时回退冷启动。`make c-static` 用 `musl-gcc` 生成静态链接版本，`make c-dynamic` 用 `gcc` 生成调试版本。手动重建：

```bash
cd ~/.local/bin/scripts && make c-static   # 或 make c-dynamic
```

实现入口：[`tasks/setup-build`]、[`build_all.py`]、[`derive.sh`]、[`dotfiles/.local/bin/scripts/Makefile`]。

## 相关文档

- [`dotfiles/.config/bash/README.md`]：bash 启动顺序、mise 手动激活、flyline、提示符与密钥加载。
- [`dotfiles/.local/bin/scripts/README.md`]：`run-vm` 与 `~/.local/bin/scripts` 下的其他脚本。
- [`xray/README.md`]：VLESS + REALITY + Vision 的节点文件、部署、客户端配置与故障排查。
- [`post-install/zrythm/README.md`]：Zrythm 桌面项、启动包装、MCP server 与跨层契约。
- [`dotfiles/.fx/AGENTS.md`]：fx 的全局指令。
- [`local/machine.example.toml`]：`local/machine.toml` 的字段示例。
- [`dotfiles/.agents/skills/`]：本仓库携带的 agent 技能。

[`config.toml`]: config.toml
[`conf.d/`]: conf.d/
[`conf.d/age.toml`]: conf.d/age.toml
[`conf.d/dotfiles.toml`]: conf.d/dotfiles.toml
[`conf.d/fx.toml`]: conf.d/fx.toml
[`conf.d/hooks.toml`]: conf.d/hooks.toml
[`conf.d/mirrors.toml`]: conf.d/mirrors.toml
[`conf.d/packages.toml`]: conf.d/packages.toml
[`conf.d/system.toml`]: conf.d/system.toml
[`conf.d/tools.toml`]: conf.d/tools.toml
[`.gitignore`]: .gitignore
[`.pre-commit-config.yaml`]: .pre-commit-config.yaml
[`dotfiles/`]: dotfiles/
[`dotfiles/.agents/skills/`]: dotfiles/.agents/skills/
[`dotfiles/.config/bash/README.md`]: dotfiles/.config/bash/README.md
[`dotfiles/.config/fontconfig/fonts.conf`]: dotfiles/.config/fontconfig/fonts.conf
[`dotfiles/.config/noctalia/`]: dotfiles/.config/noctalia/
[`dotfiles/.config/noctalia/config.toml`]: dotfiles/.config/noctalia/config.toml
[`dotfiles/.config/noctalia/hooks.toml`]: dotfiles/.config/noctalia/hooks.toml
[`dotfiles/.config/noctalia/wallpaper.toml`]: dotfiles/.config/noctalia/wallpaper.toml
[`dotfiles/.config/systemd/user/qb-server.service`]: dotfiles/.config/systemd/user/qb-server.service
[`dotfiles/.config/systemd/user/removable-mount@.service`]: dotfiles/.config/systemd/user/removable-mount@.service
[`dotfiles/.config/systemd/user/sing-box.service`]: dotfiles/.config/systemd/user/sing-box.service
[`dotfiles/.config/umbriel/`]: dotfiles/.config/umbriel/
[`dotfiles/.config/umbriel/config.toml`]: dotfiles/.config/umbriel/config.toml
[`dotfiles/.config/umbriel/scripts/`]: dotfiles/.config/umbriel/scripts/
[`dotfiles/.config/umbriel/session.toml`]: dotfiles/.config/umbriel/session.toml
[`dotfiles/.config/umbriel/keybinds.toml`]: dotfiles/.config/umbriel/keybinds.toml
[`dotfiles/.config/xdg-desktop-portal-umbriel/config.toml`]: dotfiles/.config/xdg-desktop-portal-umbriel/config.toml
[`dotfiles/.config/yazi/keymap.toml`]: dotfiles/.config/yazi/keymap.toml
[`dotfiles/.fx/AGENTS.md`]: dotfiles/.fx/AGENTS.md
[`dotfiles/.local/bin/scripts/Makefile`]: dotfiles/.local/bin/scripts/Makefile
[`dotfiles/.local/bin/scripts/README.md`]: dotfiles/.local/bin/scripts/README.md
[`dotfiles/.local/bin/scripts/proxy-off`]: dotfiles/.local/bin/scripts/proxy-off
[`dotfiles/.local/bin/scripts/proxy-on`]: dotfiles/.local/bin/scripts/proxy-on
[`dotfiles/.local/bin/scripts/qb-open.c`]: dotfiles/.local/bin/scripts/qb-open.c
[`dotfiles/.local/bin/scripts/usb-mount`]: dotfiles/.local/bin/scripts/usb-mount
[`dotfiles/.local/share/wallpapers/`]: dotfiles/.local/share/wallpapers/
[`local/machine.example.toml`]: local/machine.example.toml
[`lib/log.sh`]: lib/log.sh
[`lib/mise-tool.sh`]: lib/mise-tool.sh
[`post-install/`]: post-install/
[`post-install/intel-one-mono/install.sh`]: post-install/intel-one-mono/install.sh
[`post-install/rime-wanxiang/install.sh`]: post-install/rime-wanxiang/install.sh
[`post-install/zrythm/`]: post-install/zrythm/
[`post-install/zrythm/README.md`]: post-install/zrythm/README.md
[`post-install/zrythm/desktop.sh`]: post-install/zrythm/desktop.sh
[`post-install/zrythm/mcp.py`]: post-install/zrythm/mcp.py
[`secrets/`]: secrets/
[`secrets/manifest.py`]: secrets/manifest.py
[`secrets/manifest.toml`]: secrets/manifest.toml
[`secrets/recipient.txt`]: secrets/recipient.txt
[`tasks/`]: tasks/
[`tasks/secrets-encrypt`]: tasks/secrets-encrypt
[`tasks/setup-all`]: tasks/setup-all
[`tasks/setup-build`]: tasks/setup-build
[`tasks/setup-secrets`]: tasks/setup-secrets
[`tasks/setup-tuning`]: tasks/setup-tuning
[`tasks/setup-zrythm`]: tasks/setup-zrythm
[`tasks/xray-deploy`]: tasks/xray-deploy
[`tasks/xray-gen-keys`]: tasks/xray-gen-keys
[`tasks/xray-gen-singbox`]: tasks/xray-gen-singbox
[`templates/`]: templates/
[`templates/mpv/mpv.conf.tera`]: templates/mpv/mpv.conf.tera
[`templates/umbriel/outputs.toml.tera`]: templates/umbriel/outputs.toml.tera
[`xray/`]: xray/
[`xray/README.md`]: xray/README.md
[`xray/inventory.template.yml`]: xray/inventory.template.yml
[`xray/node.template.yml`]: xray/node.template.yml
[`build_all.py`]: dotfiles/.local/share/wallpapers/build_all.py
[`derive.sh`]: dotfiles/.local/share/wallpapers/derive.sh
