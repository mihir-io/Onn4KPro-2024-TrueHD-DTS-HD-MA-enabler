# YOC TrueHD and DTS-HD MA

**Test build v2.6.1-yoc.3. No release.** This directory targets the onn. 4K Streaming Box (YOC, AMLS905Y4) on Android 14 URO4.260304.092 build 16202347. The repository root still contains the existing release sources. Run the commands below from `yoc/`.

The YOC uses a different audio path from the Pro. Native Automatic now handles supported HDMI lossless streams without a Passthrough helper or watchdog. The module applies a firmware-specific policy, HAL and decoder overlay through Magisk. It retains the old module ID for in-place replacement. Android Manual filtering and multichannel PCM routing have been ported. The [hardware test matrix](TESTING.md) is still incomplete.

- The direct 48 kHz TrueHD path reassembles raw units and wraps them in MAT for HDMI. The input clock varies across commercial recordings. The packetizer accounts for that timing and validates its state across partial writes and seeks. Other rates follow the previous path.
- DTS-HD output is gated on HDMI route, sink capabilities and current mode. The policy uses dynamic HDMI profiles. The one-shot `ManualFormats` helper refreshes Android format choices after audio startup.
- The separate [YOC Audio Bypass project](https://github.com/mihir-io/Onn4K-AudioBypass/tree/yoc-testing/yoc) owns the picker, preference hook, optional watchdog and SetParam. It is optional for native Automatic.

## Build

Use Python 3, a JDK and a D8 or R8 JAR. The module carries verified deltas. Packaging needs no firmware dump.

```sh
python build.py --d8-jar /path/to/r8.jar
```

The local ZIP is created under `build/`. Install only on the matching rooted YOC via Magisk. For a native Auto upgrade, disable Audio Bypass first and reboot so its HAL overlay is absent. Keep HDMI connected and let initialization finish before starting playback. Disable both modules and reboot for stock audio.

## Reproduce the decoder checks

See [DTS and HDMI sources](src/dts_hd/README.md) for the first stage, including the HDMI emulator test. Use private copies of the matching firmware and keep all generated libraries outside Git.

The MAT build uses Zig 0.15.2, pyelftools and Keystone. The ARM checks also use Unicorn and Capstone. Set `INPUTS` to a scratch directory. Put the first-stage `libamladecs.dts-hd.so` under `generated/libamladecs.so` and the original decoder under `stock/libamladecs.so`. Use FFmpeg with TrueHD encoding and SPDIF muxing to make an eight-second synthetic 48 kHz reference.

```sh
mkdir -p "$INPUTS/local-test"
ffmpeg -f lavfi -i 'anoisesrc=color=pink:sample_rate=48000:amplitude=0.001:duration=8:seed=42' -ac 6 -c:a truehd -strict -2 -f truehd "$INPUTS/local-test/test.thd"
ffmpeg -f truehd -i "$INPUTS/local-test/test.thd" -c:a copy -f spdif "$INPUTS/local-test/ref.spdif"
python mat/build_mat.py "$INPUTS" /path/to/zig
python mat/test_arm.py "$INPUTS"
python mat/test_variable.py "$INPUTS"
python mat/test_resync.py "$INPUTS"
python mat/verify_decoder.py "$INPUTS"
```

The reference comparison follows the [FFmpeg TrueHD SPDIF muxer](https://www.ffmpeg.org/doxygen/trunk/spdifenc_8c_source.html). The verifier checks both packaged decoder deltas against the freshly built candidate.
