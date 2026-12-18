-- 工作区级动作共用的查询与聚焦流程。
--
-- Umbriel 的尺寸动作（window-set-primary-extent、
-- window-toggle-maximize-to-edges）和 column-toggle-tab-bar 都只作用于
-- 聚焦列或聚焦的 tab group。要对整个工作区生效，只能逐个聚焦、执行动作、
-- 最后把焦点还回去。这里集中放这部分查询和焦点操作。

local lib = require("lib")

local M = {}

-- 把 lib 的请求错误转成 "<cmd> 请求失败: <原因>"。
function M.query(cmd)
    local payload, err = lib.umbriel_query(cmd)
    if not payload then return nil, cmd .. " 请求失败: " .. tostring(err) end
    return payload
end

-- 执行一个动作；成功返回 true，失败返回 nil 和原因。
function M.action(name, fields)
    local payload, err = lib.umbriel_action(name, fields)
    if not payload then return nil, err end
    return true
end

function M.focus(id)
    return M.action("window-focus", '"window":"' .. id .. '"')
end

-- 当前聚焦工作区的对象。
function M.focused_workspace()
    local payload, err = M.query("workspaces")
    if not payload then return nil, err end
    for _, workspace in ipairs(lib.json_objects(payload)) do
        if lib.field(workspace, "focused") == "true" then return workspace end
    end
    return nil, "找不到聚焦工作区"
end

-- 工作区里的平铺窗口，不含浮窗和置顶窗口。
function M.tiled_windows(workspace_id)
    local payload, err = M.query("windows")
    if not payload then return nil, err end
    local windows = {}
    for _, window in ipairs(lib.json_objects(payload)) do
        if lib.field(window, "workspace") == workspace_id
            and lib.field(window, "floating") == "false"
            and lib.field(window, "pinned") == "false" then
            windows[#windows + 1] = window
        end
    end
    return windows
end

-- 把滚动布局工作区的平铺窗口按列分组，按列号升序返回
-- { { index = 列号, windows = { ... } }, ... }。
function M.columns(windows)
    local by_column = {}
    for _, window in ipairs(windows) do
        local column = tonumber(lib.field(window, "column"))
        if column and column >= 0 then
            by_column[column] = by_column[column] or {}
            table.insert(by_column[column], window)
        end
    end
    local ordered = {}
    for column in pairs(by_column) do table.insert(ordered, column) end
    table.sort(ordered)
    local columns = {}
    for _, column in ipairs(ordered) do
        columns[#columns + 1] = { index = column, windows = by_column[column] }
    end
    return columns
end

-- 操作一列时的代表窗口。隐藏的 tab 不能当代表：聚焦它会把 tab group 切到那一页。
function M.column_target(windows)
    for _, window in ipairs(windows) do
        if lib.field(window, "tab_hidden") == "false" then return window end
    end
    return nil
end

-- 聚焦窗口的 id；没有聚焦窗口时返回 nil。
function M.focused_window_id()
    local payload = lib.umbriel_query("focused-window")
    return payload and lib.field(payload, "id") or nil
end

-- 执行 body 后把焦点还给原来的窗口。没有聚焦窗口时不还。
-- 成功返回 true；还焦点失败返回 nil 和原因。
function M.with_restored_focus(body)
    local restore = M.focused_window_id()
    body()
    if not restore then return true end
    return M.focus(restore)
end

return M
