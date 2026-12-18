# timeOS

A Linux system with an undo button: Linux 7.3 with a [file system time machine](https://github.com/XSamuraiCoder/timeos-kernel),
its own package manager (`tpm`), and the KDE Plasma desktop. Built from Void Linux packages (glibc).

## Download

**[timeos-2026.12.18.iso](https://github.com/XSamuraiCoder/timeOS/releases/download/v2026.12.18-11/timeos-2026.12.18.iso)** (1.9 GB, x86_64, BIOS or UEFI)

    SHA-256  7656cd8057c381da49af26278dffc3619e5873853d2e697a90a417fec364a703

Write it to a USB stick (this erases the stick; replace `/dev/sdX`):

    sudo dd if=timeos-2026.12.18.iso of=/dev/sdX bs=4M status=progress conv=fsync

Turn Secure Boot off: the boot loader and kernel are not signed.
The live system opens with the installer, which also has a repair mode for an installed timeOS, and saves nothing.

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
