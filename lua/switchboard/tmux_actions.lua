-- tmux_actions.lua

local Helpers = require("switchboard.helpers")

local TmuxActions = {}

local shell_commands = { "zsh", "bash", "sh", "fish", "dash", "ksh", "csh", "tcsh" }

--
-- fallback shell to drop into once a command finishes
local function login_shell()
    return vim.env.SHELL or "sh"
end

--
-- check if a pane is idle (running a shell, not a program)
local function is_pane_idle(aPaneId)
    local lCurrentCommand =
        vim.fn.trim(vim.fn.system("tmux display -p -t " .. aPaneId .. " '#{pane_current_command}'"))
    for _, shell in ipairs(shell_commands) do
        if lCurrentCommand == shell then
            return true
        end
    end
    return false
end

--
-- run command in a new or existing tmux window
function TmuxActions.new_window(aCmd, aWindowName, aErrorName)
    if not aCmd then
        local lExtension = Helpers.get_file_extension()
        vim.notify(aErrorName .. " command not found for ." .. lExtension, vim.log.levels.ERROR)
        return 1
    end

    local lWindowId = Helpers.tmux_window_id(aWindowName)
    if lWindowId then
        aCmd = Helpers.change_dir(lWindowId) .. aCmd
        vim.fn.system("tmux selectw -t " .. vim.fn.shellescape(lWindowId) .. " \\; send-keys " .. vim.fn.shellescape(aCmd) .. " C-m")
    else
        local lProjectDir = vim.fn.trim(vim.fn.system("git rev-parse --show-toplevel 2>/dev/null || pwd"))
        vim.fn.system("tmux neww -c " .. vim.fn.shellescape(lProjectDir) .. " -n " .. vim.fn.shellescape(aWindowName) .. " " .. vim.fn.shellescape(aCmd .. "; " .. login_shell()))
    end
end

--
-- run command in an overlay popup
function TmuxActions.overlay(aCmd, aSleepDuration, aWidth, aHeight, aErrorName)
    if not aCmd then
        local lExtension = Helpers.get_file_extension()
        vim.notify(aErrorName .. " command not found for ." .. lExtension, vim.log.levels.ERROR)
        return 1
    end

    local lProjectDir = vim.fn.trim(vim.fn.system("git rev-parse --show-toplevel 2>/dev/null || pwd"))

    local lSuffix
    if aSleepDuration < 0 then
        lSuffix = "; read"
    else
        lSuffix = "; sleep " .. aSleepDuration
    end

    vim.fn.system(
        "tmux display-popup -E"
            .. " -d " .. vim.fn.shellescape(lProjectDir)
            .. " -w " .. aWidth .. "%"
            .. " -h " .. aHeight .. "%"
            .. " " .. vim.fn.shellescape(aCmd .. lSuffix)
    )
end

local direction_flags = {
    v = "-D",
    h = "-R",
}

-- select-pane wraps around the window, so check the edge before moving
local edge_formats = {
    v = "#{pane_at_bottom}",
    h = "#{pane_at_right}",
}

--
-- pane directly below or to the right of the given pane, if any
local function find_neighbour(aPaneId, aSide)
    local lTarget = vim.fn.shellescape(aPaneId)
    local lAtEdge = vim.fn.trim(vim.fn.system("tmux display -p -t " .. lTarget .. " '" .. edge_formats[aSide] .. "'"))
    if lAtEdge == "1" then
        return nil
    end

    vim.fn.system("tmux selectp -t " .. lTarget .. " " .. direction_flags[aSide])
    local lNeighbour = vim.fn.trim(vim.fn.system("tmux display -p '#{pane_id}'"))
    vim.fn.system("tmux selectp -t " .. lTarget)

    return lNeighbour ~= aPaneId and lNeighbour or nil
end

--
-- run command in same window on a new or existing pane
function TmuxActions.split_window(aCmd, aSide, aWidth, aHeight, aNewPane, aErrorName)
    if not aCmd then
        local lExtension = Helpers.get_file_extension()
        vim.notify(aErrorName .. " command not found for ." .. lExtension, vim.log.levels.ERROR)
        return 1
    end

    local lLengthPercentage = {
        v = aHeight,
        h = aWidth,
    }

    local lCurrentPane = vim.fn.trim(vim.fn.system("tmux display -p '#{pane_id}'"))
    local lNeighbour = not aNewPane and find_neighbour(lCurrentPane, aSide)

    if lNeighbour and is_pane_idle(lNeighbour) then
        aCmd = Helpers.change_dir(lNeighbour) .. aCmd
        vim.fn.system("tmux send -t " .. vim.fn.shellescape(lNeighbour) .. " " .. vim.fn.shellescape(aCmd) .. " C-m")
    else
        -- no usable neighbour, or the user wants a fresh pane every time
        local lParameters = aSide .. " -l " .. lLengthPercentage[aSide] .. "%"
        vim.fn.system(
            "tmux splitw -" .. lParameters
                .. " -t " .. vim.fn.shellescape(lCurrentPane)
                .. " " .. vim.fn.shellescape(aCmd .. "; " .. login_shell())
        )
    end

    -- return to nvim pane
    vim.fn.system("tmux selectp -t " .. vim.fn.shellescape(lCurrentPane))
end

return TmuxActions
