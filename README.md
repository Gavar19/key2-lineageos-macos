# LineageOS on the BlackBerry KEY2 — from an Apple Silicon Mac

Notes and a helper script for installing **LineageOS 22.2 (Android 15)** on a
**BlackBerry KEY2** (`bbf100` / `athena`) using **only a macOS (Apple Silicon)
machine** — no Windows PC, no Linux VM.

The hard parts of the KEY2 flashing process assume Windows (the official
Autoloader `.exe`) or Linux (the community `flash.sh`, the `kibo` unlock tool).
This repo fills the **macOS gaps**: building `kibo` on arm64 macOS, and a
macOS-friendly reimplementation of the stock-restore flash script.

> ⚠️ **This is a companion/field-notes repo, not original ROM work.** It does not
> host the ROM, the unlock payload, or stock firmware — only documentation and a
> script. All the real work is upstream (see **Credits**). Flashing can brick your
> device. You do this at your own risk, on hardware you own. **No warranty.**

Tested once on a **BBF100-1** (single-SIM, European variant) that started on stock
**ACQ160** (Android 8.1), flashed to LineageOS 22.2 `zkrab` **v1.14a** (kernel 4.4)
+ MindTheGapps 15. Your variant/firmware may differ — read before you run.

---

## What you need

- Apple Silicon Mac
- A reliable USB-C cable to the phone (a USB-A cable + adapter is fine)
- Phone battery **>50%**
- Homebrew packages:

```bash
brew install android-platform-tools libusb cmake pkg-config git sevenzip
```

`android-platform-tools` provides `adb` and `fastboot`.

---

## 1. Back up and prep the phone (reversible)

Flashing **wipes the phone**. First, on the device:

- Remove any Google accounts (Settings → Accounts) to avoid Factory Reset
  Protection locking you out.
- Remove the screen lock (PIN/password).
- Back up anything you want to keep.
- Enable **Developer options** → **USB debugging** and **OEM unlocking**.

---

## 2. Keep a stock restore image on the Mac (your safety net)

Because there's no Windows Autoloader on macOS, grab the **stock ACQ160
autoloader** package for your region and extract its partition images with `7zz`
into a folder (referred to below as `img/`). Those `.img`/`.mbn`/`.elf`/`.bin`
files are what [`flash-acq160.sh`](flash-acq160.sh) flashes back if an install
fails. Verify the package before trusting it (see **Verifying downloads**).

> This repo does **not** distribute firmware. Source the autoloader yourself from
> the usual KEY2 community mirrors.

---

## 3. Build the unlock tool (`kibo`) on macOS

The bootloader unlock uses [`kibo`](https://github.com/BotchedRPR/kibo), which is
written for Linux. It builds on arm64 macOS with a small patch that fixes a
null-termination assumption (courtesy of the
[`blackberry-key2-kali-linux`](https://github.com/bebebus/blackberry-key2-kali-linux)
notes).

```bash
git clone https://github.com/BotchedRPR/kibo
cd kibo
# apply the macOS null-termination patch, then:
cmake -B build .
cmake --build build
# -> build/kibo  (arm64 Mach-O)
```

`kibo` needs the device's unlock **payload** staged where it expects it (e.g.
`build/ldr/acqNNN.exe` matching your firmware). Source the payload from the
community unlocker project; verify its checksum.

Read-only sanity check first (this does **not** modify anything):

```bash
./build/kibo devinfo
```

Only once that cleanly reports your device should you run the actual unlock
(`./build/kibo unlock` / the tool's documented command). Unlocking puts the
device in `FACTORY_MODE`; `./build/kibo lock` reverts it.

---

## 4. Restore to stock first (optional but recommended)

If your device isn't already on a known-good base, flash the stock ACQ160 set so
you have a clean, verified starting point and a proven restore path:

```bash
# img/ = your extracted ACQ160 partition images
IMG=./img ./flash-acq160.sh      # run TWICE total (it reboots between passes)
```

The script:

- waits for a `fastboot` device and refuses to run unless `product` contains
  `bbf100` and `battery-soc-ok=yes`;
- reads the **inactive** bootchain slot live and flashes the 11 bootloader
  partitions to it, switches bootchain, reboots, then flashes the 13 OS
  partitions;
- maps modem/oem/signature names from the device's own `variant`/`subvariant`
  (so it adapts to tmo/cdma/cn/global automatically).

Benign noise you can ignore on modern `fastboot`: `super`/`unknown command` and
avb-footer warnings. Every real `flash` step returns `OKAY`.

---

## 5. Install LineageOS

With the bootloader unlocked:

1. `fastboot flash recovery recovery.img` (the LineageOS recovery from the ROM).
2. Boot into LineageOS recovery.
3. **Apply Update → ADB sideload**, then from the Mac:
   ```bash
   adb sideload lineage-22.2-*-athena.zip
   adb sideload MindTheGapps-15.0.0-arm64-*.zip
   ```
4. Factory reset / format data when recovery asks, then reboot.

(The `zkrab` builds ship `boot.img` + `recovery.img` + the flashable zip. The
kernel-4.4 line tops out at **v1.14a**; newer **v1.2x** builds are kernel 4.19 and
are the maintained line going forward.)

---

## Verifying downloads

Always check what you flash:

```bash
shasum -a 256 <file>
```

ROM-era files often have no official published hashes, but GitHub exposes a
per-asset SHA-256 **digest** via its API — compare against that:

```bash
curl -s https://api.github.com/repos/<owner>/<repo>/releases/tags/<tag> \
  | grep -A2 '"name": *"<asset>"'   # look at the "digest": "sha256:..." field
```

MindTheGapps ships its own `.sha256sum`. For autoloader packages with no hash
anywhere, cross-check the `.sig` file timestamps against the build date your
device reports (`getprop ro.build.date`).

---

## Credits

All the real work belongs to these projects — this repo is just macOS glue:

- **[kibo](https://github.com/BotchedRPR/kibo)** — the bootloader unlock tool (GPL).
- **[blackberry-key2-kali-linux](https://github.com/bebebus/blackberry-key2-kali-linux)** — the macOS/arm64 build notes & patch for kibo.
- The **LineageOS KEY2 `zkrab` maintainers** — the actual ROM, `boot.img` and recovery.
- **[MindTheGapps](https://gitlab.com/MindTheGapps)** — the Google apps package.
- The BlackBerry KEY2 community wikis and flashing guides that documented the
  Linux `flash.sh` partition sequence this script mirrors.

If you maintain one of these and want attribution adjusted or a link corrected,
please open an issue.

## License

The `flash-acq160.sh` script mirrors the partition sequence of the community
`flash.sh`. Treat it as **GPL-2.0** in keeping with the upstream tooling it
derives from. Documentation: do as you like, attribution appreciated.
