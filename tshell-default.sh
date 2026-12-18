#!/bin/sh
# tshell-default.sh ROOT - make tshell the default terminal of a system image (new installations).
# Writes system-wide defaults only, and never over a file that is already there; a user's own choice wins.
set -e
R=${1:?usage: tshell-default.sh ROOT}
[ -x "$R/usr/bin/tshell" ] || { echo "tshell-default: no tshell in $R"; exit 0; }
put() { if [ -e "$R/$1" ]; then echo "tshell-default: kept the existing $1"; cat >/dev/null; else mkdir -p "$R/${1%/*}"; cat > "$R/$1"; chmod 644 "$R/$1"; fi; }
# KDE Plasma: the default terminal, and Ctrl+Alt+T opens it instead of Konsole
printf '[General]\nTerminalApplication=tshell\nTerminalService=org.timeos.tshell.desktop\n' | put etc/xdg/kdeglobals
printf '[services][org.kde.konsole.desktop]\n_launch=none\n\n[services][org.timeos.tshell.desktop]\n_launch=Ctrl+Alt+T\n' | put etc/xdg/kglobalshortcutsrc
# Xfce
printf '[Desktop Entry]\nVersion=1.0\nType=X-XFCE-Helper\nIcon=tshell\nName=tshell\nX-XFCE-Category=TerminalEmulator\nX-XFCE-Commands=tshell\nX-XFCE-CommandsWithParameter=tshell -e "%%s"\n' | put usr/share/xfce4/helpers/tshell.desktop
printf 'TerminalEmulator=tshell\n' | put etc/xdg/xfce4/helpers.rc
# Cinnamon and GNOME (compiled into the settings database by glib-compile-schemas)
printf "[org.cinnamon.desktop.default-applications.terminal]\nexec='tshell'\nexec-arg='-e'\n\n[org.gnome.desktop.default-applications.terminal]\nexec='tshell'\nexec-arg='-e'\n" | put usr/share/glib-2.0/schemas/50_tshell.gschema.override
# everything that follows the xdg-terminal-exec list
echo org.timeos.tshell.desktop | put etc/xdg/xdg-terminals.list
