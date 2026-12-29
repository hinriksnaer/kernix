# Power menu via rofi
# HAS_LOCK is set by the Nix wrapper (../default.nix): hosts without a lock
# screen get no Lock entry.

entries="Logout\nSuspend\nReboot\nShutdown"
lines=4
if [ "$HAS_LOCK" = true ]; then
    entries="Lock\n$entries"
    lines=5
fi

selected=$(echo -e "$entries" | rofi -dmenu -i -p "Power" -theme-str "window {width: 200px;} listview {lines: $lines;}")

case "$selected" in
    Lock) hyprlock ;;
    Logout) uwsm stop ;;
    Suspend) systemctl suspend ;;
    Reboot) systemctl reboot ;;
    Shutdown) systemctl poweroff ;;
esac
