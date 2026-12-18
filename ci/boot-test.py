"""boot-test.py ISO - boot it in QEMU and save screen pictures (boot-N.ppm) to look at."""
import os, socket, subprocess, sys, time
kvm = os.access("/dev/kvm", os.R_OK | os.W_OK)
q = subprocess.Popen(["qemu-system-x86_64", "-m", "4096", "-smp", "4", "-cdrom", sys.argv[1], "-boot", "d", "-vga", "std",
                      "-display", "none", "-nic", "none", "-monitor", "unix:mon.sock,server,nowait"]
                     + (["-enable-kvm", "-cpu", "host"] if kvm else []))
def monitor(command):
    s = socket.socket(socket.AF_UNIX); s.connect("mon.sock"); s.sendall((command + "\n").encode()); time.sleep(2); s.close()
start = time.time()
try:
    for t in (90, 180, 300) if kvm else (300, 600, 900):
        time.sleep(max(0, t - (time.time() - start)))
        if q.poll() is not None: sys.exit("qemu stopped")
        monitor("screendump boot-%d.ppm" % t)
finally:
    q.kill()
