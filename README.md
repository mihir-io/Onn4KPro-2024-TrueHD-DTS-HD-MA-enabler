# TrueHD and DTS-HD MA for onn 4K

One Magisk module for HDMI passthrough on the 2024 onn 4K Pro and the onn 4K Streaming Box. It
enables the firmware's TrueHD path, adds a DTS-HD direct-output profile, and advertises both
formats to Android's surround settings and apps.

## Supported device and ROM

The module supports the following stock Google TV 14 builds. The installer requires a live, rooted
Magisk session. The module was developed with Magisk 30.7.

| Device | Codename | SoC | Required Android and vendor fingerprint |
| --- | --- | --- | --- |
| 2024 onn 4K Pro | SNA | Amlogic S905X4 | `onn/jarvis/SNA:14/URO4.260304.092/16202347:user/release-keys` |
| onn 4K Streaming Box | YOC | Amlogic S905Y4 | `onn/onn_4k_gtv/YOC:14/URO4.260304.092/16202347:user/release-keys` |

The installer also checks where Android resolves its audio policy and whether the file matches the
tested stock SHA-256. It recognizes the exact DTS-HD overlay installed by the previous split release
or this module for upgrades. On SNA it also checks the original and generated audio library hashes.
A different device, ROM, or unrecognized audio binary causes the installer to abort. The boot scripts repeat the device and ROM checks, so
a firmware update can leave the module installed without applying its settings.

## Install

1. Build the ZIP below or download a published build from [GitHub Releases](../../releases). The same ZIP supports SNA and YOC.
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
| Allows the existing Amlogic TrueHD passthrough routine in native Auto on SNA | The patched HAL selects passthrough for raw TrueHD on HDMI when the sink supports Dolby TrueHD or MAT. The original routing handles other formats and unsupported HDMI sinks. Android retains control of its surround setting. |
| Packs raw DTS-HD into IEC 61937 type IV in native Auto on SNA | Applies to raw DTS-HD with a 48 kHz DTS core on an HDMI-only route when the sink advertises DTS-HD. The firmware handles core DTS, already-packed streams, unsupported sinks, and frame layouts outside the patch. |
| Sets the Amlogic HDMI output mode to BYPASS via `hdmi_format=6` on YOC | The YOC-only helper applies Bypass once after the module's audio-service restart. Choosing **Never use surround sound** allows PCM. |
| Adds `AUDIO_FORMAT_DTS_HD` to the HDMI device and surround formats, plus a 5.1/7.1 direct-output profile at 48, 96, and 192 kHz. Adds `AUDIO_FORMAT_DOLBY_TRUEHD` to the HDMI device and surround formats. | The installer generates a patched copy of the device's stock audio policy. After boot the module waits for a compatible HDMI sink and for playback to be idle, bind-mounts that copy, then restarts Android's audio service once. |

The audio policy overlay stays active for the current boot. Reboot after switching to a different HDMI
audio sink. On YOC, changing Android's surround settings can override BYPASS until the next reboot.
Magisk loads the generated files through bind mounts. The installer generates the SNA HAL and
DTS-HD packetizer from the device's verified stock libraries. Disable the module and reboot to
reload the stock audio libraries and policy.

Plex stores its **Next Player** preference separately. Set that in Plex under **Settings →
Player Experience**. Kodi's audio offsets also live in Kodi or its add-ons.

## 2024 onn 4K Pro (SNA) playback results

- Plex with **Next Player → Off** sent DTS-HD MA and TrueHD 6.1 over HDMI to a Yamaha RX-V571
  with native Auto selected.
- Direct AudioTrack checks covered DTS-HD High Resolution, DTS core, DTS-ES, DTS 96/24,
  and the DTS core fallback through the raw DTS-HD profile.
- Kodi 21.2 with its IEC packer previously passed both TrueHD and DTS-HD MA to the same receiver.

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
policy, audio HAL, and vendor properties. The bind mounts and YOC's runtime HDMI BYPASS setting
expire at reboot. There is no partition backup or recovery image to restore.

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

The firmware-specific DTS-HD packetizer source is in [src/dts_hd](src/dts_hd). The build
uses byte deltas over the verified firmware libraries and does not include the vendor binaries.
