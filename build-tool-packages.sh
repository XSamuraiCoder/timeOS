#!/bin/bash
# build-tool-packages.sh [OUTDIR] - the two packages that tell the live systems apart, made from the sources here:
#   timeos-install  (timeOS-live: the installer)      timeos-recover  (timeRecover: the repair tool)
# Built locally; nothing is published.
set -e
here=$(cd "$(dirname "$0")" && pwd); out=$(mkdir -p "${1:-$here/out}" && cd "${1:-$here/out}" && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
pkg() {   # name version description depends file...   (file = source:destination:mode)
  local d=$work/$1; mkdir -p "$d/files"
  printf 'name=%s\nversion=%s\ndesc="%s"\ndepends="%s"\n' "$1" "$2" "$3" "$4" > "$d/PKGINFO"
  local n=$1 v=$2 f src rest; shift 4
  for f; do src=${f%%:*}; rest=${f#*:}; install -D -m "${rest##*:}" "$here/$src" "$d/files/${rest%:*}"; done
  tar -C "$d" --owner=0 --group=0 --numeric-owner -czf "$out/$n-$v.tpm" PKGINFO files && echo "$out/$n-$v.tpm"   # what tpm build makes
}
pkg timeos-install 1.3 "the timeOS installer (graphical and terminal)" \
  "bash tpm rsync util-linux e2fsprogs dosfstools grub grub-x86_64-efi efibootmgr python3 python3-gobject gtk+3" \
  overlay/usr/bin/timeos-install:usr/bin/timeos-install:755 \
  overlay/usr/bin/timeos-install-ui:usr/bin/timeos-install-ui:755 \
  overlay/usr/share/applications/timeos-install.desktop:usr/share/applications/timeos-install.desktop:644 \
  overlay/etc/xdg/autostart/timeos-install.desktop:etc/xdg/autostart/timeos-install.desktop:644
pkg timeos-recover 1.2 "repairs an installed timeOS: packages, boot menu, file system, accounts" \
  "bash tpm util-linux e2fsprogs python3 python3-gobject gtk+3 sudo" \
  recover/timeos-recover:usr/bin/timeos-recover:755 \
  recover/timeos-recover-gui:usr/bin/timeos-recover-gui:755 \
  recover/timeos-recover.desktop:usr/share/applications/timeos-recover.desktop:644
# the ISO builder: build-live.sh with what it needs, installed as the command timeos-iso
d=$work/timeos-iso; L=$d/files/usr/lib/timeos-iso; mkdir -p "$L" "$d/files/usr/bin"
cp -a "$here/build-live.sh" "$here/mkrootfs-mini.py" "$here/tshell-default.sh" "$here/iso-packages.list" "$L/"
cp -a "$here/overlay" "$L/overlay"; rm -rf "$L"/overlay/*.before* "$L"/overlay/usr/bin/*.before* "$L/overlay/root"
printf '#!/bin/sh\nexec /usr/lib/timeos-iso/build-live.sh "$@"\n' > "$d/files/usr/bin/timeos-iso"; chmod 755 "$d/files/usr/bin/timeos-iso"
printf 'name=timeos-iso\nversion=1.0\ndesc="%s"\ndepends="%s"\n' "builds the timeOS live ISO from the timeOS repository (sudo timeos-iso)" "bash python3 tpm util-linux coreutils findutils" > "$d/PKGINFO"
tar -C "$d" --owner=0 --group=0 -czf "$out/timeos-iso-1.0.tpm" PKGINFO files && echo "$out/timeos-iso-1.0.tpm"
