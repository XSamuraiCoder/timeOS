# login shells: the time machine commands (talks to /proc/timemachine)
export PS1='\[\e[32m\]\u@\h\[\e[0m\]:\[\e[34m\]\w\[\e[0m\]\$ '
alias ll='ls -l --color=auto'
alias ls='ls --color=auto'
# what needs root goes through sudo (on the live media without a password; installed: your password)
_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }
tpm() { _root /usr/bin/tpm "$@"; }
# desktop: install the desktop if there is none, then bring up the login screen
desktop() {
  if ! command -v sddm >/dev/null; then
    read -r -p "No desktop is installed. Install KDE Plasma now (tpm install plasma)? [Y/n] " a
    case "$a" in n|N|no) return 1;; esac
    tpm -y install plasma && tpm -y fix || return 1
  fi
  _root /usr/bin/timeos-services --desktop
  echo "The login screen is starting (Ctrl+Alt+F1 or F7 if it does not come to the front)."
}
# wifi: Wi-Fi from the terminal - installs the wireless group the first time, then opens NetworkManager's menu
wifi() {
  if ! command -v nmtui >/dev/null; then
    read -r -p "Wi-Fi support is not installed. Install it now (tpm install @wireless)? [Y/n] " a
    case "$a" in n|N|no) return 1;; esac
    tpm -y install @wireless || return 1
  fi
  _root /usr/bin/timeos-services >/dev/null 2>&1
  if ! ls -d /sys/class/net/*/wireless >/dev/null 2>&1; then
    echo "The kernel found no working Wi-Fi card. What it said:"
    dmesg | grep -iE "iwlwifi|firmware|wlan|rtw8|ath1|mt79|brcmf" | tail -n 8
    return 1
  fi
  nmtui "$@"
}
tm() { echo "$*" > /proc/timemachine && cat /proc/timemachine; }
_abs() { case "$1" in /*) echo "$1";; *) realpath -m "$PWD/$1";; esac; }
undo() { tm undo; }
redo() { tm redo; }
changes() { tm changes; }
timeline() { tm timeline; }
rewind() { tm rewind "$@"; }
since() { tm since "$@"; }
mark() { tm mark "$@"; }
marks() { tm marks; }
goto() { tm goto "$@"; }
peek() { tm peek "$(_abs "$1")" "${2:-1}"; }
restore() { tm restore "$(_abs "$1")" "${2:-1}"; }
history() { if [ -n "$1" ] && [ "$1" != "-c" ] && [ "${1#[0-9]}" = "$1" ]; then tm history "$(_abs "$1")"; else builtin history "$@"; fi; }
trash() { tm trash; }
undelete() { [ -n "$1" ] || { tm trash; return; }; tm undelete "$(_abs "$1")"; }
protect() { [ -n "$1" ] || { tm protected; return; }; tm protect "$(_abs "$1")"; }
unprotect() { tm unprotect "$(_abs "$1")"; }
protected() { tm protected; }
# tdiff FILE [when]: what changed in FILE since then (default: since the last step)
tdiff() { echo "peek $(_abs "$1") ${2:-1}" > /proc/timemachine; diff -u /proc/timemachine "$1"; }
