# pyright: reportUndefinedVariable=false, reportAttributeAccessIssue=false
# ruff: noqa: F821
# qutebrowser 配置文件
config.load_autoconfig(False)

# ==================== Chromium 参数 ====================
# 禁用 GPU shader 磁盘缓存：GPUCache 是可再生缓存（每次启动会被 QtWebEngine 重写），
# 在 psd overlay 模式下会被整体 copy-up 进不可回收的内存（约 15MB）。
# 常驻实例（qb-server）只编译一次 shader，禁用后无感知。
c.qt.args = ["disable-gpu-shader-disk-cache"]
# 限制 HTTP 磁盘缓存上限（~/.cache/qutebrowser/webengine/Cache）：
# 默认无上限，视频分段会累积到数 GB。300MB 足够日常网页，视频冷数据更快被 LRU 淘汰。
c.content.cache.size = 320 * 1024 * 1024

# ==================== 窗口缓冲：强制 8bit/通道（修屏幕偏色） ====================
# 现象：连写死的颜色也会偏——窗口表面被量化成 RGB565 后，任何颜色提交前都会失真。
# 原因：Qt 拿 QSurfaceFormat 的通道位宽去 eglChooseConfig，位宽没指定（-1）时 Mesa 会把
# 第一个可用 config 给成 RGB565（16bit），窗口表面于是 R/B 只有 5bit、G 只有 6bit
# （步进 8 / 4），任何颜色提交前都被量化。只有走 Qt Quick 的窗口受影响：QtWebEngine
# 的视图是 QQuickWidget，所以整个 qutebrowser 窗口（含 Qt 画的标签栏/状态栏）都中招；
# 普通 Qt Widgets 窗口用 shm XRGB8888，不受影响。
# 证据：WAYLAND_DEBUG=1 抓包，修复前窗口 dmabuf 是 RG16(DRM_FORMAT_RGB565)、
# 修复后是 XR24(XRGB8888)；
# 参考：同类问题 https://github.com/FreeCAD/FreeCAD/issues/23830
#      （上游 Qt 无全局开关，各 app 只能在创建 QApplication 前自己请求）
# 注意：必须在 QApplication 创建之前生效——config.py 的执行时机正好在其之前。
from qutebrowser.qt.gui import QSurfaceFormat as _QSurfaceFormat

_fmt = _QSurfaceFormat.defaultFormat()
_fmt.setRedBufferSize(8)
_fmt.setGreenBufferSize(8)
_fmt.setBlueBufferSize(8)
_fmt.setAlphaBufferSize(8)  # alpha 会顺带把 EGL config 从 RGB565 这类老配置上推开
_fmt.setDepthBufferSize(24)
_fmt.setStencilBufferSize(8)
_QSurfaceFormat.setDefaultFormat(_fmt)

# ==================== 会话：手动控制 ====================
c.session.default_name = ""  # 启动时不加载任何会话，永远开新页面
c.auto_save.session = False  # 退出时不自动保存会话
c.session.lazy_restore = False  # 不延迟加载恢复的标签页

# 源码里没有能关闭后台 _autosave 的配置项，这里直接从内部禁掉它的写入
import qutebrowser.misc.sessions as _sessions


def _noop_save_autosave(self):
    pass


_sessions.SessionManager._save_autosave = _noop_save_autosave

# ==================== 默认页面和搜索引擎 ====================
c.url.default_page = "about:blank"
c.url.start_pages = ["about:blank"]

c.url.searchengines = {
    "DEFAULT": "https://www.bing.com/search?q={}",
    "b": "https://www.bing.com/search?q={}",
    "g": "https://www.google.com/search?q={}",
    "ddg": "https://duckduckgo.com/?q={}",
}

# ==================== UI 字体：Sarasa UI SC（多层回退） ====================
_sarasa_ui = [
    "Sarasa UI SC",
    "Sarasa UI TC",
    "Sarasa UI J",
    "Sarasa UI K",
    "Sarasa UI HC",
    "Source Han Sans SC",
    "Microsoft YaHei",
    "WenQuanYi Micro Hei",
    "PingFang SC",
    "Hiragino Sans GB",
    "SimHei",
    "Arial",
    "sans-serif",
]
c.fonts.default_size = "16pt"
c.fonts.default_family = _sarasa_ui
c.fonts.prompts = "default_size default_family"
c.fonts.contextmenu = "default_size default_family"
c.fonts.tooltip = "default_size default_family"

# ==================== 网页字体：Sarasa（按语义分配，多层回退） ====================
_sarasa_sans = [
    "Sarasa Gothic SC",
    "Sarasa Gothic TC",
    "Sarasa Gothic J",
    "Sarasa Gothic K",
    "Sarasa Gothic HC",
    "Source Han Sans SC",
    "Microsoft YaHei",
    "WenQuanYi Micro Hei",
    "PingFang SC",
    "Hiragino Sans GB",
    "SimHei",
    "Arial",
    "sans-serif",
]
_sarasa_serif = [
    "Sarasa Gothic SC",
    "Sarasa Gothic TC",
    "Sarasa Gothic J",
    "Sarasa Gothic K",
    "Sarasa Gothic HC",
    "Source Han Serif SC",
    "SimSun",
    "STSong",
    "Times New Roman",
    "serif",
]
_sarasa_fixed = [
    "Sarasa Mono SC",
    "Sarasa Gothic SC",
    "Sarasa Gothic TC",
    "Sarasa Gothic J",
    "Source Han Sans SC",
    "WenQuanYi Micro Hei Mono",
    "Microsoft YaHei",
    "Courier New",
    "monospace",
]

c.fonts.web.family.standard = ", ".join(_sarasa_sans)
c.fonts.web.family.sans_serif = ", ".join(_sarasa_sans)
c.fonts.web.family.serif = ", ".join(_sarasa_serif)
c.fonts.web.family.fixed = ", ".join(_sarasa_fixed)
c.fonts.web.family.cursive = ", ".join(_sarasa_sans)  # Sarasa 没有草书字形，回退到无衬线
c.fonts.web.family.fantasy = ", ".join(_sarasa_sans)  # Sarasa 没有幻想字形，回退到无衬线

# ==================== 标签页：左侧显示 ====================
c.tabs.position = "left"
# 竖排标签栏宽度：刚好放得下 favicon。
# 由源码 TabBarStyle._tab_layout 的扣减顺序决定——padding 和 indicator 都是从
# 标签宽度里先扣掉，不是加在图标之外的：
#   icon 左边缘 x = padding.left(8) + indicator.width(4) + indicator.padding 右(4) = 16
#   再加上 iconSize().width()(28) = 44，右边留 2px → 46。
# 实测 37px 时 icon_rect.right=43 > tab.right=36，图标被切掉 7px（劈成两半）。
c.tabs.width = 46
# 只显示 favicon：format 留空，标签里不画任何文字
c.tabs.title.format = ""
c.tabs.title.format_pinned = ""
# 禁止省略号。"right"（默认值）在文字放不下时会画 …，一个标签一个。
c.tabs.title.elide = "none"
c.tabs.indicator.width = 4
c.tabs.padding = {"top": 6, "bottom": 6, "left": 8, "right": 8}

# ==================== 下载：由 aria2c 接管 ====================
# qutebrowser 没有"把下载转交外部程序"的选项（downloads.* 只有 location、
# open_dispatcher 这些），所以 aria2_downloads 在 qutebrowser.browser.downloads
# 的两个通用方法上包了一层：网页每发起一次下载就取 URL、取消浏览器这次下载、
# 把 URL 交给 userscripts/aria2 去调 aria2c。item 不入下载模型，下载条不会出现
# 任何条目。
#
# 留在内置下载器里的情况：file://（qutebrowser 会直接打开）、页面另存为
# （:download --mhtml）、content.pdfjs 打开时的 PDF、blob:/data: 这种只在
# 浏览器进程内有效的地址。下面两项只影响这些放行的情况。
import aria2_downloads  # noqa: E402,F401

c.downloads.location.directory = "~/downloads"
c.downloads.location.prompt = False

# 从页面里挑链接直接交给 aria2，不经过浏览器下载（站点靠 JS 生成地址时用得上）
config.bind(",d", "hint links userscript aria2")

# 隐私
c.content.cookies.accept = "no-3rdparty"
c.content.javascript.clipboard = "access"

# ==================== 语言 ====================
# qutebrowser 不读系统 locale，Accept-Language 的默认值是硬编码的 "en-US,en;q=0.9"。
# 它一手决定两件事：请求头本身（站点按内容协商发英文版页）和 JS 的 navigator.languages
# （SPA 站点在客户端自己判断语言，然后渲染英文登录页，微信扫码那栏就不出来了）。
# 语言标签用 BCP 47 的连字符形式，"zh-CN" 而非 "zh_CN"。
c.content.headers.accept_language = "zh-CN,zh;q=0.9,en;q=0.8"

# 广告拦截已关闭：每个请求前 `content.blocking.enabled` 会直接短路两个引擎（hostblock:113,
# braveadblock:199），不会下载规则、不会解析列表。恢复拦截需要先装回依赖：
#   sudo pacman -S python-adblock，然后 method="adblock" + adblock.lists + :adblock-update。
# ,b 对当前网站开关拦截（官方 FAQ 推荐做法，误伤时一键放行）
c.content.blocking.enabled = False
# 即使将来临时打开 enabled 也不要回落到默认 StevenBlack 列表（每次启动要重下 2.4 MB）。
c.content.blocking.hosts.lists = []
config.bind(
    ",b", "config-cycle -p -u *://{url:host}/* content.blocking.enabled true false"
)

# 快捷键
config.bind("J", "tab-next")
config.bind("K", "tab-prev")
config.unbind("f")  # 禁用 hint follow

# 外部编辑器：文本框内 <Ctrl+E>（默认键位 edit-text）调 nvim 编辑
c.editor.command = [
    "footclient",
    "-e",
    "nvim",
    "{file}",
    "-c",
    "normal {line}G{column0}l",
]

# ==================== Gruvbox Material Dark Medium 配色 ====================
# 色值取上游 sainnhe/gruvbox-material（dark + medium background + material foreground）

# 背景色 (palette1 - dark medium)
bg_dim = "#1B1B1B"
bg0 = "#282828"
bg1 = "#32302F"
bg2 = "#32302F"
bg3 = "#45403D"
bg4 = "#45403D"
bg5 = "#5A524C"
# 语义背景（上游 bg_visual_*：消息、提示等用的深色底）
bg_visual = "#443840"
bg_red = "#4C3432"
bg_yellow = "#4F422E"
bg_green = "#3B4439"
bg_blue = "#374141"
bg_purple = "#443840"

# 前景色 (palette2 - material dark)
fg = "#D4BE98"
red = "#EA6962"
orange = "#E78A4E"
yellow = "#D8A657"
green = "#A9B665"
aqua = "#89B482"
blue = "#7DAEA3"
purple = "#D3869B"
grey0 = "#7C6F64"
grey1 = "#928374"
grey2 = "#A89984"

# 状态栏颜色
statusline1 = "#A9B665"
statusline2 = "#D4BE98"
statusline3 = "#EA6962"

# 选中/悬停底色：上游 Visual 默认 grey background → bg3 #45403D，前景保持原色。
# 标签与补全列表的底色都是 bg1 #32302F。
selection_bg = "#45403D"

# 状态栏
c.colors.statusbar.normal.bg = bg0
c.colors.statusbar.normal.fg = fg
c.colors.statusbar.insert.bg = bg0
c.colors.statusbar.insert.fg = green
c.colors.statusbar.command.bg = bg0
c.colors.statusbar.command.fg = fg
c.colors.statusbar.url.success.http.fg = blue
c.colors.statusbar.url.success.https.fg = green
c.colors.statusbar.url.error.fg = red
c.colors.statusbar.url.warn.fg = orange
c.colors.statusbar.url.hover.fg = aqua
c.colors.statusbar.progress.bg = statusline1

# 标签栏
c.colors.tabs.bar.bg = bg_dim
c.colors.tabs.indicator.start = green
c.colors.tabs.indicator.stop = red
c.colors.tabs.indicator.error = red
c.colors.tabs.indicator.system = "rgb"
c.colors.tabs.odd.bg = bg1
c.colors.tabs.odd.fg = fg
c.colors.tabs.even.bg = bg1
c.colors.tabs.even.fg = fg
c.colors.tabs.selected.odd.bg = selection_bg
c.colors.tabs.selected.odd.fg = fg
c.colors.tabs.selected.even.bg = selection_bg
c.colors.tabs.selected.even.fg = fg
c.colors.tabs.pinned.odd.bg = bg1
c.colors.tabs.pinned.odd.fg = fg
c.colors.tabs.pinned.even.bg = bg1
c.colors.tabs.pinned.even.fg = fg
c.colors.tabs.pinned.selected.odd.bg = selection_bg
c.colors.tabs.pinned.selected.odd.fg = fg
c.colors.tabs.pinned.selected.even.bg = selection_bg
c.colors.tabs.pinned.selected.even.fg = fg

# 下载栏
c.colors.downloads.bar.bg = bg0
c.colors.downloads.start.bg = green
c.colors.downloads.start.fg = bg0
c.colors.downloads.stop.bg = aqua
c.colors.downloads.stop.fg = bg0
c.colors.downloads.error.bg = red
c.colors.downloads.error.fg = bg0

# 提示
c.colors.hints.bg = bg1
c.colors.hints.fg = fg
c.colors.hints.match.fg = green

# 消息
c.colors.messages.error.bg = bg_red
c.colors.messages.error.fg = red
c.colors.messages.info.bg = bg1
c.colors.messages.info.fg = fg
c.colors.messages.warning.bg = bg_yellow
c.colors.messages.warning.fg = yellow

# 补全
c.colors.completion.fg = fg
c.colors.completion.odd.bg = bg1
c.colors.completion.even.bg = bg1
c.colors.completion.category.bg = bg0
c.colors.completion.category.fg = fg
c.colors.completion.category.border.top = bg0
c.colors.completion.category.border.bottom = bg0
# 选中补全项：上游 Visual 的 bg3 #45403D，前景保持 fg
c.colors.completion.item.selected.bg = selection_bg
c.colors.completion.item.selected.fg = fg
c.colors.completion.item.selected.border.top = selection_bg
c.colors.completion.item.selected.border.bottom = selection_bg
# 匹配字符在选中项与未选中项都用 green，避免落回 qutebrowser 默认红色 #ff4444
c.colors.completion.item.selected.match.fg = green
c.colors.completion.match.fg = green
c.colors.completion.scrollbar.bg = bg0
c.colors.completion.scrollbar.fg = fg

# 键提示
c.colors.keyhint.bg = bg0
c.colors.keyhint.fg = fg
c.colors.keyhint.suffix.fg = green

# 网页暗色模式
c.colors.webpage.preferred_color_scheme = "dark"
c.colors.webpage.darkmode.enabled = True
c.colors.webpage.darkmode.algorithm = "lightness-cielab"
c.colors.webpage.darkmode.policy.images = "never"
c.colors.webpage.darkmode.threshold.background = 87

# 全局页面底色：Gruvbox Material bg0，亮度低于阈值，darkmode 不会把它反转成纯黑（见 dark-bg.css）
# 用绝对路径：相对文件名 "dark-bg.css" 在这一版会校验失败
# （Invalid value 'dark-bg.css' - expected a value of type list but got str），
# 一旦抛异常，本行之后的所有设置都不会生效。
from pathlib import Path as _Path

c.content.user_stylesheets = [str(_Path.home() / ".config/qutebrowser/dark-bg.css")]

# 全局缩放
c.zoom.default = "120%"
