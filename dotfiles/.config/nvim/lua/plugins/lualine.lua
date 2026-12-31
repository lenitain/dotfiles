-- ~/.config/nvim/lua/plugins/lualine.lua
return {
  "nvim-lualine/lualine.nvim",
  opts = {
    options = {
      -- 用主题自带的 lualine 配色：上游 sainnhe/gruvbox-material 自带
      -- lua/lualine/themes/gruvbox-material.lua，lualine 的 auto 按 colorscheme 名
      -- 自动匹配，不做任何二次定制。
      theme = "auto",
      -- 分隔用圆角：把 lualine 默认的尖角 powerline 字形换成 Nerd Font 的半圆。
      --   section_separators（段与段之间，实心半圆）：
      --     left  = U+E0B4（D 形）——左分组（a/b）收尾时向右鼓出圆头
      --     right = U+E0B6（反 D 形）——右分组（y/z）起头时向左鼓出圆头
      --   component_separators（同一段内的组件之间，细半圆）：
      --     left  = U+E0B5（) 形）——左分组，朝右
      --     right = U+E0B7（( 形）——右分组，朝左
      section_separators = { left = "\u{E0B4}", right = "\u{E0B6}" },
      component_separators = { left = "\u{E0B5}", right = "\u{E0B7}" },
    },
    sections = {
      -- 左侧：默认是 branch + diff + diagnostics，这里去掉 branch（分支名已靠其他方式查看）
      lualine_b = { "diff", "diagnostics" },
      -- 中间状态栏显示文件完整路径
      -- path = 3 绝对路径，home 缩写为 ~ | path = 2 绝对路径 | path = 1 相对路径 | path = 0 仅文件名
      lualine_c = {
        {
          "filename",
          path = 3,
          -- 未保存/只读标记用高亮色显示（颜色在下方 config 里定义）
          symbols = {
            modified = "%#LualineModified#●",
            readonly = "%#LualineReadonly#[-]",
            unnamed = "[No Name]",
            newfile = "[New]",
          },
        },
      },
      -- 右侧：encoding + filetype
      -- 去掉了默认的 fileformat（unix/dos/mac 换行图标，就是那个企鹅）
      lualine_x = { "encoding", "filetype" },
      -- 默认的 progress（Top/Bot/百分比）换成行/总行:列
      -- %L 是 Vim 原生 statusline 的总行数；%3l、%-2c 的宽度对齐模仿自带的 location
      lualine_y = {},
      lualine_z = { "%3l/%L:%-2c" },
    },
  },
  config = function(_, opts)
    -- 先 setup，让 lualine 生成各段的背景色
    require("lualine").setup(opts)
    -- 取某高亮组的某个颜色属性；组不存在或没设该属性时返回 nil，nvim 会回落到默认前景
    local function get(name, what)
      local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name })
      if ok and hl then
        return hl[what]
      end
    end
    -- 未保存圆点：前景取主题 DiagnosticOk（gruvbox-material 下为绿色），背景继承状态栏段背景，避免出现独立高亮块
    -- 背景取自文件名所在的 lualine_c_normal，这样圆点融入状态栏
    vim.api.nvim_set_hl(0, "LualineModified", {
      fg = get("DiagnosticOk", "fg"),
      bg = get("lualine_c_normal", "bg"),
      bold = true,
    })
    vim.api.nvim_set_hl(0, "LualineReadonly", {
      fg = get("Comment", "fg"),
      bg = get("lualine_c_normal", "bg"),
    })
  end,
}
