-- Steam Deck additions to the shared Hyprland config.
-- Deployed as ~/.config/hypr/host.lua by ./home.nix and loaded by the shared
-- entry point after its own binds and autostart. The commands used here are
-- put on PATH by ./home.nix; PRIMARY_MONITOR (the built-in panel) is a global
-- set by the entry point.

local mainMod = "SUPER"

hl.on("hyprland.start", function()
    -- On-screen keyboard, hidden until toggled from the waybar button.
    hl.exec_cmd("kernix-osk --hidden")
    -- Back-button bindings (./bindings).
    hl.exec_cmd("kernix-deck-back-buttons")
    -- Steam in the background, so both controllers get its Desktop Layout
    -- (mouse, clicks) from the start of the session.
    hl.exec_cmd("kernix-steam-desktop -silent")
end)

-- On-screen keyboard from a key, so a Steam Input layout can trigger it
-- (Steam can press keys but not run commands).
hl.bind(mainMod .. " + F12", hl.dsp.exec_cmd("kernix-osk-toggle"))

-- Back to Steam (game) mode. The shared config binds Super+G only on hosts
-- with couch mode, so this is the sole bind here.
hl.bind(mainMod .. " + G", hl.dsp.exec_cmd("kernix-steam-mode"))

-- External display (TV, dock): use it alone and switch the built-in panel
-- off, as game mode does. The panel comes back when the display is unplugged.
local function external_connected()
    for _, m in ipairs(hl.get_monitors()) do
        -- FALLBACK and HEADLESS-* are Hyprland's stand-ins when no real
        -- display is active.
        if m.name ~= PRIMARY_MONITOR and m.name ~= "FALLBACK" and not m.name:find("^HEADLESS") then
            return true
        end
    end
    return false
end

-- External displays are viewed from a distance: 4K and larger get 1.5x
-- scale, so the desktop is laid out like 1440p. Applied once per display name.
local scaled = {}

local function scale_externals()
    for _, m in ipairs(hl.get_monitors()) do
        local external = m.name ~= PRIMARY_MONITOR and m.name ~= "FALLBACK" and not m.name:find("^HEADLESS")
        if external and not scaled[m.name] then
            scaled[m.name] = true
            if m.height >= 2160 then
                hl.monitor({ output = m.name, scale = 1.5 })
            end
        end
    end
end

-- The shared entry point has just applied the panel's rule, so it starts on.
local panel_off = false

local function sync_displays()
    scale_externals()
    local external = external_connected()
    if external == panel_off then
        return
    end
    panel_off = external
    -- hl.monitor merges into the panel's existing rule, so its mode and
    -- rotation survive; switching it back on needs an explicit false.
    hl.monitor({ output = PRIMARY_MONITOR, disabled = external })
end

-- Hotplug: check shortly after the event rather than inside it, so the
-- monitor list has settled and a burst of events is handled once.
local sync_pending = false

local function schedule_sync()
    if sync_pending then
        return
    end
    sync_pending = true
    hl.timer(function()
        sync_pending = false
        sync_displays()
    end, { timeout = 300, type = "oneshot" })
end

hl.on("monitor.added", schedule_sync)
hl.on("monitor.removed", schedule_sync)
hl.on("hyprland.start", schedule_sync)

-- Config load and reload: the display may already be connected.
sync_displays()
