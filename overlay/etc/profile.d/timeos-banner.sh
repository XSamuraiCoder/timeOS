# the welcome text on a text console login (not in desktop terminals, not for scripts)
case "$-" in *i*) ;; *) return 0 2>/dev/null || exit 0;; esac
case "$(tty 2>/dev/null)" in /dev/tty[0-9]*|/dev/ttyS*) ;; *) return 0 2>/dev/null || exit 0;; esac
cat <<'EOF'

  timeOS - Linux with a file system time machine. Nothing is permanent.
    undo / redo              one command = one step       (try: rm hello.txt, then undo)
    rewind 3 | rewind 30s    put everything back N steps / N seconds ago
    timeline | changes       what happened, per step | per file
    history FILE             every saved version of FILE  (then: peek FILE #2, restore FILE #2)
    trash  /  undelete FILE  removed files you can still bring back
    mark NAME  /  goto NAME  save points for the whole file system
    protect FILE             refuse all changes to it until 'unprotect'
    tpm search / tpm install packages
    wifi                     connect to Wi-Fi
EOF
if [ -f /etc/timeos-installed ]; then
  echo "  Installed timeOS. Shut down with: poweroff"
elif [ -s /run/timeos-persist ]; then
  echo "  Live - your changes are kept on $(cat /run/timeos-persist). Install it: timeos-install"
else
  echo "  Live from RAM - nothing is kept (keep things: timeos-persist /dev/PARTITION). Install it: timeos-install"
fi
[ -s /run/timeos-note ] && echo "  $(cat /run/timeos-note)"
echo
