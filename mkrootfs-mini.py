#!/usr/bin/python3 -I
"""mkrootfs-mini.py DIR [PACKAGE...] - a small timeOS root filesystem made from the tpm repository.

Resolves the packages and their dependencies from the repo's INDEX, downloads them (cached), unpacks them into DIR,
records them in DIR/var/lib/tpm/installed (so tpm inside knows them) and runs their post-install scripts in a chroot.
Run with sudo.  DIR must not exist yet or be empty.  Extra packages can be named after DIR."""
import os, re, shutil, subprocess, sys, tarfile, urllib.request

URL = "https://pub-7dd6e3d0ac2d456ebe728136e10e2fe7.r2.dev"
CACHE = "/var/cache/timeos-mkrootfs"
BASE = """base-files dash bash coreutils util-linux grep sed gawk findutils diffutils tar gzip xz zstd less ncurses
procps-ng psmisc shadow iproute2 dhcpcd wget ca-certificates kmod eudev runit e2fsprogs sudo tpm""".split()

def fetch(name):
    dst = os.path.join(CACHE, name)
    if not os.path.exists(dst) or name == "INDEX":
        with urllib.request.urlopen(urllib.request.Request(URL + "/" + name, headers={"User-Agent": "tpm"})) as r, open(dst + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
        os.rename(dst + ".part", dst)
    return dst

def bare(token):                      # "libfoo>=1.2_1" -> "libfoo"
    return re.split(r"[<>=]", token)[0]

def resolve(wanted, index, provides):
    chosen, todo = {}, list(wanted)
    while todo:
        n = bare(todo.pop())
        if n not in index:
            if n not in provides: sys.exit("not in the repository: " + n)
            n = provides[n]
        if n in chosen: continue
        chosen[n] = index[n]
        todo += index[n][2].split()
    return chosen

def main():
    if len(sys.argv) < 2 or os.geteuid() != 0: sys.exit("usage: sudo mkrootfs-mini.py DIR [PACKAGE...]")
    root = os.path.abspath(sys.argv[1])
    if root == "/" or (os.path.isdir(root) and os.listdir(root)): sys.exit(root + " is not empty")
    os.makedirs(CACHE, exist_ok=True)
    index, provides = {}, {}
    for line in open(fetch("INDEX")):
        r = line.rstrip("\n").split("\t"); r += [""] * (5 - len(r))
        index[r[0]] = r
        for p in r[3].split(): provides.setdefault(bare(p), r[0])
    pkgs = resolve(BASE + sys.argv[2:], index, provides)
    print(len(pkgs), "packages")
    # merged /usr: the links exist before anything is unpacked, so files land where they belong
    for d in ("usr/bin", "usr/lib", "etc", "proc", "sys", "dev", "run", "tmp", "root", "var/lib/tpm/installed", "var/lib/tpm/lists"):
        os.makedirs(os.path.join(root, d), exist_ok=True)
    for link, to in (("bin", "usr/bin"), ("sbin", "usr/bin"), ("lib", "usr/lib"), ("lib64", "usr/lib"), ("usr/sbin", "bin"), ("usr/lib64", "lib")):
        os.symlink(to, os.path.join(root, link))
    os.chmod(os.path.join(root, "tmp"), 0o1777); os.chmod(os.path.join(root, "root"), 0o700)
    db = os.path.join(root, "var/lib/tpm/installed")
    scripts = []
    # base-files first: it lays down /etc
    order = sorted(pkgs, key=lambda n: (n != "base-files", n))
    for i, n in enumerate(order, 1):
        ver = pkgs[n][1]
        f = fetch("%s-%s.tpm" % (n, ver))
        work = os.path.join(CACHE, "x"); shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
        subprocess.run(["tar", "-xpf", f, "-C", work], check=True)
        files = os.path.join(work, "files")
        for d in ("bin", "sbin", "lib", "lib64", "usr/sbin", "usr/lib64"):      # a real folder over one of the links
            src = os.path.join(files, d)
            if os.path.isdir(src) and not os.path.islink(src):
                to = os.path.join(files, os.path.relpath(os.path.realpath(os.path.join(root, d)), root))
                os.makedirs(to, exist_ok=True)
                subprocess.run(["cp", "-a", src + "/.", to], check=True); shutil.rmtree(src)
        names = []
        if os.path.isdir(files):
            for dp, dn, fn in os.walk(files):
                for x in fn + [d for d in dn if os.path.islink(os.path.join(dp, d))]:
                    names.append("/" + os.path.relpath(os.path.join(dp, x), files))
            subprocess.run(["cp", "-a", "--remove-destination", files + "/.", root], check=True)
        open(os.path.join(db, n + ".files"), "w").write("".join(x + "\n" for x in names))
        info = open(os.path.join(work, "PKGINFO")).read().rstrip("\n")
        open(os.path.join(db, n + ".info"), "w").write(info + ("" if "\nsource=" in info else "\nsource=web") + "\n")
        open(os.path.join(db, n + ".provides"), "w").write("".join("%s %s\n" % (bare(p), n) for p in [n] + pkgs[n][3].split()))
        if os.path.exists(os.path.join(work, "scripts/post-install")):
            shutil.copytree(os.path.join(work, "scripts"), os.path.join(root, "tmp", n + ".scripts")); scripts.append((n, ver))
        trig = os.path.join(work, "scripts/trigger")
        if os.path.exists(trig): shutil.copy(trig, os.path.join(db, n + ".trigger"))
        print("\r%3d/%d %-30s" % (i, len(order), n), end="", flush=True)
    print()
    wanted = [n for n in BASE + sys.argv[2:]]
    open(os.path.join(root, "var/lib/tpm/world"), "w").write("".join(n + "\n" for n in sorted(set(wanted))))
    os.makedirs(os.path.join(root, "etc/tpm"), exist_ok=True)
    open(os.path.join(root, "etc/tpm/sources.list"), "w").write("web %s\n" % URL)
    shutil.copy(os.path.join(CACHE, "INDEX"), os.path.join(root, "var/lib/tpm/lists/web.INDEX"))
    # post-install scripts, then the library cache.  The mounts live in a namespace of their own: nothing is left
    # mounted afterwards, so DIR can be removed safely
    # command links (find -> gfind, awk -> gawk, sh -> dash): packages list the commands they provide ("cmd:find"),
    # but the repo's base packages do not ship the links, so make the missing ones
    made = 0
    for n in order:
        for p in pkgs[n][3].split():
            if not p.startswith("cmd:"): continue
            cmd = bare(p)[4:]; path = os.path.join(root, "usr/bin", cmd)
            if os.path.lexists(path): continue
            for target in ("g" + cmd, {"sh": "dash"}.get(cmd, "")):
                if target and os.path.exists(os.path.join(root, "usr/bin", target)):
                    os.symlink(target, path); made += 1; break
    if not os.path.lexists(os.path.join(root, "usr/bin/sh")): os.symlink("dash", os.path.join(root, "usr/bin/sh"))
    print(made, "command links added")
    run = ["mount -t proc proc %s/proc" % root, "mount --bind /dev %s/dev" % root]
    for n, ver in scripts:
        run.append("chroot %s /usr/bin/env PATH=/usr/bin /bin/sh /tmp/%s.scripts/post-install %s >/tmp/mkrootfs-post.log 2>&1 || { echo 'note: post-install of %s:'; tail -n 2 /tmp/mkrootfs-post.log; }" % (root, n, ver, n))
    # the message bus starts services through this helper, which must be setuid for the dbus group
    run.append("h=%s/usr/libexec/dbus-daemon-launch-helper; [ ! -f $h ] || { chroot %s /usr/bin/chown root:dbus /usr/libexec/dbus-daemon-launch-helper && chmod 4750 $h; }" % (root, root))
    # timeOS's own sudo prompt, with stars while typing (images with sudo only)
    look = os.path.join(os.path.dirname(os.path.realpath(__file__)), "overlay/etc/sudoers.d/timeos-look")
    run.append("[ ! -d %s/etc/sudoers.d ] || install -m440 -o root -g root '%s' %s/etc/sudoers.d/timeos-look" % (root, look, root))
    run.append("chroot %s /usr/bin/ldconfig" % root)
    # tshell as the default terminal of new installations
    run.append("sh '%s' %s" % (os.path.join(os.path.dirname(os.path.realpath(__file__)), "tshell-default.sh"), root))
    run.append("[ ! -x %s/usr/bin/glib-compile-schemas ] || chroot %s /usr/bin/glib-compile-schemas /usr/share/glib-2.0/schemas" % (root, root))
    subprocess.run(["unshare", "-m", "--propagation", "private", "/bin/sh", "-c", "\n".join(run)], check=True)
    for n, _ in scripts: shutil.rmtree(os.path.join(root, "tmp", n + ".scripts"))
    shutil.rmtree(os.path.join(CACHE, "x"), ignore_errors=True)
    print("done:", root)

main()
