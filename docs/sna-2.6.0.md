# SNA HDMI audio tests for v2.6.0

These tests cover the changes since v2.4.1 on the 2024 onn 4K Pro (SNA),
Google TV 14 build `URO4.260304.092` (`16202347`). Testing took place on
December 15, 2026. The direct Yamaha tests used the intermediate v2.5.0
build. The final v2.6.0 hardware tests used the **LG C5 as the HDMI sink**.

## Setup and interpretation

- The separate [Onn4K Audio Bypass](https://github.com/mihir-io/Onn4K-AudioBypass)
  module **v1.0.2**, local build, version code 3, was installed during both
  rounds. Its watchdog checks every ten seconds while Passthrough is selected.
  It leaves Automatic alone. The TrueHD module does not depend on Audio Bypass
  or run a watchdog. This matrix does not establish a separate v2.6.0 run
  with Audio Bypass uninstalled.
- Plex for Android TV used HDMI passthrough and **Next Player Off**. Allow
  Direct Play and Allow Direct Stream were enabled. Force Direct Play was
  turned off to allow server conversion when TrueHD was disabled.
- **Manual** refers to Android's surround format switches. **Auto** and
  **Bypass** in the tables refer to the live Amlogic output mode. On this
  firmware, Android's Manual selection can run through the Auto path with a
  restricted list. Amlogic's **Passthrough** option selects Bypass.
- **All off** means Manual with an empty list. Android's separate **None**
  setting removes the direct multichannel PCM profiles. The new tests did
  not try to override None.
- We compared Plex's playback decision and decoder, Android's direct playback
  profiles and AudioTrack, the live HAL mode, and the HDMI transmitter.
  Tables give the **HDMI output**. Receiver checks are called out separately.
  An app reporting passthrough or opening a particular AudioTrack by itself
  was insufficient to determine what reached HDMI.

## v2.6.0 with the onn connected directly to the C5

The TV reported PCM up to eight channels, AC-3, DD+ and MAT. Android
reported AC-3, DD+ and TrueHD as supported surround formats. The C5 did
not report DTS or DTS-HD. In every all-off test the enabled format list
was empty and all six Android switches were false.

| Plex source | Enabled formats in Android Manual | Native Auto over HDMI | Bypass over HDMI |
| --- | --- | --- | --- |
| DTS-HD MA 5.1 | All off | 5.1 PCM | 5.1 PCM |
| TrueHD 6.1 | All off | 5.1 PCM | 5.1 PCM |
| TrueHD 6.1 | AC-3 only | AC-3 | 5.1 PCM |
| TrueHD 6.1 | AC-3 and DD+ | DD+ | DD+ |
| TrueHD 6.1 | AC-3, DD+ and TrueHD | TrueHD | TrueHD |

The all-off cases were repeated after installing the final ZIP and rebooting.
All four runs showed PCM16 at 48 kHz, a six-channel AudioTrack, multichannel
LPCM on TDM-C and HDMI type 1 with six channels. The first play after reboot
was TrueHD with Auto and the previously saved empty list. No switch was
touched before playback. The earlier trial had exposed stale direct profiles
after the audio service restarted.

The listener confirmed clear, synchronized 5.1 PCM on the Yamaha RX-V571
for both Auto samples during development. The final Bypass format was
verified at the HDMI transmitter. The listener reported no audible problem
but did not independently check the receiver display on the last TrueHD
fallback run.

### Why the two sources took different paths

- **DTS-HD MA** used Plex's local DCA decoder. Six input channels became
  six PCM channels. The channel count alone cannot establish whether the
  decoder used the lossless extension or only the embedded DTS core.
- **TrueHD disabled** required server conversion on the tested Plex player.
  Plex reported no local TrueHD decoder. With Force Direct Play enabled,
  the earlier test retried playback without opening an audio track. With it
  disabled, the server delivered a lossy DD+ 5.1 conversion of the 6.1
  original. The onn decoded it to six PCM channels when DD+ was disabled.
  This preserves the server's channel count, without recovering the original
  lossless track.
- **AC-3 only** still gave the server a choice. Plex explicitly recognized
  AC-3 passthrough, rejected DD+ passthrough, and accepted local DD+
  decoding. The server delivered DD+ 5.1 in both modes. Auto encoded the
  resulting PCM as AC-3. Bypass sent the PCM directly. An Android format
  switch controls HDMI eligibility and cannot dictate the server's encoder.
- **TrueHD enabled** allowed native passthrough even with Force Direct Play
  off. Re-enabling the format restored the raw TrueHD path.

### Profile and startup checks

1. With all switches off, direct PCM remained available for stereo, 5.1 and
   7.1. The test did not find a direct 6.1 PCM profile. AC-3 alone, DD+
   alone, DD+ with JOC, and AC-3 with DD+ and TrueHD exposed the corresponding
   direct encoded profiles. The JOC check covered profile visibility only.
2. Fixed AC-3, E-AC-3 and JOC offload entries previously survived the
   manual filter. Comparing the old and new XML verified all original mix
   ports, three filtered HDMI copies and a change to only the HDMI route.
3. In the initial PCM trial HDMI sounded correct, but sending six channels
   to the companion stereo DAC repeatedly failed to open the device and
   disrupted timestamps. The corrected route opened the DAC at two channels
   and HDMI at six. Steady playback showed a stable clock and no repeat open
   failures in the captured log.
4. An HDMI endpoint hint alone still produced stereo from the Dolby decoder.
   With `vendor.media.udc.output_ch=255` alone, the decoder produced six
   channels. The module applies this volatile decoder limit at startup only
   for a sink advertising at least six PCM channels and no existing override.
   It can affect other apps using this decoder. Reboot after moving between
   stereo and multichannel sinks to refresh the limit.
5. On the initial reboot Android reported all switches off while direct
   profiles still offered AC-3, DD+ and TrueHD. Refreshing the framework alone
   let the HAL encode PCM to DD+. The final one-time refresh restores both
   Android's profiles and the vendor Manual restrictions in Automatic or
   Manual output mode. It leaves Passthrough selected when already saved.
   There are no writes to the saved format list. Forcing raw vendor Auto
   (`hdmi_format=5`) later can discard these restrictions.

## v2.5.0 intermediate tests with the Yamaha connected directly

The powered onn moved from the C5 to a Yamaha RX-V571 with HDMI out to
the C5. Android moved DTS and DTS-HD to Supported formats without a reboot
and retained the saved switches. Enabling them exposed direct profiles.
Automatic detection also produced a DTS-HD carrier on fresh playback.

| Source and format selection | Native Auto | Bypass |
| --- | --- | --- |
| DTS-HD MA, DTS and DTS-HD on | DTS-HD MA | DTS-HD MA |
| DTS-HD MA, only DTS-HD on | DTS-HD carrier | DTS-HD carrier |
| DTS-HD MA, only core DTS on | DTS core | DTS core |
| DTS-HD MA, both DTS switches off, Dolby enabled | DD+ | 5.1 PCM |
| DTS-HD MA, all off | Stereo PCM | 5.1 PCM |
| TrueHD enabled | TrueHD 6.1 | TrueHD 6.1 |
| TrueHD off, AC-3 and DD+ on | DD+ 5.1 | DD+ 5.1 |
| TrueHD off, only AC-3 on | AC-3 | DD+ 5.1 |
| TrueHD, all off | Stereo PCM | DD+ 5.1 |

The last two rows and the all-off DTS case describe the behavior that
motivated the v2.6.0 work. The direct Yamaha setup was not repeated with
v2.6.0. None also produced stereo PCM with the DD+ input on this receiver.

- With an earlier HAL, Plex opened raw DTS-HD in Bypass while the Yamaha
  received clear core DTS. Repeating the same scene with the revised
  packetizer gave clear DTS-HD MA. The receiver confirmed DTS-HD MA and
  TrueHD in both modes, including a Bypass DTS-HD MA replay after reboot.
- Direct AudioTrack samples in both modes produced DTS carriers for ordinary
  DTS, DTS-ES and DTS 96/24. DTS-HD High Resolution and a short DTS-HD MA
  sample with a DTS:X extension produced high-rate DTS-HD carriers. Core-only
  input in a DTS-HD track fell back to DTS. These transport checks do not
  establish extension decoding, object rendering or DTS Express support.
- Back on the C5, Android dropped both DTS profiles despite the saved DTS
  selections. With Dolby enabled, Plex sent TrueHD in both modes. For the
  DTS-HD MA sample the earlier C5 run produced DD+ in Auto and six-channel
  PCM in Bypass. Disabling and re-enabling TrueHD switched between server
  DD+ and direct TrueHD in both modes with Force Direct Play off.

## Local verification

- Stock SNA and prior policy fixtures, plus v2.4.1 and v2.5.0 HAL upgrade
  paths, generated the expected current hashes. The YOC fixture matched
  its earlier policy. No YOC hardware was available for this round.
- ARM emulation covered 128 descriptor and selection combinations, 216
  packetizer cases and 648 PCM routing cases. A separate local frame test
  matched all 337 complete DTS-HD MA access units to the FFmpeg reference
  bursts and rejected truncated and core-only input for normal handling.
- A mock of Android's audio service covered 36 startup combinations. The
  installation check verified separate SNA and YOC helpers. The active XML,
  HAL and DTS decoder matched the local build after reboot.

| Installed SNA component | SHA-256 |
| --- | --- |
| HDMI policy | `3e50378e48e15afee3597f498f0f3f9744561219add48ba55fabdc964cdcff52` |
| Audio HAL | `175f0d7c681af551f138f1f24bd3264a361809d987b8bb6854e87bf459890ad7` |
| DTS decoder | `a707a556a77839874aea7d7f2361e8404e31d8a54f90fcd7ad42dbffcfe9316c` |

For the local checks, see [regression tests](../README.md#local-sna-regression-check)
and [rebuilding the SNA patch](../src/dts_hd/README.md). Further hardware
coverage should include v2.6.0 directly into a DTS-HD receiver, stereo-only
HDMI, Dolby 7.1 decoding, JOC playback and other apps using the Dolby decoder.
