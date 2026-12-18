"""boot-test.py ISO - boot it in QEMU; every minute save a screen picture (boot-N.ppm) and stop with success
as soon as the screen is bright (a desktop), or with failure after 20 minutes (black, or a panic)."""
import os, socket, subprocess, sys, time
kvm = False   # with KVM and -cpu host the CI runner showed a black screen for 20 minutes; plain emulation reaches the desktop (slower)
q = subprocess.Popen(["qemu-system-x86_64", "-m", "4096", "-smp", "4", "-accel", "tcg,thread=multi", "-cdrom", sys.argv[1], "-boot", "d", "-vga", "std",
                      "-display", "none", "-nic", "none", "-monitor", "unix:mon.sock,server,nowait"]
                     + (["-enable-kvm", "-cpu", "host"] if kvm else []))
def dump(name):
    s = socket.socket(socket.AF_UNIX); s.connect("mon.sock"); s.sendall(("screendump %s\n" % name).encode()); time.sleep(2); s.close()
def brightness(name):
    d = open(name, "rb").read()
    parts = d.split(b"\n", 3)                 # P6, width height, 255, pixels
    w, h = map(int, parts[1].split()); px = parts[3]
    step = 3 * 97
    vals = px[0:len(px):step]
    return sum(vals) / len(vals) / 255
ok = False
try:
    time.sleep(30)
    for minute in range(1, 21):
        if q.poll() is not None: sys.exit("qemu stopped")
        name = "boot-%02d.ppm" % minute
        dump(name); b = brightness(name)
        print(name, "brightness %.3f (kvm: %s)" % (b, kvm), flush=True)
        if b > 0.15: ok = True; break
        time.sleep(58)
finally:
    q.kill()
sys.exit(0 if ok else "no desktop after 20 minutes")
