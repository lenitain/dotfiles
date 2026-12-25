-- 单实例包装器的共享实现：结束同名的旧进程，再 exec 新进程。
-- slurp-wrapper 用这个实现。
local lib = require("lib")

local M = {}

function M.run(program)
    local name = program:match("([^/]+)$") or program
    for _, pid in ipairs(lib.pids_by_comm(name)) do
        lib.stop_process(pid)
    end

    local argv = { program }
    for i = 1, #arg do argv[#argv + 1] = arg[i] end
    lib.exec(argv)
end

return M
