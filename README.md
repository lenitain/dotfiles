# dotfiles(mise)

Arch + umbriel 工作站的声明式配置。mise 管工具版本与系统收敛，`dotfiles/` 是家目录的源树，
`lib/` 是 `tasks/` 与域脚本共用的脚本库，`tasks/` 是一次性同步任务，`xray/` 管代理域：
VPS 端 xray 部署与本地生成 sing-box 客户端配置，`post-install/` 管工具落地：mise 装好的
二进制与数据包在这里落到用户目录。

## 结构

```
~/.config/mise/
├── config.toml           # 根配置：[settings]
├── conf.d/               # 按字母序合并进 config.toml
│   ├── tools.toml        #   [tools]               版本化工具
│   ├── dotfiles.toml     #   [dotfiles]            家目录文件清单
│   ├── packages.toml     #   [bootstrap.packages]  pacman / flatpak 包
│   ├── system.toml       #   [bootstrap.*]         文件/目录/服务/账号/登录 shell
│   ├── mirrors.toml      #   [env] + [settings]    下载镜像
│   ├── fx.toml           #   [env]                 fx 的配置目录（FX_HOME）
│   ├── age.toml          #   [env]                 age 的后量子策略（AGE_PQC_REQUIRED）
│   └── hooks.toml        #   [bootstrap.hooks]     声明式段覆盖不到的命令
├── dotfiles/             # 家目录源树（相对 HOME），symlink / symlink-each 部署
├── templates/            # 随机器而变的配置的模板源，mode = "template" 渲染
├── local/                # 本机描述：machine.toml（不入库，按本机手写；示例入库）
├── lib/                  # 共用脚本库（日志等，tasks 与域脚本共用）
├── post-install/         # 工具落地脚本：mise postinstall 钩子调用，按工具分子目录
│   ├── intel-one-mono/   #   字体：Intel One Mono 装到用户字体目录
│   ├── rime-wanxiang/    #   万象拼音：部署到 fcitx5
│   └── zrythm/           #   Zrythm 域：桌面项 + MCP 设置
├── secrets/              # 密钥密文（age 加密），入库；明文只在本机
├── tasks/                # 一次性同步任务
├── xray/                 # 代理域：VPS 端 xray（ansible）+ 本地生成 sing-box 客户端配置
└── README.md
```

每个文件管什么写在它自己的注释里，改之前先看那一份。

## 日常

```bash
mise run setup-all     # 唯一入口：收敛 + 全量升级 + 各同步任务
mise bootstrap         # 只做声明式收敛（需要 sudo）
mise tasks             # 任务列表
mise ls                # 已装工具
```

`setup-all` 依次跑：`mise bootstrap` → `mise install` + `mise upgrade` →
`setup-tuning` → `setup-desktop` → `setup-build` → `setup-secrets` → `setup-zrythm`。
更新类步骤软失败：挂了只 warn，不中断后面的收敛。

中文字体是 `conf.d/packages.toml` 里的 `pacman:ttf-sarasa-gothic`，随系统包安装：桌面 UI
用 Sarasa UI SC，等宽回退用 Sarasa Mono SC。Intel One Mono 是 `conf.d/tools.toml` 里的
`github:intel/intel-one-mono`，随 `mise install` / `mise upgrade` 安装，落盘由
`post-install/intel-one-mono/install.sh` 的 postinstall 完成。万象拼音同样是 tools.toml
里的 `github:amzxyz/rime-wanxiang`，落盘、构建与 fcitx5 注册由
`post-install/rime-wanxiang/install.sh` 的 postinstall 完成。

升级只在 `setup-all` 里做：它先 `sudo pacman -Syu --noconfirm` 再装声明里的包
（`pre-packages` hook，见 `conf.d/hooks.toml`）。mise 装包只发 `pacman -S --needed`，
不刷新同步库，库比系统新时那是 Arch 不支持的 partial upgrade。不要用
`mise bootstrap packages upgrade` / `apply --update`；`packages apply` / `use` 不经过 hook，
只在同步库不新于系统时安全。

## 改配置

| 要改什么                          | 改哪儿                 | 命令                                                                           |
| --------------------------------- | ---------------------- | ------------------------------------------------------------------------------ |
| 家目录里的配置                    | `dotfiles/` 源树       | `mise bootstrap dotfiles apply`                                                |
| 纳管一个新的文件                  | —                      | `mise bootstrap dotfiles add ~/.config/xxx`                                    |
| 工具版本                          | `conf.d/tools.toml`    | `mise use -g <tool>@<version>`、`mise install`、`mise upgrade`                 |
| 系统包                            | `conf.d/packages.toml` | `mise bootstrap packages use -g pacman:foo@version`                            |
| /etc 文件、服务、账号、登录 shell | `conf.d/system.toml`   | `mise bootstrap files apply`、`services apply`、`accounts apply`、`user apply` |

- dotfiles 是 symlink 模式：改源即生效；本机改过的内容用 `add` 回存到源。
- 程序还会往目录里写运行时产物的条目用 `symlink-each` + `manifest = "git"`：目标保持真实
  目录，只把入库的文件逐个软链过去，产物落在真实目录、不再进源树。清单见
  `conf.d/dotfiles.toml`。
- 内容随机器而变的条目用 `mode = "template"`：源在 `templates/`，值在 `local/machine.toml`
  （每台机器一份，不入库，按本机直接写具体值；示例见 `local/machine.example.toml`）。
  apply 把它渲染成真实文件，所以同一目录的 `symlink-each` 条目要 `exclude` 掉那个
  目标。改值后 `mise dot apply`。缺 `local/machine.toml` 时模板只渲染静态部分并写
  `[err]` 注释，`pre-dotfiles` hook 报错，其余 dotfiles 条目照常应用。
- `mise use -g`、`packages use` 把新条目写进全局 `config.toml`，要保持分层就直接编辑
  `conf.d/tools.toml`、`conf.d/packages.toml`。
- `~/.fx`（fx coding agent）不软链，而是让 `FX_HOME` 指向 `dotfiles/.fx` 这个真实目录：
  fx 拒绝 symlink/hardlink 形态的 `settings.json`，且目录本身是 symlink 时启动会报
  `durable_path_unsafe`。同样只入库配置文件，运行时产物由根 `.gitignore` 排除。
- systemd user 单元（`qb-server.service`、`sing-box.service`）不声明在
  `[bootstrap.linux.systemd.units]`，随 `~/.config/systemd/user` 由 dotfiles 收敛。

## 任务

`mise run <task>`，`mise tasks` 是权威列表。

| 任务               | 作用                                                                                                | 权限     |
| ------------------ | --------------------------------------------------------------------------------------------------- | -------- |
| `setup-all`        | 聚合入口                                                                                            | sudo     |
| `setup-tuning`     | 桌面调优（Wi-Fi / 电源档位 / NVMe / THP / journald），立即应用 + 体检                               | sudo     |
| `boot-setup`       | systemd-boot / sdboot-manage；带守卫，手动跑，不入 setup-all                                        | sudo     |
| `setup-desktop`    | GTK/GSettings 设置 + 按 user-dirs.dirs 建 XDG 目录                                                  | 用户     |
| `setup-secrets`    | 密钥密文 → 本机明文（读工作副本的 secrets/ 解密，不碰 git）                                         | 用户     |
| `setup-zrythm`     | Zrythm 桌面项 + MCP 设置；`-- desktop` 或 `-- mcp` 可单独跑（详见 `post-install/zrythm/README.md`） | 用户     |
| `xray-gen-singbox` | 从 xray 密钥生成 sing-box 客户端配置并校验（本地；手动，不入 setup-all）                            | 用户     |
| `setup-build`      | 本地产物编译：qb-open 静态编译 + 壁纸 SVG→PNG 导出                                                  | 用户     |
| `secrets-encrypt`  | 明文密钥 → age 密文（只写文件，入库走 jj/git 流程）                                                 | 用户     |
| `xray-deploy`      | 部署/收敛 VPS 上的 xray（远程，手动，不入 setup-all）                                               | root@VPS |
| `xray-gen-keys`    | 生成/轮换 REALITY 密钥（手动；`-- --force` 才覆盖身份）                                             | 用户     |

`boot-setup` 只新建 / 收敛，不卸载现有引导器；检测到 Limine / GRUB / UKI 接管内核安装会中止
并提示先 `pacman -Rns`。

## 按需

体检（只读，不改任何东西）：

```bash
mise bootstrap --dry-run     # 打印将执行的改动
mise bootstrap status        # 逐资源一行：资源 / 当前值 / 期望值
mise bootstrap plan          # 并排「当前 vs 期望」
```

新机器：

```bash
sudo pacman -Syu git mise
git clone <repo> ~/.config/mise && cd ~/.config/mise
cp local/machine.example.toml local/machine.toml   # 按本机改：显示器、mpv 后端
mise trust
mise bootstrap --yes
```

提交前扫明文泄露（`prek` 手动跑，钩子扫的是 `jj diff`）：

```bash
jj status
prek run --all-files
```

`jj status` 先让工作副本快照落定；否则钩子里的 `jj diff` 会更新 git index，prek 会误报
`files were modified by this hook` 并失败。

代理（xray，详见 `xray/README.md`）。xray 任务都手动执行，`setup-all` 不跑它们：

```bash
mise run xray-deploy       # 部署/收敛 VPS；手动
mise run xray-gen-singbox  # 本地生成 sing-box 客户端配置；手动
```

首次使用这些任务前装一次可选依赖：`ansible`（部署 / 生成配置）、`python-yaml` 和
`python-cryptography`（生成密钥）。它们不随 `setup-all` 安装。

`setup-all` 只通过通用的 `setup-secrets` 恢复 manifest 里的密钥文件（包括 xray 的
`node.yml` / `inventory.yml`），不连接 VPS，也不生成客户端配置。

新本地机器只要客户端：

```bash
mise run setup-secrets
mise run xray-gen-singbox
proxy-on
```

节点的密钥、服务端参数、真实 IP 都按文件纳管（`xray/node.yml`、`xray/inventory.yml`），
密文在 `secrets/`；换机器 `mise run setup-secrets` 就到位。首次部署新 VPS 先生成密钥：
`mise run xray-gen-keys`。

`setup-secrets` 只读仓库工作副本里的 `secrets/`，不碰 git、不拉远端。跑之前让工作副本
跟上游同步好：

```bash
jj git fetch        # jj 仓库，让工作副本跟上远端
git pull            # 纯 git 仓库
```

工作副本里缺 `secrets/manifest.toml` 或缺某份密文时，任务直接报错要求先同步 —— 不会拿
旧的或别的版本凑。

## 密钥

密钥就是 `$HOME` 下的一个文件，跟它是什么类型无关（env 变量、ssh 私钥、token、
配置文件都一视同仁）。密文集中放在仓库的 `secrets/` 下，`secrets/manifest.toml` 记着
每份密文该解密回 `$HOME` 下的哪个路径。

| 做什么                  | 命令                       |
| ----------------------- | -------------------------- |
| 改了某个密钥 → 重新加密 | `mise run secrets-encrypt` |
| 换机器 → 解密回原路径   | `mise run setup-secrets`   |

`secrets-encrypt` 不接受参数，加密哪些文件完全由 `secrets/manifest.toml` 的 `[secrets]` 表
决定。新增密钥时：把明文放到 `$HOME` 下的目标路径，在表里加一条
`"<密文文件名>" = "<$HOME 相对路径>"`，再跑 `mise run secrets-encrypt`。清单语法错误或
密文文件名重复会在解析时直接报错中止。

加密用 age：公钥 `secrets/recipient.txt` 入库，私钥 `~/.config/age/keys.txt` 只在本机 ——
**要备份的是私钥**。丢了私钥，密文就解不开，只能去各家服务轮换密钥。

密钥类型是 `mlkem768x25519`（ML-KEM-768 + X25519 混合），能抵抗“先截获、后解密”：
即使密文现在就流到攻击者手里，没有量子计算机也解不开。`conf.d/age.toml` 里设了
`AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT`：用非后量子密钥加密会被直接拒绝。

`secrets-encrypt` 只写密文，不提交不推送；入库走正常的 jj/git 流程。`setup-secrets` 从
工作副本的 `secrets/` 取密文解密到本机，本机已有的不同内容不会被覆盖（`--force` 除外）。

gh 的登录凭据同样按文件纳管：`~/.config/gh/hosts.yml` ↔ `secrets/gh-hosts.yml.age`。
本机换 token 用 `gh auth login --insecure-storage`：默认的 keyring 存储会删掉文件里的
`oauth_token`，之后的 `secrets-encrypt` 就会把没有 token 的版本加密进仓库。之前用 keyring
登录过的机器要先 `gh auth logout --no-revoke`，否则写入的明文 token 会被 keyring 里的旧
凭据盖住。轮换后其他机器删掉本地 `~/.config/gh/hosts.yml` 再 `mise run setup-secrets`
（直接跑会被“与远端不一致”的守卫拦下）。

xray 节点的身份也按文件纳管，拆成两份——密钥和地址分开，改 IP 时不用碰密钥：

| 明文                 | 密文                             | 内容                                                      |
| -------------------- | -------------------------------- | --------------------------------------------------------- |
| `xray/node.yml`      | `secrets/xray-node.yml.age`      | REALITY 私钥 / uuid / short_id + 端口 / dest / SNI / flow |
| `xray/inventory.yml` | `secrets/xray-inventory.yml.age` | 真实 VPS 地址                                             |

`mise run xray-gen-singbox` 从这两份在本地生成 `~/.config/sing-box/config.json`，全程不连 VPS。
客户端配置是派生文件：每个字段在 `node.yml` / `inventory.yml` 都有唯一真源，所以既不入库
也不进密文库。换 VPS 只改 `xray/inventory.yml` 的 IP，再跑一次 `mise run xray-gen-singbox`。

REALITY 密钥**只能生成一次**：它是节点身份，重算等于换节点，所有客户端立即断连。
`roles/xray` 不再自动生成密钥，要换只能显式 `mise run xray-gen-keys -- --force`。

## Zrythm

AppImage 安装、桌面项、MCP 设置、启动包装与窗口规则见 `post-install/zrythm/README.md`。
`mise run setup-zrythm` 收敛全部；`setup-all` 在 `setup-secrets` 之后跑它。

## ssh

`~/.ssh` 里三个文件纳管，私钥留在实机（密文在 `secrets/`）：

| 路径                     | 落点                                      | 入库 |
| ------------------------ | ----------------------------------------- | ---- |
| `~/.ssh/known_hosts`     | symlink → `dotfiles/.ssh/known_hosts`     | 是   |
| `~/.ssh/id_ed25519.pub`  | symlink → `dotfiles/.ssh/id_ed25519.pub`  | 是   |
| `~/.ssh/authorized_keys` | symlink → `dotfiles/.ssh/authorized_keys` | 是   |
| `~/.ssh/id_ed25519`      | 明文，密文 `secrets/id_ed25519.age`       | 否   |
| `~/.ssh/`                | 权限 0700                                 | —    |

`dotfiles/.ssh/` 在根 `.gitignore` 里是白名单：整个目录先忽略，再逐个放行上面三个文件。
往里加文件默认不入库，要入库得补一条 `!dotfiles/.ssh/<文件>`。

`~/.ssh` 目录的 0700 权限有两处保证：`setup-secrets` 建目录时就给 0700，mise 的
`"~/.ssh" = { permissions = "0700" }` 每次 apply 把它收敛回 0700（permissions 条目只管已
存在的目录，不负责创建）。

ssh 连到新机器会把主机密钥追加进 `known_hosts`，经 symlink 直接落到源文件，git status 里
就能看到。换 VPS、主机密钥变了要删条目时，对源文件操作：

```bash
ssh-keygen -R <host> -f ~/.config/mise/dotfiles/.ssh/known_hosts
```

`ssh-keygen -R` 会用普通文件替换掉 symlink，所以别对着 `~/.ssh/known_hosts` 跑。改的是源
文件，链接过去就是新内容，不用 `mise dot apply`。

## 不入库的东西

| 路径                                      | 原因                                                                    |
| ----------------------------------------- | ----------------------------------------------------------------------- |
| `dotfiles/.ssh/**`                        | 白名单；只放行 `known_hosts`、`id_ed25519.pub`、`authorized_keys`       |
| `dotfiles/.config/bash/conf.d/*KEY.sh`    | 密钥明文兜底；密文源码 `*.age` 入库，私钥在 `~/.config/age/keys.txt`    |
| `dotfiles/.config/go/env`                 | `go env -w` 写的运行时文件；镜像由 mise `[env]` 注入                    |
| `dotfiles/.config/qutebrowser/qsettings/` | 浏览器运行时状态（兜底）                                                |
| `local/machine.toml`                      | 本机描述（按本机手写，示例 `local/machine.example.toml`），模板从这里读机器相关的值 |
| `xray/node.yml`                           | REALITY 私钥 / uuid + 服务端参数（模板是 `node.template.yml`）          |
| `xray/inventory.yml`                      | 真实 VPS 地址（模板是 `inventory.template.yml`）                        |
| `.ruff_cache/`                            | ruff 缓存                                                               |

`symlink-each` 条目的目录里，运行时产物落在真实目录而不是源树：密钥明文在
`~/.config/bash/conf.d/API_KEY.sh`，jj 每仓状态在 `~/.config/jj/repos/`，插件锁在
`~/.config/nvim/lazy-lock.json`，qutebrowser 的 Qt 状态在
`~/.config/qutebrowser/qsettings/`，编译产物在 `~/.local/bin/scripts/qb-open`，壁纸成品
（SVG/PNG）在 `~/.local/share/wallpapers/`。源树里不再
有它们，也就没有对应的忽略行。qutebrowser 的 `bookmarks/urls` 与 `quickmarks` 相反：它们
入库，浏览器经链接直接改源文件，git status 里能看到改动。

## 附录

### 桌面性能调优

场景是编程 / 等编译 / 等下载。两件事由 `conf.d/system.toml` 声明，bootstrap 收敛到新机器：

| 内容             | 落点                                                         | 作用                             |
| ---------------- | ------------------------------------------------------------ | -------------------------------- |
| 关 Wi-Fi 省电    | `/usr/local/bin/wifi-powersave-off` + `.service` + udev 规则 | rtw88 等省电下掉吞吐、加延迟     |
| 电源档位随供电走 | `/usr/local/bin/power-profile` + `.service` + udev 规则      | 插电 performance / 电池 balanced |

拥塞控制保持内核默认 `cubic`。实测（同一镜像、五轮交错、每轮 6 秒）：

| CC    | 吞吐中位数 | ping 平均 / 峰值 | 重传   |
| ----- | ---------- | ---------------- | ------ |
| cubic | 131.7 Mbps | 9.3 / 19.6 ms    | 0.000% |
| bbr   | 130.6 Mbps | 10.1 / 28.8 ms   | 0.000% |

吞吐差落在噪声内，bbr 的延迟反而更差（长驻队列）。路径是 130 Mbps 瓶颈、丢包 0、RTT 9 ms，
BBR 擅长的高丢包 / 高 RTT 两个条件都不成立。`tcp_bbr3` 在本内核另一个模块同名 kfunc
与 `tcp_bbr` 互斥，运行中无法切换；真要试得重启并把默认设成 `bbr3`。
旧机器上若还留着旧的 `/etc/sysctl.d/99-net-tuning.conf` 或手写的 `99-bbr.conf`，
删一次即可（迁移动作，不进 `setup-tuning`）：

```bash
sudo rm -f /etc/sysctl.d/99-net-tuning.conf /etc/sysctl.d/99-bbr.conf
```

另三项与硬件无关的系统默认值同在这份文件里：

| 内容             | 落点                                                | 作用                              |
| ---------------- | --------------------------------------------------- | --------------------------------- |
| NVMe 调度器 none | `/etc/udev/rules.d/70-nvme-scheduler.rules`         | 消费级盘去掉 kyber 的队列管理开销 |
| THP → madvise    | `/etc/tmpfiles.d/thp.conf`                          | 避开 always 的折叠开销与内存膨胀  |
| journald 500M    | `/etc/systemd/journald.conf.d/99-journal-size.conf` | 默认 50M 很快滚完，排查时没有历史 |

立即生效 + 体检：

```bash
mise run setup-tuning
```

供电状态一变，udev 触发 `power-profile` 重判档位（插电 performance / 拔电 balanced）；
无线网卡热插拔后 udev 重关一次省电。

两个已知限制：

- 本机 `power-profiles-daemon` 只驱动 firmware 的 `platform_profile`，不碰 cpufreq
  governor，所以 governor 由 `power-profile` 脚本直接写（`cpupower frequency-set`）。
- 内核参数 `amd_pstate=active` 能让 amd-pstate 接管频率（比 governor 更细），前提是固件暴露
  CPPC；本机没有 `acpi_cppc`，用不了。真要启用还得改引导配置并重编 initramfs，
  `setup-tuning` 不碰 `/boot`。

### U 盘自动挂载

不用 udiskie：udev 只当触发器，插上后 systemd 拉起一次性单元挂载，挂完进程即退，空闲零常驻。

| 内容       | 落点                                                               |
| ---------- | ------------------------------------------------------------------ |
| 触发规则   | `/etc/udev/rules.d/90-usb-automount.rules`（`conf.d/system.toml`） |
| 一次性单元 | `~/.config/systemd/user/removable-mount@.service`                  |
| 挂载脚本   | `~/.local/bin/scripts/usb-mount`（`udisksctl mount` + 桌面通知）  |

设备挂到 `/run/media/<用户>/<卷标>`，yazi 里 `g u` 跳到 `/run/media`。同一设备多个 uevent
由脚本里的 `findmnt` 预检去重；拔盘不卸载也由 udisks2 清理（已验证无残留）。
不含 LUKS 密码框，加密盘不会自动挂载；需要的话得装回 udiskie。

### 电池充电上限

本机（联想 81YN）用 udev：不同厂商接口各异，规则按机型写。

`/etc/udev/rules.d/99-battery-charge-limit.rules`

```
ACTION=="add", SUBSYSTEM=="power_supply", ATTR{type}=="Battery", ATTR{charge_types}="Long_Life"
```

当前值：`cat /sys/class/power_supply/BAT1/charge_types` —— `Fast` / `Standard` / `Long_Life`，
`Long_Life` 约 60% 上限。

### umbriel 显示布局

`~/.config/umbriel/outputs.toml` 由 `templates/umbriel/outputs.toml.tera` 渲染，输出名 /
模式 / 缩放 / 位置写在 `local/machine.toml` 的 `[[output]]`，按本机手写具体值。umbriel 自己的
`~/.config/umbriel/config.toml` 用 `[include.optional]` 引入 outputs.toml。

布局要改就改 `local/machine.toml`：`position` 用逻辑像素（按各屏 scale 缩放后算），主屏要显式
固定在原点。本机（联想 81YN）是内屏 eDP-1 固定在 (0, 0)、外屏 HDMI-A-1 放在 (-32, -900)，
外屏在主屏正上方且水平居中。改完 `mise dot apply`。

合盖钩子也在 outputs.toml 里：`[[output]]` 中标 `internal = true` 的那台是内屏，模板据此写
`[events]` 的 lid_close / lid_open。台式机没有内屏，就不给任何一项写 `internal`，整段不生成。

`session.toml` 只剩 `[general]`，不含随机器而变的内容，所以跟其它配置文件一样是软链到源树的
普通纳管文件，不用单独渲染。

### 桌面外壳（Noctalia）

通知、顶栏、启动器、剪贴板、电源菜单、锁屏、壁纸和 polkit 认证都由 Noctalia 提供，配置在
`dotfiles/.config/noctalia/`（按领域拆成 `theme` / `bar` / `notifications` / ...）。umbriel 的
autostart 只保留 `foot --server` 和 `env TERMINAL=footclient noctalia`；启动器 / 剪贴板 / 电源
菜单经 `noctalia msg panel-toggle` 打开，媒体键 / 亮度键 / 截图 / 取色走 `noctalia msg`。

「保持唤醒」（Caffeine）默认开启：`hooks.toml` 的 `[hooks].started` 在 Noctalia IPC 就绪后
执行 `noctalia msg caffeine-enable`；在控制中心手动关闭只对当前会话有效。

Noctalia 会把 GUI 和部分 IPC 的改动写进 `~/.local/state/noctalia/settings.toml`，它的优先级
高于 `~/.config/noctalia/*.toml`。手写配置是真源：在 GUI 里调完参数后把值搬回
`dotfiles/.config/noctalia/`，并删掉 `settings.toml` 里的对应条目。

剪贴板历史与通知历史只在本机保存（`~/.local/state/noctalia`），不进 dotfiles、不跨机器
同步；加密用的 master key 也只在本机 `~/.local/share/noctalia/storage-key`（0600），不进
`secrets/` 清单。

`xdg-desktop-portal-umbriel` 的截图 / 取色仍指向 `umbriel/scripts/screenshot` / `pick-color`
（门户契约要求 stdout 输出保存路径 / `r g b`），OCR 也用 `ocr-select` + `slurp-wrapper`；
这几个脚本和 `grim` / `slurp` / `satty` / `hyprpicker` 保留。

### 壁纸

`dotfiles/.local/share/wallpapers/` 放构建脚本：`build_all.py` 生成 SVG，`derive.sh` 用
resvg + oxipng 导出 3840×2160 PNG。产物落在部署目录 `~/.local/share/wallpapers/`，不入库。
`mise run setup-build` 只看成品在不在：在就不重跑，不在才生成 SVG 并导出 PNG。
桌面壁纸与锁屏由 Noctalia 渲染，指向 `~/.local/share/wallpapers/starry-night-sky.png`
（`dotfiles/.config/noctalia/wallpaper.toml`）。

```bash
cd ~/.local/share/wallpapers && python3 build_all.py && ./derive.sh
```

`build_all.py` 定位输出目录用 `Path(__file__).absolute().parent`，不解析软链：解析后路径会
指回源树，产物就永远停在 `dotfiles/` 里，部署目录看不见。

### qb-open

qutebrowser 的毫秒级启动器：往常驻 qb-server 的 IPC socket 写 JSON，不起 Python/Qt；
server 没跑就回退冷启动。`mise run setup-build` 编译的是 musl 静态版；成品 `qb-open`
已存在就不重复编译。

```bash
cd ~/.local/bin/scripts && make c-static   # 或 make c-dynamic
```

## 相关文档

- **bash 配置**：`dotfiles/.config/bash/README.md`
- **xray（代理域）**：`xray/README.md`
- **技能**：`dotfiles/.agents/skills/`（caveman、planning-tasks、wrfm）
- **代理开关**：`dotfiles/.local/bin/scripts/proxy-on` / `proxy-off`
