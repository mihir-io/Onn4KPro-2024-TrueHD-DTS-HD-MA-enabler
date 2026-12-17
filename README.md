# TrueHD and DTS-HD MA for onn 4K

One Magisk module for HDMI passthrough on the 2024 onn 4K Pro and the onn 4K Streaming Box. It
enables the firmware's TrueHD path and adds TrueHD and DTS-HD to Android's surround settings.
On the 2024 Pro, the active HDMI connection and Android's format selection determine which
direct playback profiles apps can use.

## Changes since v2.4.1

On the **2024 Pro (SNA)**, the HDMI device and Android's Manual switches now
control DTS, DTS-HD and TrueHD availability. A saved DTS-HD switch no longer
makes a TV without DTS-HD appear capable of receiving it. Raw DTS-HD MA
packetization also works in Bypass on a compatible receiver.

**v2.6.0** keeps multichannel PCM available when all Manual switches are
off, filters fixed Dolby profiles on HDMI, and restores the Manual list
after the audio service restarts. The YOC audio paths are unchanged.

The [hardware results and regression checks](docs/sna-2.6.0.md) distinguish
the intermediate direct Yamaha tests from the final LG C5 tests. Both
rounds used the separate [Audio Bypass](https://github.com/mihir-io/Onn4K-AudioBypass)
**v1.0.2** local build. That module exposes Amlogic's stock Passthrough
option. It is optional for the TrueHD and DTS-HD module.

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
   to a TV, HDMI receiver or soundbar. The YOC policy loads after the HDMI connection advertises both
   DTS-HD and Dolby MAT. Use **Auto** for receiver detection. On SNA, choose
   **Manual** to restrict individual encoded formats.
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
| Packs raw DTS-HD into IEC 61937 type IV in Auto and Bypass on SNA | Applies to raw DTS-HD with a 48 kHz DTS core on an HDMI-only route when the sink advertises DTS-HD. The firmware handles core DTS, already-packed streams, unsupported sinks, and frame layouts outside the patch. |
| Sets the Amlogic HDMI output mode to BYPASS via `hdmi_format=6` on YOC | The YOC-only helper applies Bypass once after the module's audio-service restart. Choosing **Never use surround sound** allows PCM. |
| Negotiates direct audio profiles with the HDMI sink on SNA | Android uses its dynamic output profiles. The HAL returns no sample rates for missing DTS, DTS-HD or MAT/TrueHD descriptors, including when Android remembers a manual selection from another display. |
| Adds a fixed DTS-HD 5.1/7.1 direct profile and HDMI format list on YOC | This device retains the original policy and requires both DTS-HD and MAT at startup. |

The installer patches a copy of the verified audio policy. After boot the module waits for HDMI
and idle playback, mounts the generated files and restarts Android's audio service once.
On SNA, **Supported formats** reflects the HDMI device. Turning a supported format off under
**Manual** removes its dynamic playback profile. A player may need to reopen the stream to
pick up the change. Its decoder and the selected HDMI output mode determine the fallback.
On SNA, the HDMI route uses dynamic AC-3, DD+ and DD+ JOC profiles. The fixed
Dolby offload profiles remain available on the original non-HDMI routes.

The audio policy overlay stays active for the current boot. On the 2024 Pro, reopen playback
after changing the HDMI connection. On YOC, reboot after changing the HDMI sink. Changing
Android's surround settings on YOC can override BYPASS until the next reboot.
Magisk loads the generated files through bind mounts. The installer generates the SNA HAL and
DTS-HD packetizer from the device's verified stock libraries. Disable the module and reboot to
reload the stock audio libraries and policy.

Plex stores its **Next Player** preference separately. Set that in Plex under **Settings →
Player Experience**. Kodi's audio offsets also live in Kodi or its add-ons.

## 2024 onn 4K Pro (SNA) playback results

The following v2.6.0 results used Plex with HDMI passthrough and **Next Player
Off**, with the onn plugged into an LG C5. **Auto** and **Bypass** below
are the live Amlogic output modes. Android's format selection was **Manual**.

| Source | Android formats enabled | Auto | Bypass |
| --- | --- | --- | --- |
| DTS-HD MA 5.1 | All switches off | 5.1 PCM | 5.1 PCM |
| TrueHD 6.1 | All switches off | 5.1 PCM | 5.1 PCM |
| TrueHD 6.1 | AC-3 only | AC-3 | 5.1 PCM |
| TrueHD 6.1 | AC-3 and DD+ | DD+ | DD+ |
| TrueHD 6.1 | AC-3, DD+ and TrueHD | TrueHD | TrueHD |

All four all-off cases produced six channels at 48 kHz after reboot. Android's
separate **None** mode removes direct multichannel PCM profiles on this firmware.

Plex decoded DTS locally. With TrueHD disabled, **Force Direct Play Off**
allowed the server to convert the 6.1 track to lossy DD+ 5.1. With only AC-3
selected, Plex still accepted DD+ for local decoding. Auto encoded the PCM
as AC-3, while Bypass sent 5.1 PCM. With TrueHD enabled, turning off Force
Direct Play still allowed native TrueHD. See the [test report](docs/sna-2.6.0.md)
for the decoder, HDMI and receiver checks and limits of the results.

On SNA, the boot service reads the HDMI PCM capability after loading the audio
libraries. If the receiver accepts at least six PCM channels and the firmware
has no decoder override, the service sets `vendor.media.udc.output_ch=255`
for this boot. This selects a six-channel ceiling in the vendor Dolby decoder
and can affect other apps using that decoder. It does not cap direct TrueHD
or app-decoded PCM. Reboot after moving between stereo and multichannel sinks
to refresh this decoder setting. HDMI format detection still follows hot-plug.
After the audio service restarts, the SNA module refreshes Android's manual
HDMI profiles once in memory. In Automatic output mode it also sends the
saved Manual list back to the firmware. This keeps an empty list effective
on the first playback after boot. No extra watcher or companion module is
required. Magisk installs the SNA profile helper and removes the YOC Bypass
helper on this model.

### Earlier receiver results

The intermediate v2.5.0 build was tested directly into a Yamaha RX-V571.
The receiver confirmed clear DTS-HD MA and TrueHD in both Auto and Bypass.
With only DTS enabled, the same DTS-HD MA track fell back to core DTS.
The HDMI list updated on a powered cable swap in each direction. See the
[direct Yamaha matrix](docs/sna-2.6.0.md#v250-intermediate-tests-with-the-yamaha-connected-directly)
for those results. The final v2.6.0 build was tested directly into the C5.

Earlier builds on the direct Yamaha connection also covered these cases.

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

## Local SNA regression check

Run `sh tests/sna.sh DIR` with verified stock copies of
`audio_policy_configuration.xml`, `audio.primary.amlogic.so` and `libamladecs.so`
in `DIR`. Optional fixtures `legacy.xml`, `v241.xml`, `v241.so`, `v250.xml` and
`v250.so` exercise upgrades.
The test builds the policy and libraries in a temporary directory and compares their
hashes to the installer targets. Keep firmware copies outside the repository.

Run `sh tests/manual_formats.sh` with a JDK to check the SNA startup helper
against a simulated audio service. For ARM emulation, follow the
[build and test instructions](src/dts_hd/README.md#testing-hdmi-negotiation).

## Credits

[kushmint/ONN4k-Lossless-Audio](https://github.com/kushmint/ONN4k-Lossless-Audio)
provided the starting point for this module.
