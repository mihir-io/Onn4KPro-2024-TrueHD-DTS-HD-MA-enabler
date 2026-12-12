# TrueHD and DTS-HD MA for the 2024 onn 4K Pro

One Magisk module for HDMI passthrough on the 2024 onn 4K Pro. It enables the firmware's TrueHD path
and adds the DTS-HD direct-output profile tested with a Yamaha RX-V571.

## Supported device and ROM

This release is for the **2024 onn 4K Pro**, device codename **SNA**, with the Amlogic **S905X4** and
stock Google TV 14 firmware **URO4.260304.092** (build **16202347**). The installer requires a live,
rooted Magisk session. Use **Magisk → Modules → Install from storage**. The module was developed with
Magisk 30.7.

Both the Android and vendor fingerprints must match:

```text
onn/jarvis/SNA:14/URO4.260304.092/16202347:user/release-keys
```

The installer also checks where Android resolves its audio policy and whether the file matches the
tested stock SHA-256. It recognizes the exact DTS-HD overlay installed by the previous split release
or this module for upgrades. A different device, ROM, or unrecognized policy causes the install
to abort before enabling the audio changes. The boot scripts repeat the device and ROM checks, so
a firmware update can leave the module installed without applying its settings.

## Install

1. Download `onn-truehd-dtshd-sna-v2.0.0.zip` from [Releases](../../releases).
2. Install it from storage in Magisk, then reboot with the onn connected to an HDMI receiver or
   soundbar that advertises the formats you want to pass through.
3. Enable HDMI passthrough in your player. In Kodi, select **AudioTrack (IEC), Kodi IEC packer**
   and enable **TrueHD capable receiver** and **DTS-HD capable receiver**.
4. Play a known track and check the receiver's input **Format**. A channel count such as 7.1 describes
   the layout, while the format identifies the arriving bitstream or PCM.

The unified package updates the older 2024 TrueHD module in place and disables the old standalone
DTS-HD companion if present.

## What the module configures

| Change | When it applies |
| --- | --- |
| Sets `ro.vendor.platform.is.aml_truehd_passthrough=true` | Applied in memory on each boot of the supported ROM. |
| Sets `ro.vendor.platform.is.forceddp=false` | Applied in memory on each boot, allowing the HAL to select other Dolby formats. |
| Sets the Amlogic HDMI output mode to BYPASS via `hdmi_format=6` | Applied after Android boots and reapplied after the module's audio-service restart. |
| Adds `AUDIO_FORMAT_DTS_HD` to the HDMI device and surround formats, plus a 5.1/7.1 direct-output profile at 48, 96, and 192 kHz | The installer generates a patched copy of the stock audio policy. After boot the module waits for a sink advertising DTS-HD and for playback to be idle, bind-mounts that copy, then restarts Android's audio service once. |

The DTS-HD overlay stays active for the current boot. Reboot after switching to a different HDMI
audio sink. Changing Android's surround settings can override BYPASS until the next reboot.
The module stores its files under Magisk's module directory and applies its changes in memory.
It leaves the original ROM audio policy, device tree and partition contents intact.

Plex stores its **Next Player** preference separately. Set that in Plex under **Settings →
Player Experience**. Kodi's audio offsets also live in Kodi or its add-ons.

## Playback results and Plex limitations

- Kodi 21.2 with the Kodi IEC packer passed both TrueHD and DTS-HD MA to the Yamaha RX-V571.
- In native Plex 2026.24.0, DTS-HD MA reached the same receiver when Plex used 192 kHz IEC 61937.
  With **Next Player → Off**, the legacy player opened a raw DTS-HD track and the Amlogic HAL
  sent DTS core. A separate test with the same verified DTS-HD MA frames reproduced the core
  fallback via raw AudioTrack and produced HDMI DTS-HD via IEC 61937.
- Setting **Next Player → Off** restored clean playback of a TrueHD source in native Plex.
  A 7.1 input readout alone does not establish whether Plex sent a TrueHD bitstream or decoded PCM.
  Kodi's IEC packer is the tested path for both lossless bitstreams.

## Remove and restore stock audio

In Magisk, **remove or disable** this module and reboot. Android reloads the original audio
policy and stock vendor properties. The bind mount and the runtime HDMI BYPASS setting expire
at reboot. There is no partition backup or recovery image to restore.

If you upgraded from the split modules, keep the standalone DTS-HD companion disabled or remove
it as well. Plex and Kodi retain their own app settings.

## Build

With JDK 11 or later, `zip`, and Android SDK Build Tools 34.0.0 installed, run:

```sh
./build.sh
```

Set `ANDROID_HOME` or `ANDROID_SDK_ROOT` if the SDK is outside `~/Android/Sdk`. The build
writes the single Magisk ZIP to `build/`. The patched policy is generated on the onn
from its verified stock policy at install time.
