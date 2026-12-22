-- 悬停行：前景色保持文件类型色，底色统一为 green #a7c080 20% 叠 bg0 #2d353b
-- = #455149，与 fzf、fuzzel、jjui 的选中行保持一致（不再按条目颜色分别混合）。
local hover_bg = "#455149"

local entity_style = Entity.style
function Entity:style()
	local s = entity_style(self)
	if not self._file.is_hovered then
		return s
	end

	return s:bg(hover_bg)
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
