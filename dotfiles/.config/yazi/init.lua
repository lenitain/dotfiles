-- 悬停行：前景色保持文件类型色，底色改为该前景色以 20% 叠在 #2d353b 上的
-- 混合色（用 color-blend <前景> #2d353b 预先算好），取代原来的反色高亮。
local hover_bg = {
	cyan    = "#3e514c", -- #83c092
	yellow  = "#505049", -- #dbbc7f
	magenta = "#4f4954", -- #d699b6
	green   = "#455149", -- #a7c080
	gray    = "#4e5251", -- #d3c6aa
	blue    = "#3d5053", -- #7fbbb3
	reset   = "#4e5251", -- 终端默认前景 #d3c6aa
}

local entity_style = Entity.style
function Entity:style()
	local s = entity_style(self)
	if not self._file.is_hovered then
		return s
	end

	local fg = s:raw().fg
	local bg = hover_bg[type(fg) == "string" and fg:lower() or "reset"]
	return bg and s:bg(bg) or s
end

-- 状态栏右侧去掉百分比：默认 RIGHT 侧 id=5 的 percent 组件
Status:children_remove(5, Status.RIGHT)

-- 状态栏左侧用完整路径替换默认只显示文件名的组件（id=3 的 name）
Status:children_remove(3, Status.LEFT)

-- 路径里的目录部分用文件夹的蓝色（th.mgr.cwd），文件名保持默认色
Status:children_add(function()
	local h = cx.active.current.hovered
	if not h then
		return ""
	end

	local path = ya.readable_path(tostring(h.url))
	local dir, name = path:match("^(.*/)([^/]*)$")
	if not dir then
		dir, name = path, ""
	end

	local base = ui.Style():fg("reset"):bg("reset")
	return ui.Line {
		ui.Span(" " .. dir):style(base:patch(th.mgr.cwd)),
		ui.Span(ui.printable(name)):style(base),
	}
end, 2000, Status.LEFT)

-- 大小从左侧（id=2）挪到右侧，落在权限和行数之间
Status:children_remove(2, Status.LEFT)

Status:children_add(function(self)
	local h = cx.active.current.hovered
	if not h then
		return ""
	end

	local style = self:style()
	return ui.Line {
		ui.Span(th.status.sep_right.open):fg(style.alt:bg()):bg(App.bg()),
		ui.Span(" " .. ya.readable_size(h.cha.len) .. " "):style(style.alt),
	}
end, 2000, Status.RIGHT)
