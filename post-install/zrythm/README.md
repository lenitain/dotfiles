# Zrythm

Zrythm 2.0 目前只有 alpha，Linux 预编译包只有 AppImage。mise 负责装二进制，本目录负责
把 AppImage 里的桌面资源落地，并把 MCP server 的设置写进 Zrythm 的 QSettings。

## 组成

| 文件                            | 作用                                                                            |
| ------------------------------- | ------------------------------------------------------------------------------- |
| `post-install/zrythm/desktop.sh` | 从 AppImage 抽 `.desktop` / 图标 / MIME，装到 `~/.local/share`                  |
| `post-install/zrythm/mcp.py`    | 改 `~/.config/Zrythm.org/Zrythm.conf` 的 `mcpEnabled` / `mcpPort` / `mcpTokens` |
| `tasks/setup-zrythm`            | 唯一用户入口；`desktop`、`mcp` 或两段都跑                                       |
| `conf.d/tools.toml`             | 工具版本、AppImage asset、`postinstall` 钩子                                    |

`lib/` 只放通用库，Zrythm 的实现不放在那里。

## 生命周期

| 触发                               | 入口                                 | 阶段          | 前提                                      |
| ---------------------------------- | ------------------------------------ | ------------- | ----------------------------------------- |
| `mise install` / `mise upgrade`    | `conf.d/tools.toml` 的 `postinstall` | desktop       | 工具已装、launcher 已由 dotfiles 部署     |
| `mise run setup-zrythm -- desktop` | task                                 | desktop       | 同上                                      |
| `mise run setup-zrythm -- mcp`     | task                                 | mcp           | `ZRYTHM_MCP_SECRET` 已解密、Zrythm 未运行 |
| `mise run setup-zrythm`            | task                                 | desktop + mcp | 同上                                      |
| `mise run setup-all`               | setup-all                            | desktop + mcp | 在 `setup-secrets` 之后；失败只 warn      |

`postinstall` 用 `when = "install"`，只在真正安装 / 升级后触发；`|| true` 让桌面项失败
不把刚装的二进制一起回滚。`mise run setup-zrythm -- desktop` 是日常收敛入口。

## 安装钩子

`github:zrythm/zrythm` 的 AppImage 不会把内部 `share/` 装进 `$HOME`，mise 只把 AppImage
放进 bin 目录并建 shim。`desktop.sh` 用 `--appimage-extract 'share/*'` 抽出：
| 落点                                                               | 内容                                         |
| ------------------------------------------------------------------ | -------------------------------------------- |
| `~/.local/share/applications/org.zrythm.Zrythm.desktop`            | 桌面项，`Exec` 改成 `~/.local/bin/scripts/zrythm` |
| `~/.local/share/icons/hicolor/scalable/apps/org.zrythm.Zrythm.svg` | 图标                                         |
| `~/.local/share/mime/packages/org.zrythm.Zrythm-mime.xml`          | `*.zpj` / `*.zpx` 的 MIME 类型               |

桌面项的 `Exec` 指向 launcher `zrythm`，它再 exec 稳定的 mise shim；版本目录变化本身不需要
重生成，刷新是为了跟上上游 `.desktop` / 图标 / MIME 的变化，以及修复本地漂移。

## 启动包装

桌面项和终端都走 `dotfiles/.local/bin/scripts/zrythm`。
Zrythm 2.0 的界面由 Qt6/QML 自绘，字号是固定 px token，`zrythm` 用
`QT_SCALE_FACTOR=1.25` 整体放大；需要原始大小时 `QT_SCALE_FACTOR=1 zrythm`。

## MCP server

Zrythm 2.0+ 自带 MCP server，默认关闭。
`mise run setup-zrythm -- mcp` 从 `API_KEY.sh` 的 `ZRYTHM_MCP_SECRET` 读取明文，
只把 SHA-256 写进 `Zrythm.conf`：

- `mcpEnabled=true`
- `mcpPort=7777`
- `mcpTokens=fx|full|<sha256>`

`mcp.py` 从 stdin 读 secret，参数收 settings 路径、token 名、grant 和 port；
哈希在 Python 里算。它只改 `[General]` 段的这三个键，其他 section 和 token 原样保留；
`fx` 这一项会被替换，其他 token 不动。Zrythm 运行时会用内存里的旧设置覆盖文件，
所以运行中直接失败，关闭后重跑。

变量名用 `ZRYTHM_MCP_SECRET`，避开 Zrythm 自己的 `ZRYTHM_MCP_TOKEN`：后者要求
`name:grant:secret` 格式，直接塞原始 secret 会让 Zrythm 判定格式错误并关闭 MCP。
明文在 `API_KEY.sh`，密文在 `secrets/API_KEY.sh.age`。

## 跨层契约

这些值在域侧和消费侧各有一份，改一处要同时改另一处：

| 契约             | 域侧                                       | 消费侧                                                       |
| ---------------- | ------------------------------------------ | ------------------------------------------------------------ |
| MCP 端口         | `tasks/setup-zrythm` 的 `MCP_PORT`         | `dotfiles/.fx/mcp.json` 的 URL                               |
| token 环境变量   | `API_KEY.sh` 的 `ZRYTHM_MCP_SECRET`        | `dotfiles/.fx/mcp.json` 的 `bearer_token_env`                |
| app id           | `post-install/zrythm/desktop.sh` 的 `APP_ID`   | `dotfiles/.config/umbriel/appearance.toml` 的 `match.app_id` |
| launcher         | `post-install/zrythm/desktop.sh` 的 `LAUNCHER` | `dotfiles/.local/bin/scripts/zrythm`                         |
| 工具 id          | `conf.d/tools.toml`                        | `post-install/zrythm/desktop.sh` 的 `TOOL`                   |

launcher 留在 `dotfiles/`，因为它要由 dotfiles 部署到 `$HOME`；
`.fx/mcp.json` 留给 fx，窗口规则留给 umbriel，密钥走通用的 `API_KEY.sh` / age。
`post-install/zrythm/` 只拥有实现和文档。

窗口规则在 `dotfiles/.config/umbriel/appearance.toml`：Zrythm 的工程窗口是主窗口的子窗口，
默认会被判成悬浮；规则按 `org.zrythm.zrythm` 把它铺满并纳入布局。

## 使用

1. 开一个新终端，确认 `ZRYTHM_MCP_SECRET` 已设置、`ZRYTHM_MCP_TOKEN` 未设置。
   旧终端里残留的 `ZRYTHM_MCP_TOKEN` 会让 Zrythm 关闭 MCP，执行 `unset ZRYTHM_MCP_TOKEN`。
2. 启动 fx。fx 在启动时读取 `ZRYTHM_MCP_SECRET`。
3. 启动 Zrythm 并打开工程。MCP server 随工程会话启动，监听 `127.0.0.1:7777`。
4. 在 fx 里运行 `/mcp`，看到 `zrythm` ready 后就可以操作 Zrythm。
   `fx mcp show zrythm` 可以查看工具列表。

## 轮换 token

改 `API_KEY.sh` 里的 `ZRYTHM_MCP_SECRET`，然后：

```bash
mise run secrets-encrypt
mise run setup-zrythm -- mcp
```

重启 Zrythm 和 fx。Zrythm 运行中任务会失败并提示关闭后重跑；`setup-all` 已把
`setup-zrythm` 排在 `setup-secrets` 之后。端口固定 7777，要改端口需同时改
`tasks/setup-zrythm` 的 `MCP_PORT` 和 `.fx/mcp.json` 的 URL。
