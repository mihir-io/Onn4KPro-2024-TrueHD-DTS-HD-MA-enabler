# TrueHD and DTS-HD MA for onn 4K

One Magisk module for HDMI passthrough on the 2024 onn 4K Pro and the onn 4K Streaming Box. It
enables the firmware's TrueHD path and adds a DTS-HD direct-output profile. On the Streaming Box,
it also makes both formats available in Android's surround sound settings and to Android TV apps.

## Supported device and ROM

The module supports the following stock Google TV 14 builds. The installer requires a live, rooted
Magisk session. The module was developed with Magisk 30.7.

| Device | Codename | SoC | Required Android and vendor fingerprint |
| --- | --- | --- | --- |
| 2024 onn 4K Pro | SNA | Amlogic S905X4 | `onn/jarvis/SNA:14/URO4.260304.092/16202347:user/release-keys` |
| onn 4K Streaming Box | YOC | Amlogic S905Y4 | `onn/onn_4k_gtv/YOC:14/URO4.260304.092/16202347:user/release-keys` |

The installer also checks where Android resolves its audio policy and whether the file matches the
tested stock SHA-256. It recognizes the exact DTS-HD overlay installed by the previous split release
or this module for upgrades. A different device, ROM, or unrecognized policy causes the install
to abort before enabling the audio changes. The boot scripts repeat the device and ROM checks, so
a firmware update can leave the module installed without applying its settings.

## Install

1. Download `onn-truehd-dtshd-v2.1.0.zip` from [GitHub Releases](../../releases/tag/v2.1.0). The same ZIP supports SNA and YOC.
2. In **Magisk → Modules → Install from storage**, select the ZIP. Reboot with the onn connected
   to an HDMI receiver or soundbar. The YOC policy loads after the HDMI connection advertises both
   DTS-HD and Dolby MAT. Leave Android's surround format selection on **Auto** for the tested setup.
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
| Adds `AUDIO_FORMAT_DTS_HD` to the HDMI device and surround formats, plus a 5.1/7.1 direct-output profile at 48, 96, and 192 kHz. On YOC, adds `AUDIO_FORMAT_DOLBY_TRUEHD` to the HDMI device and surround formats. | The installer generates a patched copy of the device's stock audio policy. After boot the module waits for a compatible HDMI sink and for playback to be idle, bind-mounts that copy, then restarts Android's audio service once. |

The audio policy overlay stays active for the current boot. Reboot after switching to a different HDMI
audio sink. Changing Android's surround settings can override BYPASS until the next reboot.
The module stores its files under Magisk's module directory and applies its changes in memory.
It leaves the original ROM audio policy, device tree and partition contents intact.

Plex stores its **Next Player** preference separately. Set that in Plex under **Settings →
Player Experience**. Kodi's audio offsets also live in Kodi or its add-ons.

## 2024 onn 4K Pro (SNA) playback results

- Kodi 21.2 with the Kodi IEC packer passed both TrueHD and DTS-HD MA to the Yamaha RX-V571.
- In native Plex 2026.24.0, DTS-HD MA reached the same receiver when Plex used 192 kHz IEC 61937.
  With **Next Player → Off**, the legacy player opened a raw DTS-HD track and the Amlogic HAL
  sent DTS core. A separate test with the same verified DTS-HD MA frames reproduced the core
  fallback via raw AudioTrack and produced HDMI DTS-HD via IEC 61937.
- Setting **Next Player → Off** restored clean playback of a TrueHD source in native Plex.
  A 7.1 input readout alone does not establish whether Plex sent a TrueHD bitstream or decoded PCM.
  Kodi's IEC packer is the tested path for both lossless bitstreams.

## onn 4K Streaming Box (YOC) playback results

With a Yamaha TSR-7850, Android reported both Dolby TrueHD and DTS-HD with the patched policy.
Kodi with PM4K and the Kodi IEC packer passed both Dolby TrueHD and DTS-HD MA to the Yamaha
without audio dropouts. In native Plex 2026.24.0 with HDMI passthrough, **Next Player → On** sent
DTS-HD MA over IEC 61937, and the Yamaha reported DTS-HD MA after reboot. The legacy player
selected DTS core for the same track.

TrueHD from Plex 2026.24.0 had dropouts with Next Player enabled, including after reboot. Turning
it off opened a raw TrueHD track at 48 kHz. The Yamaha displayed **Decoder Off** and playback
froze. See the [Plex TrueHD passthrough issue](https://forums.plex.tv/t/truehd-passthrough-broken/947021).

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
