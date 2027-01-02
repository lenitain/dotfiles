# 系统声明与调优

[`conf.d/system.toml`] 声明系统文件、服务、账号与桌面调优；`mise bootstrap` 负责写盘，[`tasks/setup-tuning`] 让调优项立即生效并体检，幂等。逐项声明与原因见文件注释。

## 桌面调优

| 项 | 行为 |
| --- | --- |
| Wi-Fi 省电 | 每个无线接口 `iw dev <iface> set power_save off`；服务与 udev 规则各跑一次 |
| 电源档位 | 插电 `performance`，电池 `balanced`（`powerprofilesctl` + cpufreq governor）；无电池按插电算 |
| NVMe 调度器 | `queue/rotational == 0` 的盘设 `scheduler=none` |
| THP | `enabled` 写 `madvise`，`defrag` 写 `defer+madvise` |
| journald | `SystemMaxUse=500M` |

拥塞控制保持内核默认 `cubic`，`setup-tuning` 把运行中的值对齐到 `cubic` 与 `fq_codel`。本机实测（130 Mbps 瓶颈、0 丢包、9 ms RTT）cubic 131.7 Mbps / ping 9.3·19.6 ms，bbr 130.6 Mbps / 10.1·28.8 ms，吞吐差在噪声内而 bbr 延迟更差。`tcp_bbr3` 与 `tcp_bbr` 在本内核互斥，要试需重启并把默认设成 `bbr3`。旧机器若留着 `/etc/sysctl.d/99-net-tuning.conf` 或 `99-bbr.conf`，手工删一次。

限制：本机 `power-profiles-daemon` 不碰 cpufreq governor，脚本直接用 `cpupower frequency-set` 写；`amd_pstate=active` 需要 CPPC（本机没有 `acpi_cppc`），启用要改引导配置并重编 initramfs，`setup-tuning` 不碰 `/boot`。

## 可移动设备挂载

插上 USB 存储设备时，`/etc/udev/rules.d/90-usb-automount.rules` 通过 `SYSTEMD_USER_WANTS` 拉起一次性单元 [`removable-mount@.service`]，由 [`usb-mount`] 执行 `udisksctl mount --no-user-interaction`，挂到 `/run/media/<用户>/<卷标>`，挂完退出，空闲时没有常驻进程。已挂载的设备由 `findmnt` 判重，成功失败都发通知；不提供 LUKS 密码框，加密盘需要 udiskie。

其余声明（greetd、vconsole、用户组、logind 合盖、upower、hidraw 权限）都在 [`conf.d/system.toml`] 中，随 `mise bootstrap` 落地。

实现：[`conf.d/system.toml`]、[`tasks/setup-tuning`]、[`dotfiles/.config/systemd/user/removable-mount@.service`]、[`dotfiles/.local/bin/scripts/usb-mount`]。

[`conf.d/system.toml`]: ../conf.d/system.toml
[`tasks/setup-tuning`]: ../tasks/setup-tuning
[`removable-mount@.service`]: ../dotfiles/.config/systemd/user/removable-mount@.service
[`usb-mount`]: ../dotfiles/.local/bin/scripts/usb-mount
[`dotfiles/.config/systemd/user/removable-mount@.service`]: ../dotfiles/.config/systemd/user/removable-mount@.service
[`dotfiles/.local/bin/scripts/usb-mount`]: ../dotfiles/.local/bin/scripts/usb-mount
