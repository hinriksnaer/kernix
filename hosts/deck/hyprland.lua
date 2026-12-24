-- Steam Deck additions to the shared Hyprland config.
-- Deployed as ~/.config/hypr/host.lua by ./home.nix and loaded by the shared
-- entry point after its own binds and autostart. The commands used here are
-- put on PATH by ./home.nix.

local mainMod = "SUPER"

hl.on("hyprland.start", function()
    -- On-screen keyboard, hidden until toggled from the waybar button.
    hl.exec_cmd("wvkbd-mobintl --hidden -L 300")
    -- Back-button bindings (./bindings).
    hl.exec_cmd("kernix-deck-back-buttons")
end)

-- Back to Steam (game) mode. The shared Super+G bind (kernix-couch) is the
-- desktop's "go to gaming" key and its command does not exist on the Deck.
hl.bind(mainMod .. " + G", hl.dsp.exec_cmd("kernix-steam-mode"))
