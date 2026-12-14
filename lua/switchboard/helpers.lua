-- Helpers.Lua

local Helpers = {}

--
-- search for directory override config in project directory
function Helpers.search_project_defined_override_config(notify_missing_config, config_name)
    local lCwd = vim.fn.getcwd()
    local lPathsToSearch = { "/.nvim", "/nvim", "" }

    for _, lPath in ipairs(lPathsToSearch) do
        local lFullPath = lCwd .. lPath .. "/" .. config_name

        if vim.fn.filereadable(lFullPath) == 1 then
            -- the file is Lua from whatever repository nvim was opened in, so it goes through :trust first
            local lContents = vim.secure.read(lFullPath)
            if not lContents then
                vim.notify("Switchboard config file at " .. lFullPath .. " is not trusted, skipping it", vim.log.levels.WARN)
                return nil
            end

            vim.notify("Found Switchboard config file at " .. lFullPath, vim.log.levels.INFO)
            local lSuccess, lResult = pcall(function()
                return assert(load(lContents, "@" .. lFullPath))()
            end)

            if lSuccess then
                return lResult
            else
                vim.notify("Failed loading Switchboard config file: " .. lResult, vim.log.levels.ERROR)
            end
        end
    end

    local lPathsSearched = vim.tbl_map(function(aPath)
        return lCwd .. aPath .. "/" .. config_name
    end, lPathsToSearch)

    if notify_missing_config then
        vim.notify(
            "Switchboard: no config file found. Paths searched:  "
                .. table.concat(lPathsSearched, "\n"),
            vim.log.levels.INFO
        )
    end
    return nil
end

--
-- get matched directory override config if it exists
function Helpers.get_matched_directory_override(aConfig)
    local lFilename = vim.api.nvim_buf_get_name(0)
    local lHomeDir = os.getenv("HOME")

    for _, lConfig in ipairs(aConfig.project_override_config) do
        local lConfigDir = lConfig.project_base_dir

        if type(lConfigDir) == "string" and lConfigDir ~= "" then
            if lConfigDir:sub(1, 1) == "~" then
                lConfigDir = lHomeDir .. lConfigDir:sub(2)
            end

            -- compare whole path components, so ~/proj does not claim ~/project2
            lConfigDir = lConfigDir:gsub("/+$", "") .. "/"
            if lFilename:sub(1, #lConfigDir) == lConfigDir then
                return lConfig
            end
        end
    end

    return nil
end

--
-- get the file extension
function Helpers.get_file_extension()
    local lFilename = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
    local lExtension = lFilename:match("^.*(%..+)$")

    return lExtension and lExtension:sub(2) or "No Extension"
end

--
-- get commands table for a file extension
function Helpers.get_commands_for_extension(aExtension, aConfig)
    for _, lConfig in ipairs(aConfig.build_run_config) do
        if vim.tbl_contains(lConfig.extension, aExtension) then
            return lConfig.commands
        end
    end

    return nil
end

--
-- id of the tmux window with the given name, since a name with a dot cannot be used as a target
function Helpers.tmux_window_id(aWindowName)
    for _, lLine in ipairs(vim.fn.systemlist("tmux list-windows -F '#{window_id} #{window_name}'")) do
        local lId, lName = lLine:match("^(@%d+) (.*)$")
        if lName == aWindowName then
            return lId
        end
    end

    return nil
end

--
-- change directory if not same as project
function Helpers.change_dir(aPane)
    local lProjectDir = vim.fn.trim(vim.fn.system("git rev-parse --show-toplevel 2>/dev/null || pwd"))
    local lWindowDir = vim.fn.trim(vim.fn.system("tmux display -p -t " .. vim.fn.shellescape(aPane) .. " '#{pane_current_path}'"))

    if lWindowDir == lProjectDir or lWindowDir == ("/private" .. lProjectDir) then
        return ""
    end

    return "cd " .. vim.fn.shellescape(lProjectDir) .. "; "
end

return Helpers
