
-- Env.Lua

local Env = {}

-- confirm tmux is installed
function Env.is_tmux_installed()
    return vim.fn.executable( "tmux" ) == 1
end

-- check if session is in tmux
function Env.is_tmux_running()
    return vim.env.TMUX ~= nil
end

-- check if session is in a herdr pane with the cli available
function Env.is_herdr_running()
    return vim.env.HERDR_ENV == "1"
        and vim.env.HERDR_PANE_ID ~= nil
        and vim.env.HERDR_WORKSPACE_ID ~= nil
        and vim.fn.executable("herdr") == 1
end

return Env

