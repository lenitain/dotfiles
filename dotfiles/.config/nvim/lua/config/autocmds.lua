-- 自动命令配置

local api = vim.api
local aug = api.nvim_create_augroup("UserConfig", { clear = true })

-- 1. 文件检查：当文件被外部修改时自动重新加载
api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave" }, {
  group = aug,
  callback = function()
    if vim.o.buftype ~= "nofile" then
      vim.cmd("checktime")
    end
  end,
})

-- 2. 高亮复制：复制文本时短暂高亮显示复制区域
--    0.13 起 vim.highlight.on_yank 已废弃（vim.highlight 本身在 0.11 就改名 vim.hl），
--    改用 vim.hl.hl_op：它从 vim.v.event 取 regtype/operator，行为与旧 on_yank 一致。
api.nvim_create_autocmd("TextYankPost", {
  group = aug,
  callback = function()
    vim.hl.hl_op({ higroup = "IncSearch", timeout = 200 })
  end,
})

-- 3. 窗口调整：当 Neovim 窗口大小改变时自动调整布局，然后恢复当前 tab
api.nvim_create_autocmd("VimResized", {
  group = aug,
  callback = function()
    local current = vim.api.nvim_get_current_tabpage()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. current)
  end,
})

-- 4. 恢复光标位置：打开文件时恢复上次光标位置
api.nvim_create_autocmd("BufReadPost", {
  group = aug,
  callback = function(event)
    -- 排除 gitcommit 等需要从头编辑的文件
    local excluded = { gitcommit = true }
    local ft = vim.bo[event.buf].filetype
    if excluded[ft] then
      return
    end
    -- 防重复标记
    if vim.b[event.buf].user_cursor_restored then
      return
    end
    vim.b[event.buf].user_cursor_restored = true
    local mark = api.nvim_buf_get_mark(event.buf, '"')
    local lcount = api.nvim_buf_line_count(event.buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- 5. 快速退出：在帮助、快速修复等窗口中按 q 退出
api.nvim_create_autocmd("FileType", {
  group = aug,
  pattern = {
    "help",
    "man",
    "qf",
    "lspinfo",
    "spectre_panel",
    "PlenaryTestPopup",
    "startuptime",
    "tsplayground",
    "neotest-output",
    "checkhealth",
    "neotest-summary",
    "neotest-output-panel",
  },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buf = event.buf, silent = true })
  end,
})

-- 6. 拼写检查已关闭：不再对任何 filetype 自动 set spell


-- 7. markdown/JSON 文件设置：不隐藏任何字符
--    conceallevel 是窗口选项，而 FileType 可能在 nvim_buf_call 的临时窗口里触发
--    （hunk.nvim 等虚拟 buffer），buffer 之后才挂到真正的窗口上；所以除了按
--    filetype 立刻生效，还要在窗口显示该 buffer 时再设一次。
local no_conceal_fts = { "markdown", "markdown_inline", "json", "jsonc", "json5" }

local function disable_conceal(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.wo[win].conceallevel = 0
  end
end

api.nvim_create_autocmd("FileType", {
  group = aug,
  pattern = no_conceal_fts,
  callback = function(event)
    disable_conceal(event.buf)
  end,
})

api.nvim_create_autocmd("BufWinEnter", {
  group = aug,
  callback = function(event)
    if vim.tbl_contains(no_conceal_fts, vim.bo[event.buf].filetype) then
      disable_conceal(event.buf)
    end
  end,
})

-- 8. 输入法自动切换：切回 Normal 模式时切换到英文
--    ModeChanged 的 "*:n" 覆盖所有进入普通模式的路径（插入/可视/命令行/
--    operator-pending/终端 → 普通），InsertLeave 是它的子集，只挂这一条，
--    每次进入普通模式调用一次。
local fcitx5_available = vim.fn.executable("fcitx5-remote") == 1
if fcitx5_available then
  api.nvim_create_autocmd("ModeChanged", {
    group = aug,
    pattern = "*:n",
    callback = function()
      os.execute("fcitx5-remote -c")
    end,
  })
end

-- 9. 自动创建目录：保存文件时自动创建不存在的目录
api.nvim_create_autocmd("BufWritePre", {
  group = aug,
  callback = function(event)
    if event.match:match("^%w%w+://") then
      return
    end
    local file = vim.uv.fs_realpath(event.match) or event.match
    vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
  end,
})
