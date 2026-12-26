-- 录屏按钮：镜像 ~/.config/umbriel/scripts/record state 的输出。
-- 状态：IDLE / BUSY / REC；BUSY 包括启动（框选、等待录制器）和停止收尾。

local script = noctalia.expandPath("~/.config/umbriel/scripts/record")
local stateCommand = script .. " state"
local toggleCommand = script .. " toggle"

local currentState = nil
local checkPending = false

-- 不显示文字：各状态只用图标和颜色区分，宽度不变，避免 bar 内左右位移。
-- BUSY 是过渡态（框选、启动、停止收尾），沿用当前显示，不引入第三种颜色。
local function applyState(state)
    if state == "BUSY" then
        if currentState == "REC" then
            state = "REC"
        else
            state = "IDLE"
        end
    end
    if state == currentState then
        return
    end
    currentState = state
    if state == "REC" then
        barWidget.setGlyph("video-filled")
        barWidget.setGlyphColor("error")
        barWidget.setColor("error")
        barWidget.setTooltip("正在录屏，点击停止")
    else
        barWidget.setGlyph("video")
        barWidget.setGlyphColor("on_surface")
        barWidget.setColor("on_surface")
        barWidget.setTooltip("点击开始录屏")
    end
end

local function refresh()
    if checkPending then
        return
    end
    checkPending = true
    local launched = noctalia.runAsync(stateCommand, function(result)
        checkPending = false
        local state = "IDLE"
        if result.exitCode == 0 then
            local out = (result.stdout or ""):match("^%s*(.-)%s*$")
            if out == "REC" or out == "BUSY" then
                state = out
            end
        end
        applyState(state)
    end)
    if not launched then
        checkPending = false
        applyState("IDLE")
    end
end

noctalia.setUpdateInterval(1000)

function update()
    refresh()
end

-- 状态变化交给下一轮轮询，点击本身不改视觉。
function onClick()
    noctalia.runAsync(toggleCommand)
end
