-- jj.nvim：log / status 是入口；hunk 级编辑的界面交给 hunk.nvim。
-- 1. 注册 "hunk" diff backend：<S-d> / 可视范围 diff 在本 Neovim 内新开 tab，
--    直接调用 hunk.view(left, right)。左右目录由一个一次性的 jj diff
--    merge-tool 生成，不启动第二个 nvim，q 只关闭 tab 回到 log。
-- 2. `:Jdiffedit` / <leader>Jd：仍用 jj diffedit + ui.diff-editor 的 hunk
--    editor（外部进程），负责交互式挑选 hunk 写回 output。
-- 3. log 打开时占最左一列，右侧直接放 hunk.nvim 的三列（tree/left/right），
--    预览光标所在 revision 的 diff；光标在 log 中移动时异步刷新。
-- 4. <leader>j 幂等开关左侧 jj log 面板。

local CAPTURE_TOOL = "hunk-capture"
local CAPTURE_SCRIPT =
  [[rm -rf "$JJ_HUNK_CAPTURE_ROOT/left" "$JJ_HUNK_CAPTURE_ROOT/right" && cp -a "$1" "$JJ_HUNK_CAPTURE_ROOT/left" && cp -a "$2" "$JJ_HUNK_CAPTURE_ROOT/right"]]

local view_session ---@type table|nil
local view_seq = 0
local view_maps_group ---@type integer|nil
local preview_maps_group ---@type integer|nil
local placeholder_buf ---@type integer|nil
local terminal_hook_installed = false

local function capture_config_args()
  return {
    "--config",
    "merge-tools.hunk-capture.program='sh'",
    "--config",
    "merge-tools.hunk-capture.diff-invocation-mode='dir'",
    "--config",
    "merge-tools.hunk-capture.diff-do-chdir=false",
    "--config",
    "merge-tools.hunk-capture.diff-expected-exit-codes=[0,1]",
    "--config",
    'merge-tools.hunk-capture.diff-args=["-c", \''
      .. CAPTURE_SCRIPT
      .. '\', "capture", "$left", "$right"]',
  }
end

local function dir_is_empty(path)
  if vim.fn.isdirectory(path) ~= 1 then
    return true
  end
  local handle = vim.uv.fs_scandir(path)
  if not handle then
    return true
  end
  return vim.uv.fs_scandir_next(handle) == nil
end

local function delete_temp(root)
  if root and root ~= "" then
    pcall(vim.fn.delete, root, "rf")
  end
end

-- ==================== 新 tab 的 hunk 视图（<S-d> / <leader>Jc 等） ====================

local close_view
local function apply_close_maps(buf)
  if not view_session or not view_session.prefix or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  if not vim.startswith(vim.api.nvim_buf_get_name(buf), view_session.prefix) then
    return
  end
  vim.keymap.set("n", "q", close_view, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = "关闭 hunk 视图",
  })
  vim.keymap.set("n", "<Esc>", close_view, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = "关闭 hunk 视图",
  })
end

local function ensure_view_autocmd()
  if view_maps_group then
    return
  end
  view_maps_group = vim.api.nvim_create_augroup("JjHunkViewClose", { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
    group = view_maps_group,
    callback = function(ev)
      vim.schedule(function()
        apply_close_maps(ev.buf)
      end)
    end,
  })
end

close_view = function()
  local s = view_session
  if not s then
    return
  end
  view_session = nil
  s.closed = true

  if vim.api.nvim_tabpage_is_valid(s.tab) and #vim.api.nvim_list_tabpages() > 1 then
    pcall(vim.api.nvim_set_current_tabpage, s.tab)
    pcall(function()
      vim.cmd("tabclose!")
    end)
  end

  if vim.api.nvim_tabpage_is_valid(s.origin_tab) then
    pcall(vim.api.nvim_set_current_tabpage, s.origin_tab)
    if vim.api.nvim_win_is_valid(s.origin_win) then
      pcall(vim.api.nvim_set_current_win, s.origin_win)
      if vim.api.nvim_buf_is_valid(s.origin_buf) then
        pcall(vim.api.nvim_win_set_buf, s.origin_win, s.origin_buf)
      end
      pcall(vim.api.nvim_win_set_cursor, s.origin_win, s.origin_pos)
    end
  end

  if s.prefix then
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.startswith(vim.api.nvim_buf_get_name(buf), s.prefix) then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
  end

  if s.root then
    delete_temp(s.root)
  end
end

-- hunk 每次 open_file 都会重新 set_global_bindings（把 q 映射回 qa），
-- 在 on_preview/on_open 回调返回后同步重绑，避免紧接着的 q 落到 qa 上。
local function rebind_tab_view_maps()
  if not (view_session and view_session.prefix) then
    return
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.startswith(vim.api.nvim_buf_get_name(buf), view_session.prefix) then
      apply_close_maps(buf)
    end
  end
end
_G.__jj_rebind_hunk_view_maps = rebind_tab_view_maps

local function open_hunk_tab(left, right, root, label)
  close_view()
  ensure_view_autocmd()

  local origin_tab = vim.api.nvim_get_current_tabpage()
  local origin_win = vim.api.nvim_get_current_win()
  local origin_buf = vim.api.nvim_get_current_buf()
  local origin_pos = vim.api.nvim_win_get_cursor(origin_win)

  vim.cmd("tabnew")
  local tab = vim.api.nvim_get_current_tabpage()
  local placeholder = vim.api.nvim_get_current_buf()
  local tree_win = vim.api.nvim_get_current_win()

  local ok, viewed = pcall(function()
    require("lazy").load({ plugins = { "hunk.nvim" } })
    return require("hunk").view(left, right)
  end)
  if not ok or not viewed then
    if vim.api.nvim_tabpage_is_valid(tab) and #vim.api.nvim_list_tabpages() > 1 then
      pcall(vim.api.nvim_set_current_tabpage, tab)
      pcall(function()
        vim.cmd("tabclose!")
      end)
    end
    if vim.api.nvim_tabpage_is_valid(origin_tab) then
      pcall(vim.api.nvim_set_current_tabpage, origin_tab)
    end
    if vim.api.nvim_buf_is_valid(placeholder) then
      pcall(vim.api.nvim_buf_delete, placeholder, { force = true })
    end
    delete_temp(root)
    vim.notify("打开 hunk 视图失败: " .. tostring(viewed), vim.log.levels.ERROR)
    return
  end

  local tree_name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(tree_win))
  local prefix = tree_name:match("^(hunk://view/[^/]+/)tree$")

  view_session = {
    tab = tab,
    root = root,
    label = label,
    prefix = prefix,
    origin_tab = origin_tab,
    origin_win = origin_win,
    origin_buf = origin_buf,
    origin_pos = origin_pos,
  }

  if vim.api.nvim_buf_is_valid(placeholder) and placeholder ~= vim.api.nvim_get_current_buf() then
    pcall(vim.api.nvim_buf_delete, placeholder, { force = true })
  end

  if prefix then
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.startswith(vim.api.nvim_buf_get_name(buf), prefix) then
        apply_close_maps(buf)
        vim.schedule(function()
          apply_close_maps(buf)
        end)
      end
    end
  end
end

local function show_hunk_view(jj_args, label)
  view_seq = view_seq + 1
  local seq = view_seq
  close_view()

  local root = vim.fn.tempname()
  vim.fn.mkdir(root, "p")

  local cmd = { "jj", "--no-pager", "diff", "--tool", CAPTURE_TOOL }
  vim.list_extend(cmd, capture_config_args())
  vim.list_extend(cmd, jj_args)

  vim.system(cmd, { env = { JJ_HUNK_CAPTURE_ROOT = root }, text = true }, function(out)
    if seq ~= view_seq then
      delete_temp(root)
      return
    end
    vim.schedule(function()
      if seq ~= view_seq then
        delete_temp(root)
        return
      end

      if out.code ~= 0 then
        local msg = vim.trim(out.stderr or "")
        if msg == "" then
          msg = "jj diff 退出码 " .. tostring(out.code)
        end
        delete_temp(root)
        vim.notify("打开 hunk 视图失败: " .. msg, vim.log.levels.ERROR)
        return
      end

      local left, right = root .. "/left", root .. "/right"
      if dir_is_empty(left) and dir_is_empty(right) then
        delete_temp(root)
        vim.notify(string.format("revision %s 没有改动", label or ""), vim.log.levels.INFO)
        return
      end

      open_hunk_tab(left, right, root, label)
    end)
  end)
end

-- ==================== 左侧 jj log + 右侧 hunk.nvim 三列实时预览 ====================

-- 布局：[ jj log ] | [ tree ] | [ left ] | [ right ]
-- log 在左侧占一列，右侧由 hunk.view() 生成原生三列；光标移动时异步重建右侧视图。

local preview = {
  log_buf = nil, ---@type integer|nil
  log_win = nil, ---@type integer|nil
  host = nil, ---@type integer|nil -- 右侧 hunk 三列中的 tree 窗口（稳定锚点）
  original_buf = nil, ---@type integer|nil -- host 原来的 buffer，退出预览时还原
  wins = {}, ---@type integer[] -- 当前 hunk 视图占用的窗口（tree/left/right）
  prefix = nil, ---@type string|nil -- 当前 hunk://view/<id>/ 前缀
  root = nil, ---@type string|nil -- 当前 hunk 视图的临时目录
  displayed_rev = nil, ---@type string|nil
  requested_rev = nil, ---@type string|nil
  tree_buf = nil, ---@type integer|nil
  tree_win = nil, ---@type integer|nil
  log_width = nil, ---@type integer|nil
  log_origin = nil, ---@type integer|nil
  log_cursor = nil, ---@type integer[]|nil
  job = nil, ---@type vim.SystemObj|nil
  seq = 0,
  wait_retries = 0,
  _rendering = false,
  focus_after_render = false,
  autocmds = {}, ---@type integer[]
}

local function get_placeholder_buf()
  if placeholder_buf and vim.api.nvim_buf_is_valid(placeholder_buf) then
    return placeholder_buf
  end
  placeholder_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[placeholder_buf].buftype = "nofile"
  vim.bo[placeholder_buf].bufhidden = "hide"
  vim.bo[placeholder_buf].swapfile = false
  vim.bo[placeholder_buf].filetype = "jj-preview"
  vim.bo[placeholder_buf].modifiable = true
  return placeholder_buf
end

local function show_placeholder(lines)
  local buf = get_placeholder_buf()
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  local host = preview.host
  if host and vim.api.nvim_win_is_valid(host) then
    pcall(vim.api.nvim_win_set_buf, host, buf)
  end
end

local function restore_host_buffer()
  local host = preview.host
  if not (host and vim.api.nvim_win_is_valid(host)) then
    return
  end
  local buf = preview.original_buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    buf = get_placeholder_buf()
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "" })
    vim.bo[buf].modifiable = false
  end
  pcall(vim.api.nvim_win_set_buf, host, buf)
end

local function hunk_tree_width()
  local ok, cfg = pcall(require, "hunk.config")
  local width = ok and cfg.ui and cfg.ui.tree and cfg.ui.tree.width or 35
  if type(width) ~= "number" or width <= 0 then
    return 35
  end
  if width <= 1 then
    return math.max(1, math.floor(vim.o.columns * width))
  end
  return math.floor(width)
end

-- 四列宽度总和 = 终端列数 - 3 个竖直分隔符
local function preview_columns()
  local total = vim.o.columns
  local tree = hunk_tree_width()
  local preferred = math.max(46, math.floor(total * 0.28))
  local max_log = math.max(20, total - tree - 3 - 20)
  local log_w = preview.log_width or math.max(20, math.min(80, preferred, max_log))
  log_w = math.max(20, math.min(log_w, max_log))
  local usable = math.max(2, total - log_w - tree - 3)
  local left_w = math.max(1, math.floor(usable / 2))
  local right_w = math.max(1, usable - left_w)
  return log_w, tree, left_w, right_w
end

local function resize_preview_columns()
  local host = preview.host
  if not (host and vim.api.nvim_win_is_valid(host)) then
    return
  end
  local log_win = preview.log_win
  local log_w, tree_w, left_w, right_w = preview_columns()
  local others = {}
  for _, w in ipairs(preview.wins) do
    if w ~= host and vim.api.nvim_win_is_valid(w) then
      table.insert(others, w)
    end
  end
  table.sort(others, function(a, b)
    return vim.api.nvim_win_get_position(a)[2] < vim.api.nvim_win_get_position(b)[2]
  end)
  if not (log_win and vim.api.nvim_win_is_valid(log_win)) or #others < 2 then
    return
  end
  preview.log_width = log_w
  pcall(vim.api.nvim_win_resize, log_win, log_w, -1)
  pcall(vim.api.nvim_win_resize, host, tree_w, -1)
  pcall(vim.api.nvim_win_resize, others[1], left_w, -1)
  pcall(vim.api.nvim_win_resize, others[2], right_w, -1)
end

local function teardown_view()
  local host = preview.host
  local current = vim.api.nvim_get_current_win()
  local closing_current = false
  for _, w in ipairs(preview.wins) do
    if w ~= host and w == current and vim.api.nvim_win_is_valid(w) then
      closing_current = true
    end
  end
  if closing_current then
    local target = preview.log_win
    if not (target and vim.api.nvim_win_is_valid(target)) then
      target = host
    end
    if target and vim.api.nvim_win_is_valid(target) then
      pcall(vim.api.nvim_set_current_win, target)
    end
  end
  for _, w in ipairs(preview.wins) do
    if w ~= host and vim.api.nvim_win_is_valid(w) then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end
  preview.wins = {}
  restore_host_buffer()
  if host and vim.api.nvim_win_is_valid(host) then
    pcall(vim.api.nvim_set_option_value, "winfixwidth", false, { win = host })
  end

  local prefix = preview.prefix
  preview.prefix = nil
  if prefix then
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.startswith(vim.api.nvim_buf_get_name(b), prefix) then
        pcall(vim.api.nvim_buf_delete, b, { force = true })
      end
    end
  end

  delete_temp(preview.root)
  preview.root = nil
  preview.tree_win = nil
  preview.tree_buf = nil
end

local function invalidate_preview_state()
  preview.seq = preview.seq + 1
  if preview.job then
    pcall(preview.job.kill, preview.job, 15)
    preview.job = nil
  end
  preview.wait_retries = 0
  preview.displayed_rev = nil
  preview.requested_rev = nil
  for _, id in ipairs(preview.autocmds) do
    pcall(vim.api.nvim_del_autocmd, id)
  end
  preview.autocmds = {}
end

-- 撤掉右侧 hunk 视图但保留 host 窗口和标记（log 重新渲染时复用）
local function collapse_preview()
  invalidate_preview_state()
  teardown_view()
  preview.log_buf = nil
  preview.log_win = nil
end

-- 彻底结束预览（log 被关闭或被其他 jj 视图替换）
local function shutdown_preview()
  local host = preview.host
  invalidate_preview_state()
  teardown_view()
  preview.log_buf = nil
  preview.log_win = nil
  if host and vim.api.nvim_win_is_valid(host) then
    vim.w[host].jj_preview_host = nil
  end
  preview.host = nil
  preview.original_buf = nil
  preview.log_width = nil
  preview.log_origin = nil
  preview.log_cursor = nil
end

local function find_win_with_buf(buf)
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_buf(w) == buf then
      return w
    end
  end
end

local function get_revset_for_cursor(buf, win)
  if not (buf and vim.api.nvim_buf_is_valid(buf) and win and vim.api.nvim_win_is_valid(win)) then
    return nil
  end
  if vim.api.nvim_win_get_buf(win) ~= buf then
    return nil
  end
  local parser = require("jj.core.parser")
  local cur = vim.api.nvim_win_get_cursor(win)[1]
  for line_nr = cur, 1, -1 do
    local line = vim.api.nvim_buf_get_lines(buf, line_nr - 1, line_nr, false)[1]
    if line then
      local rev = parser.get_revset(line)
      if rev then
        return rev
      end
    end
  end
  return nil
end

local function bind_preview_maps(buf)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local prefix = preview.prefix
  if not prefix or not vim.startswith(vim.api.nvim_buf_get_name(buf), prefix) then
    return
  end
  local function focus_log()
    local win = preview.log_win
    if win and vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_set_current_win, win)
    end
  end
  vim.keymap.set("n", "q", focus_log, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = "回到 jj log",
  })
  vim.keymap.set("n", "<Esc>", focus_log, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = "回到 jj log",
  })
end

local function rebind_preview_buffers()
  if not preview.prefix then
    return
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.startswith(vim.api.nvim_buf_get_name(buf), preview.prefix) then
      bind_preview_maps(buf)
    end
  end
end

local function ensure_preview_maps_autocmd()
  if preview_maps_group then
    return
  end
  preview_maps_group = vim.api.nvim_create_augroup("JjPreviewHunkMaps", { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
    group = preview_maps_group,
    callback = function(ev)
      vim.schedule(function()
        bind_preview_maps(ev.buf)
      end)
    end,
  })
end

local function restore_preview_focus(prev_win)
  local target = prev_win
  if not (target and vim.api.nvim_win_is_valid(target)) or target == preview.host then
    target = preview.log_win
  end
  if target and vim.api.nvim_win_is_valid(target) then
    pcall(vim.api.nvim_set_current_win, target)
  end
end

local function focus_hunk_preview()
  local target = preview.tree_win or preview.host
  if target and vim.api.nvim_win_is_valid(target) then
    pcall(vim.api.nvim_set_current_win, target)
  end
end

local function render_preview_view(left, right, root)
  local host = preview.host
  if not (host and vim.api.nvim_win_is_valid(host)) then
    delete_temp(root)
    return false, "预览窗口已关闭"
  end

  teardown_view()
  preview.root = root

  local loaded, load_err = pcall(function()
    require("lazy").load({ plugins = { "hunk.nvim" } })
  end)
  if not loaded then
    preview.root = nil
    delete_temp(root)
    show_placeholder({ "", "  无法加载 hunk.nvim: " .. tostring(load_err) })
    return false, load_err
  end

  local ok_config, hunk_config = pcall(require, "hunk.config")
  if not ok_config then
    preview.root = nil
    delete_temp(root)
    show_placeholder({ "", "  无法加载 hunk.config: " .. tostring(hunk_config) })
    return false, hunk_config
  end
  local saved_hooks = hunk_config.hooks

  local function focus_tree_win(winid)
    if vim.api.nvim_win_is_valid(winid) then
      pcall(vim.api.nvim_set_current_win, winid)
    end
  end

  -- 预览只借用 hunk 的 DiffView；插件的 tree 自动收起逻辑属于 diffedit/tab 场景，
  -- 这里换成最小 hooks：树上移动光标时预览对应文件，并保证 q 回到 jj log。
  hunk_config.hooks = {
    on_tree_mount = function(context)
      preview.tree_buf = context.buf
      preview.tree_win = context.win
      local tree_handle = {
        buf = context.buf,
        focus = function()
          focus_tree_win(context.win)
        end,
        toggle = function()
          focus_tree_win(context.win)
        end,
      }
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(context.buf) then
          return
        end
        rebind_preview_buffers()
        local previewed_path
        vim.api.nvim_create_autocmd("CursorMoved", {
          buffer = context.buf,
          callback = function()
            local node = context.tree:get_node()
            if node and node.type == "file" and node.change and node.change.filepath ~= previewed_path then
              previewed_path = node.change.filepath
              context.opts.on_preview(node.change, { tree = tree_handle })
            end
          end,
        })
      end)
    end,
    on_diff_mount = function(context)
      vim.schedule(function()
        bind_preview_maps(context.buf)
      end)
    end,
  }

  ensure_preview_maps_autocmd()

  local prev_win = vim.api.nvim_get_current_win()
  preview._rendering = true
  pcall(vim.api.nvim_set_current_win, host)
  -- hunk.view 建窗口/buffer 时会反复触发这些事件上的 autocmd（lualine、netrw、用户配置等），
  -- 单次重建能从 ~30ms 降到 ~4ms；语法高亮在视图挂载后补加载。
  -- 不屏蔽 BufReadPost：hunk 内部 filetype detect 依赖它。
  local prev_eventignore = vim.o.eventignore
  if prev_eventignore == "all" then
    vim.o.eventignore = "all"
  else
    local ignored = { "FileType", "BufWinEnter", "BufEnter", "WinEnter" }
    if prev_eventignore ~= "" then
      table.insert(ignored, 1, prev_eventignore)
    end
    vim.o.eventignore = table.concat(ignored, ",")
  end
  local ok, viewed = pcall(function()
    return require("hunk").view(left, right)
  end)
  vim.o.eventignore = prev_eventignore
  hunk_config.hooks = saved_hooks
  preview._rendering = false

  if not ok or not viewed then
    preview.root = nil
    delete_temp(root)
    show_placeholder({ "", "  打开 hunk 视图失败: " .. tostring(viewed) })
    restore_preview_focus(prev_win)
    if preview.focus_after_render then
      preview.focus_after_render = false
      focus_hunk_preview()
    end
    return false, viewed
  end

  local tree_name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(host))
  local prefix = tree_name:match("^(hunk://view/[^/]+/)tree$")
  preview.prefix = prefix
  preview.wins = {}
  preview.tree_win = host
  if prefix then
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(host))) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.startswith(vim.api.nvim_buf_get_name(b), prefix) then
        table.insert(preview.wins, w)
      end
    end
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(b) and vim.startswith(vim.api.nvim_buf_get_name(b), prefix) then
        bind_preview_maps(b)
      end
    end
    -- 重建时 FileType 被跳过，挂载后异步补加载 syntax，保持代码着色
    vim.schedule(function()
      if preview.prefix ~= prefix then
        return
      end
      for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(b) and vim.startswith(vim.api.nvim_buf_get_name(b), prefix) then
          local ft = vim.bo[b].filetype
          if ft ~= "" and vim.bo[b].syntax == "" then
            vim.bo[b].syntax = ft
          end
        end
      end
    end)
  end

  resize_preview_columns()
  restore_preview_focus(prev_win)
  if preview.focus_after_render then
    preview.focus_after_render = false
    focus_hunk_preview()
  end
  return true
end

local sync_preview

sync_preview = function()
  local buf = preview.log_buf
  local win = preview.log_win
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  if not (preview.host and vim.api.nvim_win_is_valid(preview.host)) then
    shutdown_preview()
    return
  end
  if not (win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf) then
    win = find_win_with_buf(buf)
    preview.log_win = win
    if not win then
      return
    end
  end
  local ok_term, terminal = pcall(require, "jj.ui.terminal")
  if ok_term and terminal.state and terminal.state.buf and terminal.state.buf ~= buf then
    return
  end

  local rev = get_revset_for_cursor(buf, win)
  if not rev then
    if preview.wait_retries < 80 then
      preview.wait_retries = preview.wait_retries + 1
      local token = preview.seq
      vim.defer_fn(function()
        if token == preview.seq and preview.log_buf == buf then
          sync_preview()
        end
      end, 50)
    end
    return
  end
  preview.wait_retries = 0
  if rev == preview.requested_rev or rev == preview.displayed_rev then
    return
  end
  preview.requested_rev = rev
  preview.seq = preview.seq + 1
  local seq = preview.seq
  if preview.job then
    pcall(preview.job.kill, preview.job, 15)
    preview.job = nil
  end

  if not preview.prefix and preview.displayed_rev == nil then
    show_placeholder({ "", "  正在加载 revision " .. rev .. " 的 diff…" })
  end

  local root = vim.fn.tempname()
  vim.fn.mkdir(root, "p")
  local cmd = { "jj", "--no-pager", "diff", "--tool", CAPTURE_TOOL }
  vim.list_extend(cmd, capture_config_args())
  vim.list_extend(cmd, { "-r", rev })

  local job
  job = vim.system(cmd, { env = { JJ_HUNK_CAPTURE_ROOT = root }, text = true }, function(out)
    vim.schedule(function()
      if preview.job == job then
        preview.job = nil
      end
      if seq ~= preview.seq or not preview.log_buf then
        delete_temp(root)
        return
      end
      local host = preview.host
      if not (host and vim.api.nvim_win_is_valid(host)) then
        delete_temp(root)
        return
      end

      if out.code ~= 0 then
        local msg = vim.trim(out.stderr or "")
        if msg == "" then
          msg = "jj diff 退出码 " .. tostring(out.code)
        end
        delete_temp(root)
        teardown_view()
        show_placeholder({ "", "  无法显示 revision " .. rev .. " 的 diff: " .. msg })
        preview.displayed_rev = rev
        if preview.focus_after_render then
          preview.focus_after_render = false
          focus_hunk_preview()
        end
        return
      end

      local left, right = root .. "/left", root .. "/right"
      if dir_is_empty(left) and dir_is_empty(right) then
        delete_temp(root)
        teardown_view()
        show_placeholder({ "", "  revision " .. rev .. " 没有改动" })
        preview.displayed_rev = rev
        if preview.focus_after_render then
          preview.focus_after_render = false
          focus_hunk_preview()
        end
        return
      end

      render_preview_view(left, right, root)
      preview.displayed_rev = rev
    end)
  end)
  preview.job = job
end

local function hide_preview_log()
  local win = preview.log_win
  local buf = preview.log_buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return false
  end
  if not (win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf) then
    preview.log_win = nil
    return true
  end
  preview.log_width = vim.api.nvim_win_get_width(win)
  preview.log_origin = vim.w[win].jj_origin_win
  preview.log_cursor = vim.api.nvim_win_get_cursor(win)

  if vim.api.nvim_get_current_win() == win then
    local target = preview.host
    if not (target and vim.api.nvim_win_is_valid(target) and target ~= win) then
      target = nil
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win))) do
        if w ~= win and vim.api.nvim_win_is_valid(w) then
          target = w
          break
        end
      end
    end
    if target then
      pcall(vim.api.nvim_set_current_win, target)
    end
  end

  pcall(vim.api.nvim_set_option_value, "bufhidden", "hide", { buf = buf })
  pcall(vim.api.nvim_win_close, win, true)
  preview.log_win = nil
  return true
end

local function show_preview_log()
  local buf = preview.log_buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return false
  end
  local existing = find_win_with_buf(buf)
  if existing then
    preview.log_win = existing
    pcall(vim.api.nvim_set_current_win, existing)
    resize_preview_columns()
    return true
  end
  local anchor = preview.host
  if not (anchor and vim.api.nvim_win_is_valid(anchor)) then
    anchor = vim.api.nvim_get_current_win()
  end
  if not (anchor and vim.api.nvim_win_is_valid(anchor)) then
    return false
  end
  pcall(vim.api.nvim_set_current_win, anchor)
  vim.cmd("topleft vsplit")
  local win = vim.api.nvim_get_current_win()
  pcall(vim.api.nvim_win_set_buf, win, buf)
  pcall(vim.api.nvim_set_option_value, "bufhidden", "wipe", { buf = buf })
  vim.wo[win].winfixbuf = true
  vim.wo[win].winfixwidth = true
  vim.wo[win].winfixheight = false
  vim.wo[win].diff = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].foldcolumn = "0"
  local log_w = preview_columns()
  pcall(vim.api.nvim_win_resize, win, log_w, -1)
  if preview.log_origin ~= nil then
    vim.w[win].jj_origin_win = preview.log_origin
  end
  preview.log_win = win
  if preview.log_cursor then
    local line_count = vim.api.nvim_buf_line_count(buf)
    local pos = { math.max(1, math.min(preview.log_cursor[1], line_count)), preview.log_cursor[2] }
    pcall(vim.api.nvim_win_set_cursor, win, pos)
  end
  pcall(vim.api.nvim_set_current_win, win)
  resize_preview_columns()
  return true
end

local function toggle_preview_log()
  if not (preview.log_buf and vim.api.nvim_buf_is_valid(preview.log_buf)) then
    return
  end
  local win = preview.log_win
  local visible = win
    and vim.api.nvim_win_is_valid(win)
    and vim.api.nvim_win_get_buf(win) == preview.log_buf
  if visible then
    local log_tab = vim.api.nvim_win_get_tabpage(win)
    if log_tab ~= vim.api.nvim_get_current_tabpage() then
      pcall(vim.api.nvim_set_current_tabpage, log_tab)
      pcall(vim.api.nvim_set_current_win, win)
      return
    end
    hide_preview_log()
  else
    show_preview_log()
  end
end

local function attach_preview(buf, host_candidate)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  if preview.log_buf then
    collapse_preview()
  end

  local log_win = find_win_with_buf(buf) or vim.api.nvim_get_current_win()
  preview.log_buf = buf
  preview.log_win = log_win
  preview.wins = {}
  preview.prefix = nil
  preview.displayed_rev = nil
  preview.requested_rev = nil
  preview.wait_retries = 0
  preview.focus_after_render = false
  preview.log_cursor = nil

  local host = preview.host
  if not (host and vim.api.nvim_win_is_valid(host) and host ~= log_win) then
    host = nil
    if host_candidate and vim.api.nvim_win_is_valid(host_candidate) and host_candidate ~= log_win then
      host = host_candidate
    end
    if not host then
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(log_win))) do
        if w ~= log_win and vim.api.nvim_win_is_valid(w) then
          host = w
          break
        end
      end
    end
    if not host then
      preview.log_buf = nil
      preview.log_win = nil
      return
    end
    preview.host = host
    preview.original_buf = vim.api.nvim_win_get_buf(host)
  end

  preview.host = host
  vim.w[host].jj_preview_host = true
  -- host 即将被 hunk 拆成 tree/left/right，不能提前 fix 宽度，否则新增分栏会挤掉左侧 log
  pcall(vim.api.nvim_set_option_value, "winfixwidth", false, { win = host })
  show_placeholder({ "", "  正在加载 diff…" })

  local group = vim.api.nvim_create_augroup("JjPreviewLog", { clear = true })
  preview.autocmds = {}
  table.insert(preview.autocmds, vim.api.nvim_create_autocmd("CursorMoved", {
    group = group,
    buffer = buf,
    callback = function()
      preview.wait_retries = 0
      sync_preview()
    end,
  }))
  table.insert(preview.autocmds, vim.api.nvim_create_autocmd({ "BufWipeout", "BufDelete" }, {
    group = group,
    buffer = buf,
    once = true,
    callback = function()
      if preview.log_buf == buf then
        shutdown_preview()
      end
    end,
  }))

  vim.keymap.set("n", "<CR>", function()
    local win = preview.log_win
    if not (win and vim.api.nvim_win_is_valid(win)) then
      return
    end
    local rev = get_revset_for_cursor(buf, win)
    if rev and preview.displayed_rev ~= rev then
      preview.focus_after_render = true
      preview.wait_retries = 0
      sync_preview()
    else
      focus_hunk_preview()
    end
  end, {
    buffer = buf,
    nowait = true,
    silent = true,
    desc = "聚焦右侧 hunk diff 预览",
  })
  sync_preview()
end

local function is_log_command(cmd)
  if type(cmd) == "string" then
    return cmd == "jj log" or cmd:match("^jj%s+log[%s]") ~= nil
  end
  return type(cmd) == "table" and cmd[1] == "jj" and cmd[2] == "log"
end

local function install_terminal_hook()
  if terminal_hook_installed then
    return
  end
  terminal_hook_installed = true

  local terminal = require("jj.ui.terminal")
  local original_run = terminal.run
  terminal.run = function(cmd, keymaps)
    local log_cmd = is_log_command(cmd)
    local prev_win
    local old_log_win
    if log_cmd then
      prev_win = vim.api.nvim_get_current_win()
      if preview.log_buf then
        old_log_win = preview.log_win
        local origin
        if old_log_win and vim.api.nvim_win_is_valid(old_log_win) then
          origin = vim.w[old_log_win].jj_origin_win
        end
        collapse_preview()
        local host = preview.host
        if host and vim.api.nvim_win_is_valid(host) then
          prev_win = host
          if origin ~= nil then
            vim.w[host].jj_origin_win = origin
          end
          pcall(vim.api.nvim_set_current_win, host)
        end
      end
    elseif preview.log_buf then
      local host = preview.host
      shutdown_preview()
      if host and vim.api.nvim_win_is_valid(host) then
        pcall(vim.api.nvim_set_current_win, host)
      end
    end

    local buf = original_run(cmd, keymaps)
    if log_cmd then
      local log_win = find_win_with_buf(buf) or vim.api.nvim_get_current_win()
      if log_win and vim.api.nvim_win_is_valid(log_win) then
        if old_log_win and old_log_win ~= log_win and vim.api.nvim_win_is_valid(old_log_win) then
          pcall(vim.api.nvim_win_close, old_log_win, true)
        end
        pcall(vim.api.nvim_set_current_win, log_win)
        vim.cmd("wincmd H")
        vim.wo[log_win].winfixwidth = true
      end
      attach_preview(buf, prev_win)
    end
    return buf
  end
end

local function register_diff_backend()
  local utils = require("jj.utils")
  local diff = require("jj.diff")

  diff.register_backend("hunk", {
    show_revision = function(opts)
      local args = { "-r", opts.rev }
      if opts.path then
        vim.list_extend(args, { "--", opts.path })
      end
      show_hunk_view(args, opts.rev)
    end,
    diff_revisions = function(opts)
      local args = { "--from", opts.left, "--to", opts.right }
      if opts.path then
        vim.list_extend(args, { "--", opts.path })
      end
      show_hunk_view(args, opts.left .. ".." .. opts.right)
    end,
    diff_current = function(opts)
      local args = { "--from", opts.rev or "@-", "--to", "@" }
      local path = opts.path
      if path == nil then
        local name = vim.api.nvim_buf_get_name(0)
        if name ~= "" and not name:match("^%a[%w+.-]*://") then
          path = name
        end
      end
      if path and path ~= "" then
        vim.list_extend(args, { "--", path })
      end
      show_hunk_view(args, (opts.rev or "@-") .. "..@")
    end,
    diff_history_revisions = function()
      utils.notify("hunk backend 不支持 history diff，请用 <S-d>", vim.log.levels.WARN)
    end,
  })
end

local function diffedit()
  local terminal = require("jj.ui.terminal")
  terminal.run_floating({ "jj", "--no-pager", "diffedit" }, nil, {
    title = " JJ · diffedit ",
    interactive = true,
    on_exit = function(code)
      if code == 0 then
        vim.schedule(function()
          if terminal.is_log_buffer_open() then
            require("jj.cmd").log()
          end
        end)
      end
    end,
  })
end

local function toggle_jj_panel_global()
  if preview.log_buf and vim.api.nvim_buf_is_valid(preview.log_buf) then
    toggle_preview_log()
  else
    require("jj.cmd").log()
  end
end

return {
  "NicolasGB/jj.nvim",
  version = "*",
  config = function()
    -- backend 必须在 setup 之前注册（jj.nvim docs 的要求）
    register_diff_backend()
    require("jj").setup({
      diff = { backend = "hunk" },
      terminal = { window = { type = "vsplit" } },
      cmd = {
        keymaps = {
          log = {
            -- 切工作副本从 <CR> 移到 e；<CR> 在 log buffer 内绑成聚焦右侧 hunk diff
            diff = "<S-d>",
            edit = "e",
          },
        },
      },
    })
    install_terminal_hook()

    vim.api.nvim_create_user_command("Jdiffedit", diffedit, {
      desc = "jj diffedit：在 hunk.nvim 里挑选保留/丢弃的改动",
    })

    vim.keymap.set("n", "<leader>j", toggle_jj_panel_global, { desc = "开关 jj.nvim 面板" })
    vim.keymap.set("n", "<leader>Jl", function()
      require("jj.cmd").log()
    end, { desc = "jj log" })
    vim.keymap.set("n", "<leader>Js", function()
      require("jj.cmd").status()
    end, { desc = "jj status" })
    vim.keymap.set("n", "<leader>Jc", function()
      require("jj.diff").diff_current({})
    end, { desc = "jj 当前文件 diff" })
    vim.keymap.set("n", "<leader>Jd", "<cmd>Jdiffedit<cr>", {
      desc = "jj diffedit（hunk 选块）",
    })
  end,
}
