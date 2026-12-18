#!/bin/bash
# build-live.sh [OUTDIR] - the two live systems from ~/timeos-mini (change that with timeos-chroot):
#   boot/bzImage boot/initrd.img system.sfs   shared by both
#   timeos-live.iso                 both, on one disc with a boot menu (when the Void tool root is there)
#   live.sfs                        + timeos-install and timeos-recover   (timeos.flavor=live; saves nothing)
#   (no recover.sfs: the installer has a repair button; an installed system gets this live layer as its timeRecover)
# build-live.sh --recover [OUTDIR]: the quick way, only recover.sfs (system.sfs and the rest stay as they are).
# This PC's copied files (port-this-pc.sh) are left out unless --port-files is given: they gave a black screen.
# Compression is zstd 3; --fast: level 1; --small: level 12, about 4% smaller and 8 times slower (for releases).
# --update: first upgrade the root filesystem from the repository.  Everything the build needs comes from the
# timeOS repository; a missing root filesystem is made from iso-packages.list.
# --release: xz, much smaller and much slower; the ISO stays under GitHub's 2 GiB limit for release files.
# It only writes to OUTDIR (default ~/timeos-live): no partition and no boot menu is touched.
set -e
[ "$(id -u)" = 0 ] || exec sudo "$0" "$@"
[ -n "${SUDO_USER:-}" ] || [ -z "${PKEXEC_UID:-}" ] || SUDO_USER=$(id -nu "$PKEXEC_UID")    # started with pkexec
only= portfiles= apps= level=3 update= release=
while [ "${1#--}" != "$1" ]; do
  case $1 in --recover) only=recover;; --port-files) portfiles=1;; --update) update=1;; --release) release=1; force=1;; --apps) apps=1;; --fast) level=1;; --small) level=12; force=1;; *) echo "unknown option $1"; exit 1;; esac; shift
done
here=$(dirname "$(realpath "$0")"); home=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
R=$home/timeos-mini; OUT=${1:-$home/timeos-live}; W=$home/.cache/timeos-build
started=$SECONDS
if [ ! -x "$R/usr/bin/bash" ]; then
  echo "== making the root filesystem from the repository (the first build only)"
  python3 -I "$here/mkrootfs-mini.py" "$R" $(grep -v '^#' "$here/iso-packages.list")
  # the boot scripts, services and shell setup of timeOS (the installer goes in with its package, in the layers)
  tar -C "$here/overlay" --owner=0 --group=0 --exclude=./init --exclude=./root --exclude=./etc/tpm/sources.list --exclude=./etc/sudoers.d \
      --exclude='./usr/bin/timeos-install*' --exclude='*/timeos-install.desktop' -cf - . | tar -C "$R" --no-same-owner -xf -
  # the live kernel is not in the repository: LIVE_KERNEL_TPM is its package (the ISO workflow downloads it)
  [ -z "${LIVE_KERNEL_TPM:-}" ] || tar -xzf "$LIVE_KERNEL_TPM" -C "$R" --strip-components=1 --no-same-owner files
  [ -e "$R/etc/resolv.conf" ] || [ -L "$R/etc/resolv.conf" ] || : > "$R/etc/resolv.conf"   # a place to mount the host's while installing
elif [ -n "$update" ]; then
  echo "== upgrading the root filesystem from the repository"
  unshare -m -p --fork --propagation private /bin/sh -ec '
    mount -t proc proc "$1/proc"; mount --rbind /dev "$1/dev"; mount --bind "$(realpath /etc/resolv.conf)" "$1/etc/resolv.conf"
    run() { chroot "$0" /usr/bin/env -i PATH=/usr/bin HOME=/root TERM=dumb TPM_NO_PAUSE=1 /usr/bin/tpm "$@"; }
    chroot "$1" /usr/bin/env -i PATH=/usr/bin HOME=/root TERM=dumb TPM_NO_PAUSE=1 /usr/bin/bash -ec "tpm update; tpm -y upgrade; tpm -y install tshell power-profiles-daemon"
    sh "$2/tshell-default.sh" "$1"
    [ ! -x "$1/usr/bin/glib-compile-schemas" ] || chroot "$1" /usr/bin/glib-compile-schemas /usr/share/glib-2.0/schemas
    rm -f "$1"/var/cache/tpm/*.tpm
  ' update "$R" "$here"
fi
mkdir -p "$OUT/boot" "$W"; rm -f "$OUT/bzImage" "$OUT/initrd.img"
tools=$W/isotools; small=$W/small
[ -e "$tools/.done" ] || { rm -rf "$tools"; python3 -I "$here/mkrootfs-mini.py" "$tools" squashfs-tools zstd bsdtar xorriso mtools grub grub-x86_64-efi; touch "$tools/.done"; }
echo "== packages"
rm -rf "$W/pkg"; mkdir -p "$W/pkg"
if [ -f "$here/build-tool-packages.sh" ] && command -v tpm >/dev/null; then "$here/build-tool-packages.sh" "$W/pkg" >/dev/null     # the source tree
else python3 -I - "$W/pkg" <<'PY'                                                        # the installed builder
import sys, urllib.request
url = "https://pub-7dd6e3d0ac2d456ebe728136e10e2fe7.r2.dev/"
def get(n): return urllib.request.urlopen(urllib.request.Request(url + n, headers={"User-Agent": "tpm"})).read()
index = {l.split("\t")[0]: l.split("\t")[1] for l in get("INDEX").decode().splitlines() if l}
for n in ("timeos-install", "timeos-recover"):
    f = "%s-%s.tpm" % (n, index[n]); open(sys.argv[1] + "/" + f, "wb").write(get(f))
PY
fi
# run a tool from the tools root with DIR as /in and OUTDIR as /out (private mounts, gone afterwards)
tool() { unshare -m --propagation private /bin/sh -c 'mount --bind "$1" "$2/mnt" && mkdir -p "$2/out" && mount --bind "$3" "$2/out" && t=$2 && shift 3 && exec chroot "$t" /usr/bin/env PATH=/usr/bin /usr/bin/sh -c "$*"' tool "$1" "$tools" "$OUT" "${@:2}"; }
comp="zstd -Xcompression-level $level"; [ -z "$release" ] || comp="xz -Xbcj x86 -b 1M"
pack() { tool "$1" "mksquashfs /mnt /out/$2 -noappend -comp $comp -quiet -no-progress -wildcards -e 'tmp/*' 'var/cache/tpm/*' 'var/cache/xbps/*' 'root/.bash_history'"; }

# the slow part, so it is only packed again when something in the root filesystem changed since the last time
system_sfs() {
if [ -n "${KEEP_SYSTEM_SFS:-}" ] && [ -f "$OUT/system.sfs" ]; then echo "== system.sfs (kept: KEEP_SYSTEM_SFS)"; return 0; fi
if [ -z "$only" ]; then
  if [ -z "${force:-}" ] && [ -f "$OUT/system.sfs" ] && [ -z "$(find "$R" -xdev \( -newer "$OUT/system.sfs" -o -cnewer "$OUT/system.sfs" \) -print -quit)" ]; then
    echo "== system.sfs (unchanged, kept)"
  else echo "== system.sfs"; pack "$R" system.sfs; fi
fi
}
rm -f "$OUT/install.sfs"
layer_sfs() {
  local fl=$1 L tools_in out t
  echo "== $fl.sfs"
  tools_in="recover"; [ $fl = live ] && tools_in="install recover"
  L=$W/layer-$fl; rm -rf "$L"; mkdir -p "$L/up" "$L/work" "$L/root" "$L/pkg"
  for t in $tools_in; do cp "$W/pkg"/timeos-$t-*.tpm "$L/pkg/"; done
  # no passwords in a live system (its user has none), and no screen lock to get stuck behind
  mkdir -p "$L/up/etc/polkit-1/rules.d"
  mkdir -p "$L/up/home/timeos/.config"; chmod 700 "$L/up/home/timeos"
  printf '// live system: its one user may do everything without a password\npolkit.addRule(function(action, subject) {\n    if (subject.user == "timeos") { return polkit.Result.YES; }\n});\n' > "$L/up/etc/polkit-1/rules.d/49-timeos-live.rules"
  printf '[Daemon]\nAutolock=false\nLockOnResume=false\n' > "$L/up/home/timeos/.config/kscreenlockerrc"
  # timeRecover: this PC's apps and settings (port-this-pc.sh)
  rm -f "$L/port-packages"; mkdir -p "$L/port-files"
  if [ $fl = recover ] && [ -n "$apps" ] && [ -f "$W/port/packages" ]; then cp "$W/port/packages" "$L/port-packages"; [ -z "$portfiles" ] || cp -a "$W/port/files/." "$L/port-files/"; fi
  unshare -m -p --fork --propagation private /bin/sh -c '
    R=$1 L=$2
    mount -t overlay overlay -o lowerdir=$R,upperdir=$L/up,workdir=$L/work $L/root && mount -t proc proc $L/root/proc &&
    mount --rbind /dev $L/root/dev && mount -t tmpfs tmpfs $L/root/tmp && cp $L/pkg/*.tpm $L/root/tmp/ && { [ ! -f $L/port-packages ] || cp $L/port-packages $L/root/tmp/; } &&
    mount --bind "$(realpath /etc/resolv.conf)" $L/root/etc/resolv.conf &&
    chroot $L/root /usr/bin/env -i PATH=/usr/bin HOME=/root TERM=dumb TPM_NO_PAUSE=1 /usr/bin/bash -ec "
      for p in /tmp/*.tpm; do tpm -y install \$p; done
      if [ -f /tmp/port-packages ]; then
        have=; for p in \$(cat /tmp/port-packages); do if tpm show \$p >/dev/null 2>&1; then have=\"\$have \$p\"; else echo NOT-IN-REPO \$p; fi; done
        tpm -y install \$have
      fi
      # shortcuts on the live desktop
      mkdir -p /home/timeos/Desktop
      for t in $3; do [ \$t = recover ] || install -m755 /usr/share/applications/timeos-\$t.desktop /home/timeos/Desktop/; done
      chown -R timeos: /home/timeos"
    cp -a $L/port-files/. $L/root/ && chroot $L/root /usr/bin/chown -R timeos: /home/timeos
  ' layer "$R" "$L" "$tools_in" > "$W/$fl.log" 2>&1 || { tail -n 15 "$W/$fl.log"; exit 1; }
  for t in $tools_in; do [ -e "$L/up/usr/bin/timeos-$t" ] || { echo "timeos-$t did not get installed:"; tail -n 40 "$W/$fl.log"; ls -l "$L/pkg"; exit 1; }; done
  # (recover-apps.sfs, with this PC's apps, is for this PC only: the ISO carries the plain one)
  out=$fl; [ $fl = recover ] && [ -n "$apps" ] && out=recover-apps
  pack "$L/up" $out.sfs; rm -rf "$L"
}
initrd_img() {

# rebuilt only when the overlay or one of its packages changed
key=$( { find "$here/overlay" -type f -print0 | sort -z | xargs -0 md5sum | cut -c1-32; python3 -I -c 'import urllib.request as u;print(u.urlopen(u.Request("https://pub-7dd6e3d0ac2d456ebe728136e10e2fe7.r2.dev/INDEX",headers={"User-Agent":"tpm"})).read().decode())'; echo "$level"; } | md5sum | cut -c1-32)
if [ "$(cat "$W/initrd.key" 2>/dev/null)" = "$key" ] && [ -f "$OUT/boot/initrd.img" ]; then echo "== initrd.img (unchanged, kept)"; return 0; fi
echo "== initrd.img"
rm -rf "$small"; python3 -I "$here/mkrootfs-mini.py" "$small" >/dev/null
cp -dR --preserve=mode,timestamps --no-preserve=ownership "$here/overlay/." "$small/"
chown root:root "$small"; chmod +x "$small/init" "$small/usr/bin/myos-init"
rm -f "$small"/etc/runit/runsvdir/default/*; sed -i -E 's/^root:[^:]*:/root:!:/' "$small/etc/shadow"
date +%Y%m%d%H%M%S > "$small/etc/myos-build"; echo glibc > "$small/etc/timeos-libc"
tool "$small" "cd /mnt && bsdtar --format newc -cf - . | zstd -q -$level -T0 -f -o /out/boot/initrd.img"
rm -rf "$small"
echo "$key" > "$W/initrd.key"
}

jobs=
start() { "$@" & jobs="$jobs $!"; }
if [ -z "$only" ]; then start system_sfs; start initrd_img; fi
for fl in ${only:-live}; do start layer_sfs $fl; done
for j in $jobs; do wait $j || { echo "build failed"; exit 1; }; done
[ -z "$only" ] || { chown -R "${SUDO_USER:-root}": "$OUT"; ls -l "$OUT"/recover*.sfs; exit 0; }
# the kernel installed in the image (its modules are there), else this machine's
kernel=${TIMEOS_KERNEL:-$( [ -f "$R/boot/timeos/vmlinuz" ] && echo "$R/boot/timeos/vmlinuz" || ls "$R"/boot/vmlinuz-*-timeos* 2>/dev/null | sort -V | tail -n1)}
[ -n "$kernel" ] || kernel=$(ls /boot/vmlinuz-*-timeos | sort -V | tail -n1)
cp "$kernel" "$OUT/boot/bzImage"

V=$tools
if [ -x "$V/usr/bin/grub-mkrescue" ]; then
  mkdir -p "$V/mnt" "$V/out"
  echo "== timeos-live.iso"
  I=$W/iso; rm -rf "$I" "$OUT/timeos-live.iso"; mkdir -p "$I/boot/grub"
  ln "$OUT/boot/bzImage" "$OUT/boot/initrd.img" "$I/boot/" 2>/dev/null || cp "$OUT/boot/bzImage" "$OUT/boot/initrd.img" "$I/boot/"
  for f in system.sfs live.sfs; do ln "$OUT/$f" "$I/" 2>/dev/null || cp "$OUT/$f" "$I/"; done
  { printf 'set timeout=10\nset default=0\n'
    for e in "timeOS live|quiet splash" "timeOS live (safe graphics)|nomodeset"; do
      printf 'menuentry "%s" {\n    linux /boot/bzImage console=tty0 loglevel=3 rdinit=/init timeos.live timeos.flavor=live %s\n    initrd /boot/initrd.img\n}\n' "${e%|*}" "${e#*|}"
    done; } > "$I/boot/grub/grub.cfg"
  unshare -m --propagation private /bin/sh -c 'mkdir -p "$2/mnt" && mount --bind "$1" "$2/mnt" && mount --rbind /dev "$2/dev" && exec chroot "$2" /usr/bin/env PATH=/usr/bin grub-mkrescue -o /mnt/iso.tmp /mnt/iso -- -volid TIMEOS' iso "$W" "$V" > "$W/iso.log" 2>&1 || { tail -n 15 "$W/iso.log"; exit 1; }
  mv "$W/iso.tmp" "$OUT/timeos-live.iso"; rm -rf "$I"
fi
chown -R "${SUDO_USER:-root}": "$OUT"
ls -l "$OUT"; du -sh "$OUT"; echo "built in $((SECONDS - started)) s"
