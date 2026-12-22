-- ~/.config/nvim/lua/plugins/colorscheme.lua
--
-- 配色基准：**sainnhe 原版 everforest 的渲染结果**（dark + medium + 上游默认选项）。
-- 校验方式：把原版 colors/everforest.vim + autoload/everforest.vim 挂到临时 rtp 里
-- headless 渲染一遍，导出「全部高亮组 → 解析后的最终取值」，再和本机的同名组做 diff。
-- 因此本文件只保留：
--   1) 上游默认选项（background = medium、ui_contrast = low）；
--   2) 移植版 (neanias/everforest-nvim) 与原版不一致的组和 terminal_color_* ——
--      逐项钉回原版取值；
--   3) on_highlights 里 B 节列出的少数已知例外（上游尚未覆盖的新组名等），
--      每条的取舍见对应注释。
-- 上游 README 的 Usages 列在多处与实现不符（Properties→fg vs 实现 Blue、Hint→green
-- vs 实现 Purple、Status Line 背景 bg1/bg0 vs 实现 bg2/bg1、Concealed Text→grey0
-- vs @conceal→Grey 等），配色一律以 colors/everforest.vim 的实现为准。
return {

  -- 注意：neanias/everforest-nvim 是纯 Lua 移植版，**不读任何 vim.g.everforest_\* 全局变量**
  -- （colors/everforest.lua 只有 `require("everforest").load()`，配置只能走 setup()）。
  {
    "neanias/everforest-nvim",
    lazy = false,
    priority = 1000,
    config = function()
      local everforest = require("everforest")
      everforest.setup {
        -- 上游默认：background = "medium"（autoload/everforest.vim:17）
        background = "medium",
        -- 上游默认：diagnostic_virtual_text = "grey"（autoload/everforest.vim:34）——
        -- 诊断虚影文字一律 grey1，而不是按级别染色（移植版默认 "coloured"，
        -- 会让 VirtualText* / LspCodeLens* 变成红黄蓝紫）。
        diagnostic_virtual_text = "grey",
        -- ui_contrast 也用上游默认 "low"（autoload/everforest.vim:25）：
        -- low 下 LineNr / LineNrAbove / LineNrBelow / Conceal / FoldColumn = bg5(#56635F)、
        -- CursorLineNr = grey1(#859289)，这就是真实 everforest 的样子。
        -- 若想让行号更亮（LineNr=grey0、CursorLineNr=grey2）就改成 "high"，
        -- 但那样需要额外补一行（移植版丢了 FoldColumn 的 ui_contrast 分支）：
        --   hl.FoldColumn.fg = palette.grey0   -- 上游 colors/everforest.vim:69-71
        on_highlights = function(hl, palette)
          -- ===== A. 移植版与原版不一致的组（钉回原版）=====
          -- 上游 TSConstant→Fg（colors/everforest.vim:590），移植版→Constant(aqua)：
          -- 影响 @constant / @constant.regex 等（表里也是 fg）。
          hl.TSConstant = { fg = palette.fg }
          -- 上游 TSSymbol→Fg（:633），移植版→Aqua：影响 @symbol / @string.special.symbol。
          hl.TSSymbol = { fg = palette.fg }
          -- 上游 TSStrike→Grey（:628），移植版只给 strikethrough 不给前景：
          -- 影响 @strike / @markup.strike / @text.strike。
          hl.TSStrike = { fg = palette.grey1, strikethrough = true }
          -- 上游 FloatTitle 用 fg（:192），移植版用 grey1；背景/bold 两者一致，只改 fg。
          hl.FloatTitle.fg = palette.fg
          -- 上游 PmenuKind/PmenuExtra（:184-185）移植版完全没定义：
          --   PmenuKind  = green on bg2
          --   PmenuExtra = grey2 on bg2
          hl.PmenuKind = { fg = palette.green, bg = palette.bg2 }
          hl.PmenuExtra = { fg = palette.grey2, bg = palette.bg2 }
          -- 上游 CurrentWord 默认是 "grey background"（autoload/everforest.vim:29 → bg2），
          -- 移植版只给 bold。LspReference* 也链到它。
          hl.CurrentWord = { bg = palette.bg2 }
          -- 上游给 Cursor 用显式的 bg0-on-fg（:92；移植版是 reverse，视觉等价），
          -- lCursor / TermCursor 同理（:92）。都按上游钉死。
          hl.Cursor = { fg = palette.bg0, bg = palette.fg }
          hl.lCursor = { fg = palette.bg0, bg = palette.fg }
          hl.TermCursor = { fg = palette.bg0, bg = palette.fg }
          -- 上游诊断下划线只给波浪线着色（sp），文字保留语法色；移植版把文字也染色了。
          hl.DiagnosticUnderlineError = { undercurl = true, sp = palette.red }
          hl.DiagnosticUnderlineWarn = { undercurl = true, sp = palette.yellow }
          hl.DiagnosticUnderlineInfo = { undercurl = true, sp = palette.blue }
          hl.DiagnosticUnderlineHint = { undercurl = true, sp = palette.purple }
          hl.DiagnosticUnderlineOk = { undercurl = true, sp = palette.green }
          -- 上游未定义这几个名字，会落到 nvim 自带默认（Special/Structure 等）而不是
          -- everforest 的设计；按上游对应组（TSConstant/TSStringSpecial/TSURI/TSNote）补上。
          hl["@constant.regex"] = { fg = palette.fg }
          hl["@punctuation.bracket.regex"] = { fg = palette.fg }
          hl["@string.special.uri"] = { fg = palette.blue, underline = true } -- 上游 TSURI :645
          hl["@markup.note"] = { fg = palette.bg0, bg = palette.green, bold = true } -- 上游 TSNote :578/:705
          -- 有意保留的一条"超出上游"：nvim-treesitter 已把 url 组名从 @string.special.uri
          -- 改成 @string.special.url，而上游只映射了旧名（:737），新名会掉到 nvim 默认的
          -- 纯下划线。这里两者都按 TSURI（蓝 + 下划线）处理。
          hl["@string.special.url"] = { fg = palette.blue, underline = true }
          -- 上游已定义但移植版漏掉的两个 TSX 组（上游 :2572 / :2575）。
          hl["@keyword.import.tsx"] = { fg = palette.purple }
          hl["@punctuation.special.tsx"] = { fg = palette.orange }
          -- ===== B. 已知例外（与上游渲染结果不同，都是有原因的）=====
          -- 1) 上游尚未跟进的新组名（上游只映射了旧名，新名会掉回通用组）：
          --      @keyword.import.go  → 上游只映射 @include.go，新名渲染成 red；
          --                            这里保留 goTSInclude=purple（上游自己的专门组）。
          --      @keyword.modifier   → 上游只映射 @type.qualifier，新名渲染成 red；
          --                            这里保留 TSTypeQualifier=orange。
          --      @string.special.url → 见上，保留 TSURI。
          --    想要"与上游逐 bit 相同"就把这三个组也钉成上游渲染值（red/red/纯下划线）。
          -- 2) 上游疑似疏漏：TSStrike→Grey（:628）没有 strikethrough，而组名就是"删除线"；
          --    这里用 grey1 + strikethrough。想严格一致就去掉上面 hl.TSStrike 的样式。
          -- 3) 语义 token 层（@lsp.*）：当前配置没有提供语义 token 的 LSP 服务器，
          --    这些组不会渲染，未做逐一对齐。
          -- 4) @variable.member.yaml：上游只映射旧名 @field.yaml，新名渲染成蓝；这里
          --    由主题给绿。yaml 查询两个名字都不发（键走 @property），实际不渲染。
          -- ===== C. 选中 / 悬停 =====
          -- 按 upstream palette.md 的 Selection and Hover 规则：20% accent 叠在所在底色上，
          -- 前景保持原色。只设 bg，不设 fg 和属性，也不再使用 reverse。
          -- PmenuSel 同时驱动 blink.cmp 菜单（BlinkCmpMenuSelection 链接到它）与 WildMenu；
          -- Pmenu 底色是 bg2，green #a7c080 20% 叠 bg2 #3d484d = #526057。
          hl.PmenuSel = { bg = "#526057" }
          -- 文本选区（HighlightedyankRegion 等 Visual 的链接组一起生效）：叠在 bg0 上 = #455149。
          hl.Visual = { bg = "#455149" }
          hl.VisualNOS = { bg = "#455149" }
          -- 活动标签页：green #a7c080 20% 叠 tabline 底色 bg1 #343f44 = #4b5950，文字沿用 Normal fg。
          hl.TabLineSel = { bg = "#4b5950" }
          -- BlinkCmpDocCursorLine 是文档弹窗（NormalFloat，底色 bg2）里的当前行，
          -- 与 PmenuSel 同一合成色。
          hl.BlinkCmpDocCursorLine = { bg = "#526057" }
          -- ===== D. diff 行内改动（hunk.nvim）=====
          -- hunk.nvim 用 Neovim 原生 diffthis 渲染（lua/hunk/ui/file.lua:20），行内改动块走
          -- DiffText；diffopt 带 inline:char 时新增文字走 DiffTextAdd（默认 link 到 DiffText）。
          -- 上游 DiffText = bg0 字 on blue 底：深色字挖在 #7fbbb3 亮青块里，是反色块。
          -- 改为与 Selection/Hover 同样的 alpha 叠加，但不透明度更高（20% → 35%）：
          -- blue #7fbbb3 35% 叠在 DiffChange 行底色 bg_blue #3a515d 上 = #52767b，
          -- 不设 fg，保留语法前景色。
          hl.DiffText = { bg = "#52767b" }
        end,
      }
      -- 终端 16 色：上游 colors/everforest.vim:537-568 在 dark 下把 0–7 与 8–15
      -- 设成同一组值（black = bg3、white = fg）；移植版把 black/white 互换且 bright 色
      -- 混入白色，会让 :terminal / nvim_open_term 里的 8–15 号色偏离 everforest。
      -- 挂在 ColorScheme 上，手动重新 :colorscheme everforest 时也能钉回上游；
      -- foot.ini 的 regular / bright 与这里保持同一组值。
      local terminal_palette = {
        "#475258", "#e67e80", "#a7c080", "#dbbc7f", "#7fbbb3", "#d699b6", "#83c092", "#d3c6aa",
        "#475258", "#e67e80", "#a7c080", "#dbbc7f", "#7fbbb3", "#d699b6", "#83c092", "#d3c6aa",
      }
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("EverforestTerminalPalette", { clear = true }),
        pattern = "everforest",
        callback = function()
          for i, color in ipairs(terminal_palette) do
            vim.g["terminal_color_" .. (i - 1)] = color
          end
        end,
      })
      vim.cmd.colorscheme("everforest")
    end,
  },
}
