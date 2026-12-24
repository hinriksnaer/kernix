-- Steam Deck additions to the shared Hyprland config.
-- Deployed as ~/.config/hypr/host.lua by ./home.nix and loaded by the shared
-- entry point after its own binds and autostart. The commands used here are
-- put on PATH by ./home.nix.

local mainMod = "SUPER"

hl.on("hyprland.start", function()
    -- On-screen keyboard, hidden until toggled from the waybar button.
    -- The layer lists are explicit because the default cycle also includes
    -- Cyrillic, Arabic, Greek, etc., one tap away on the layer-switch key.
    hl.exec_cmd("wvkbd-mobintl --hidden -L 300 -l full,special,emoji,nav --landscape-layers landscape,landscapespecial,emoji,nav")
    -- Back-button bindings (./bindings).
    hl.exec_cmd("kernix-deck-back-buttons")
end)

-- Back to Steam (game) mode. The shared config only binds Super+G (couch
-- mode) on hosts that have a TV output, so this is the sole bind here.
hl.bind(mainMod .. " + G", hl.dsp.exec_cmd("kernix-steam-mode"))
