# timeOS

A Linux system with an undo button: Linux 7.3 with a [file system time machine](https://github.com/XSamuraiCoder/timeos-kernel),
its own package manager (`tpm`), and the KDE Plasma desktop. Built from Void Linux packages (glibc).

## Download

**[timeos-2026.12.17.iso](https://pub-7dd6e3d0ac2d456ebe728136e10e2fe7.r2.dev/iso/timeos-2026.12.17.iso)** (2.4 GB, x86_64, BIOS or UEFI)

    SHA-256  baa19b19f1b04f1f6842ca83a4a3679cd3e169f0b5b33703d2e5eb96b08ba789

Write it to a USB stick (this erases the stick; replace `/dev/sdX`):

    sudo dd if=timeos-2026.12.17.iso of=/dev/sdX bs=4M status=progress conv=fsync

Turn Secure Boot off: the boot loader and kernel are not signed.
The live system opens with the installer and a repair tool on the desktop, and saves nothing.

**This is early software.** The ISO has been boot-tested in a virtual machine, up to the desktop and installer.
Installing from it, and booting it on real hardware, have not been tested for this release. Back up first.

## After installing

    rm hello.txt; undo                 # one command = one step
    sudo tpm update && sudo tpm upgrade
    sudo tpm group list                # desktops and tool sets

## Build the ISO

On a timeOS system:

    sudo tpm install timeos-iso && sudo timeos-iso

or from this repository: `sudo ./build-live.sh` (`--update` upgrades the image first). The output goes to `~/timeos-live`.
The image, its tools and the installer come from the timeOS package repository; the kernel is the newest
`/boot/vmlinuz-*-timeos` of the building machine (`TIMEOS_KERNEL=...` picks another).

## Sources

Kernel and time machine: [timeos-kernel](https://github.com/XSamuraiCoder/timeos-kernel) (GPL-2.0).
Most packages are unmodified [Void Linux](https://voidlinux.org) builds; their sources are in
[void-packages](https://github.com/void-linux/void-packages).
