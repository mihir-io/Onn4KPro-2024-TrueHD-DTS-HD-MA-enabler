# YOC verification and next session

These are development builds. Broader regression testing is pending. No SNA hardware was used to validate this port.

## Tested configuration

YOC Android 14 URO4.260304.092 build 16202347, Magisk, TrueHD/DTS-HD MA v2.6.1-yoc.3 and Audio Bypass v1.0.7-yoc.1. Plex 2026.24.0 used HDMI passthrough, Next Player Off and Force Direct Play On. The receiver advertised MAT, DTS-HD and multichannel PCM. The optional watchdog stayed off.

| Check | Observation |
| --- | --- |
| Automatic | The running HAL reported Auto. The saved Bypass preference and live override were both cleared. |
| Passthrough | The running HAL reported Bypass. An ordinary Auto request left it in Bypass without a timer. Switching Android's codec policy to Manual and back also preserved Bypass. |
| TrueHD 7.1, 48 kHz | HDMI type 12 rate 7 in both modes. The receiver locked to TrueHD. Playback survived repeated seeks, including the point that had crashed the earlier test build. |
| DTS-HD MA 5.1, 48 kHz | HDMI type 267 rate 7. The receiver confirmed DTS-HD Master Audio and clear synchronized sound in both modes. |
| File-specific playback issue | One 1080p H.264 file with DTS-HD failed in Plex during video format setup, before an audio track opened. Turning subtitles off had no effect. The frame-rate check rejected a value despite a valid 24000/1001 main stream. The exact input is unknown. |
| HEVC session close | One video decoder error while leaving the player. Playback resumed past that point. The audio process stayed up. |

A matched TrueHD replay from 46:25 showed a slight picture delay in both modes. Settled Android compositor samples had a 29.8 ms median presentation offset in each run and about 41.7 ms between frames. These are Android measurements only. TV processing is a hypothesis. No lip-sync offset was applied.

Both installers rejected simulated SNA identifiers. The installed pair booted together. The active module files matched the local ZIP payloads. Offline checks passed for both decoder deltas, 399 complete FFmpeg reference bursts, variable timing, resynchronization, six invalid-state recovery cases, 31 preserved decoder paths and four emulated ARM bursts. HDMI tests covered 128 format combinations, 216 packetizer cases and 648 PCM cases. Bypass passed 322 emulated mode cases per HAL image.

## Before considering a release

- [ ] Test stock, native Auto alone, Bypass alone and the installed pair. Check fresh install, upgrade, disable, removal and reboot in each saved mode.
- [ ] Repeat with a lossless receiver, a TV with no DTS support and a PCM-only sink. Verify the reported format list updates on hotplug and respects actual sink capabilities.
- [ ] In both modes compare Manual with all switches off against None. Check AC-3 only, DD+ only, TrueHD enabled and disabled, DTS core only, DTS-HD only, both and neither. Verify silence never replaces a working fallback.
- [ ] Record Plex Direct Play, Direct Stream and transcode decisions with Force Direct Play on and off. Compare receiver format, channel count and audible output for TrueHD, DTS-HD MA, core DTS, DTS-ES, DTS Express, AC-3, E-AC-3 and multichannel PCM sources. Include unusual sample rates.
- [ ] Check all five picker choices, saved Manual switches, permission persistence and hook release. Exercise watchdog off, enabled intervals, standby and explicit mode changes.
- [ ] Test TV power, HDMI disconnect and reconnect, sleep and wake, audio service restart, seek, pause, resume, switching tracks and long sessions. Retest lip sync with controlled TV processing and investigate the two playback issues separately.
