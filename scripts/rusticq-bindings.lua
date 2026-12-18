-- RusticQ's small native Hyprland Lua adapter. It does not load Omarchy.
local existing = rawget(_G, "o")
local o = {}
function o.bind(keys, description, action, options)
    local opts = options or {}
    opts.description = description
    hl.bind(keys, type(action) == "string" and hl.dsp.exec_cmd(action) or action, opts)
end

local function onMonitor(action)
    return function()
        local monitor = hl.get_active_monitor()
        if monitor then action(monitor) end
    end
end
o.workspaces = {}
function o.workspaces.focus(slot)
    if existing and existing.workspaces then return existing.workspaces.focus(slot) end
    return onMonitor(function(monitor)
        hl.dispatch(hl.dsp.focus({ workspace = tostring((monitor.id or 0) * 10 + slot) }))
    end)
end
function o.workspaces.move_window(slot, follow)
    if existing and existing.workspaces then return existing.workspaces.move_window(slot, follow) end
    return onMonitor(function(monitor)
        hl.dispatch(hl.dsp.window.move({ workspace = tostring((monitor.id or 0) * 10 + slot), follow = follow ~= false }))
    end)
end
function o.workspaces.move_to_monitor(direction)
    return function()
        if hl.get_monitor(direction) then hl.dispatch(hl.dsp.workspace.move({ monitor = direction })) end
    end
end
function o.workspaces.move_window_to_monitor(direction)
    return function()
        if hl.get_monitor(direction) then hl.dispatch(hl.dsp.window.move({ monitor = direction })) end
    end
end
