-- jjui 只负责在 log 里挑 revision，diff / edit / split 都交给 jj 的
-- diff-editor（见 ~/.config/jj/config.toml 的 ui.diff-formatter 与 ui.diff-editor，
-- 两者都指向 hunk.nvim）。
--
-- 内置的 revisions.diff（d）只在 jjui 面板里渲染 diff，这里改成
-- `jj diff -r <change>`：jj_interactive 会把终端让给子进程，jj 看到 stdout 是终端后
-- 启动 hunk.view，退出后回到 jjui。
-- shift+e（jj diffedit -r）和 s（jj split -r）已经走 ui.diff-editor，
-- 会直接打开 hunk.edit，无需覆盖。

function setup(config)
  config.action("hunk-diff", function()
    local change_id = context.change_id()
    if not change_id then
      flash({ text = "没有选中 revision", error = true })
      return
    end
    jj_interactive("diff", "-r", change_id)
  end, {
    key = "d",
    scope = "revisions",
    desc = "hunk diff",
  })
end
