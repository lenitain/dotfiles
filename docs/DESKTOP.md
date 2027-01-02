# 桌面

## Noctalia

通知、顶栏、启动器、剪贴板、电源菜单、锁屏、壁纸与 polkit 认证由 Noctalia 提供，手写配置的真源是 [`dotfiles/.config/noctalia/`]；[`dotfiles/.config/noctalia/config.toml`] 是 `[include]` 索引（`autoload = false`）。[`dotfiles/.config/umbriel/session.toml`] 只启动 `foot --server` 与 `noctalia`；快捷键在 [`dotfiles/.config/umbriel/keybinds.toml`]，`ocr-select`、`slurp-wrapper`、`record` 等脚本在 [`dotfiles/.config/umbriel/scripts/`]。

**GUI 改动会盖过手写配置。** Noctalia 把 GUI 与部分 IPC 的改动写到 `~/.local/state/noctalia/settings.toml`，优先级高于 `~/.config/noctalia/*.toml`；在 GUI 调完要把值搬回源树并删掉 `settings.toml` 的对应条目。剪贴板与通知历史只留本机；加密 master key 在 `~/.local/share/noctalia/storage-key`（0600），不进 `secrets/`。

## 显示布局

[`templates/umbriel/outputs.toml.tera`] 渲染 `~/.config/umbriel/outputs.toml`，输出名、模式、缩放、位置来自 `local/machine.toml` 的 `[[output]]`（字段与示例见 [`local/machine.example.toml`]）；`position` 用按各屏 `scale` 缩放后的逻辑像素，主屏固定在原点。标 `internal = true` 的输出是内屏，模板据此生成合盖 / 开盖的 `output-disable` / `output-enable` 钩子；台式机不标，整段不生成。改值后 `mise dot apply`。

## 壁纸与 qb-open

`setup-build` 生成本地产物，已存在则跳过：壁纸由 [`build_all.py`] 生成 SVG、[`derive.sh`] 导出 3840×2160 PNG 并压缩，产物落在真实目录 `~/.local/share/wallpapers/`，不入库；**`build_all.py` 用 `Path(__file__).absolute().parent` 定位输出，不解析软链**。`qb-open` 由 [`Makefile`] 构建，`make c-static` 用 `musl-gcc` 静态链接，`make c-dynamic` 用 `gcc`；它向 `qb-server` 的 IPC socket 写 JSON，未运行则冷启动。

```bash
cd ~/.local/share/wallpapers && python3 build_all.py && ./derive.sh
cd ~/.local/bin/scripts && make c-static
```

实现：[`dotfiles/.config/noctalia/`]、[`dotfiles/.config/umbriel/`]、[`templates/umbriel/outputs.toml.tera`]、[`tasks/setup-build`]、[`build_all.py`]、[`derive.sh`]、[`dotfiles/.local/bin/scripts/Makefile`]。

[`dotfiles/.config/noctalia/`]: ../dotfiles/.config/noctalia/
[`dotfiles/.config/noctalia/config.toml`]: ../dotfiles/.config/noctalia/config.toml
[`dotfiles/.config/umbriel/`]: ../dotfiles/.config/umbriel/
[`dotfiles/.config/umbriel/session.toml`]: ../dotfiles/.config/umbriel/session.toml
[`dotfiles/.config/umbriel/keybinds.toml`]: ../dotfiles/.config/umbriel/keybinds.toml
[`dotfiles/.config/umbriel/scripts/`]: ../dotfiles/.config/umbriel/scripts/
[`templates/umbriel/outputs.toml.tera`]: ../templates/umbriel/outputs.toml.tera
[`local/machine.example.toml`]: ../local/machine.example.toml
[`tasks/setup-build`]: ../tasks/setup-build
[`build_all.py`]: ../dotfiles/.local/share/wallpapers/build_all.py
[`derive.sh`]: ../dotfiles/.local/share/wallpapers/derive.sh
[`Makefile`]: ../dotfiles/.local/bin/scripts/Makefile
[`dotfiles/.local/bin/scripts/Makefile`]: ../dotfiles/.local/bin/scripts/Makefile
