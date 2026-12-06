-- herdr_actions.lua

local Helpers = require("switchboard.helpers")
local TermActions = require("switchboard.term_actions")

local HerdrActions = {}

local split_directions = {
    v = "down",
    h = "right",
}

--
-- run a herdr cli command and return the decoded result, or nil on failure
local function herdr(aArgs)
    local lResult = vim.system(vim.list_extend({ "herdr" }, aArgs), { text = true }):wait()

    if lResult.code ~= 0 then
        vim.notify("Switchboard: herdr " .. aArgs[1] .. " " .. aArgs[2] .. " failed", vim.log.levels.ERROR)
        return nil
    end

    local lOk, lDecoded = pcall(vim.json.decode, lResult.stdout, { luanil = { object = true, array = true } })
    return lOk and type(lDecoded) == "table" and lDecoded.result or {}
end

local function get_project_dir()
    return vim.fn.trim(vim.fn.system("git rev-parse --show-toplevel 2>/dev/null || pwd"))
end

--
-- a pane is idle when its shell owns the foreground, i.e. nothing is running in it
local function is_pane_idle(aPaneId)
    local lResult = herdr({ "pane", "process-info", "--pane", aPaneId })
    local lInfo = lResult and lResult.process_info

    return lInfo ~= nil
        and lInfo.shell_pid ~= nil
        and lInfo.foreground_process_group_id == lInfo.shell_pid
end

--
-- prefix a command with a cd when the pane sits outside the project
local function with_project_dir(aPaneId, aCmd)
    local lProjectDir = get_project_dir()
    local lResult = herdr({ "pane", "get", aPaneId })
    local lPane = lResult and lResult.pane or {}
    local lPaneDir = lPane.foreground_cwd or lPane.cwd

    if lPaneDir == lProjectDir or lPaneDir == ("/private" .. lProjectDir) then
        return aCmd
    end

    return "cd " .. vim.fn.shellescape(lProjectDir) .. " && " .. aCmd
end

local function run_in_pane(aPaneId, aCmd)
    herdr({ "pane", "run", aPaneId, aCmd })
end

--
-- split a pane and return the new pane's id
local function split_pane(aPaneId, aDirection, aPercent)
    -- herdr's ratio is the share kept by the original pane, clamped to 0.1-0.9
    local lRatio = math.min(math.max(1 - aPercent / 100, 0.1), 0.9)

    local lResult = herdr({
        "pane", "split", "--pane", aPaneId,
        "--direction", aDirection,
        "--ratio", string.format("%.2f", lRatio),
        "--cwd", get_project_dir(),
        "--no-focus",
    })

    return lResult and lResult.pane and lResult.pane.pane_id
end

--
-- find a tab by label in the current workspace
local function find_tab(aLabel)
    local lResult = herdr({ "tab", "list", "--workspace", vim.env.HERDR_WORKSPACE_ID })

    for _, lTab in ipairs(lResult and lResult.tabs or {}) do
        if lTab.label == aLabel then
            return lTab.tab_id
        end
    end

    return nil
end

--
-- first idle pane in a tab, or the first pane when all are busy
local function pick_tab_pane(aTabId)
    local lResult = herdr({ "pane", "list", "--workspace", vim.env.HERDR_WORKSPACE_ID })
    local lFirstPane

    for _, lPane in ipairs(lResult and lResult.panes or {}) do
        if lPane.tab_id == aTabId then
            if is_pane_idle(lPane.pane_id) then
                return lPane.pane_id, true
            end
            lFirstPane = lFirstPane or lPane.pane_id
        end
    end

    return lFirstPane, false
end

--
-- run command in a new or existing herdr tab
function HerdrActions.new_window(aCmd, aWindowName, aErrorName)
    if not aCmd then
        local lExtension = Helpers.get_file_extension()
        vim.notify(aErrorName .. " command not found for ." .. lExtension, vim.log.levels.ERROR)
        return 1
    end

    local lTabId = find_tab(aWindowName)

    if lTabId then
        local lPaneId, lIdle = pick_tab_pane(lTabId)
        if lPaneId and lIdle then
            run_in_pane(lPaneId, with_project_dir(lPaneId, aCmd))
        elseif lPaneId then
            -- every pane in the tab is busy, so add one rather than typing into a running program
            local lNewPane = split_pane(lPaneId, "down", 50)
            if lNewPane then
                run_in_pane(lNewPane, aCmd)
            end
        end
        herdr({ "tab", "focus", lTabId })
        return
    end

    local lResult = herdr({
        "tab", "create",
        "--workspace", vim.env.HERDR_WORKSPACE_ID,
        "--cwd", get_project_dir(),
        "--label", aWindowName,
        "--focus",
    })

    if lResult and lResult.root_pane then
        run_in_pane(lResult.root_pane.pane_id, aCmd)
    end
end

--
-- herdr has no popup for arbitrary commands, so use the neovim float
function HerdrActions.overlay(aCmd, aSleepDuration, aWidth, aHeight, aErrorName)
    return TermActions.overlay(aCmd, aSleepDuration, aWidth, aHeight, aErrorName)
end

--
-- run command in an adjacent idle pane, or a new split beside neovim
function HerdrActions.split_window(aCmd, aSide, aWidth, aHeight, aNewPane, aErrorName)
    if not aCmd then
        local lExtension = Helpers.get_file_extension()
        vim.notify(aErrorName .. " command not found for ." .. lExtension, vim.log.levels.ERROR)
        return 1
    end

    local lCurrentPane = vim.env.HERDR_PANE_ID
    local lDirection = split_directions[aSide]
    local lPercent = aSide == "v" and aHeight or aWidth

    if not aNewPane then
        local lResult = herdr({ "pane", "neighbor", "--direction", lDirection, "--pane", lCurrentPane })
        local lNeighbour = lResult and lResult.neighbor and lResult.neighbor.neighbor_pane_id

        if lNeighbour and is_pane_idle(lNeighbour) then
            run_in_pane(lNeighbour, with_project_dir(lNeighbour, aCmd))
            return
        end
    end

    local lNewPane = split_pane(lCurrentPane, lDirection, lPercent)
    if lNewPane then
        run_in_pane(lNewPane, aCmd)
    end
end

return HerdrActions
