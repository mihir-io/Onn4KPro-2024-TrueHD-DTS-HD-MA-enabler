"""Run with Python, pyelftools, Unicorn, and a linked YOC hal_payload.elf."""

from itertools import product
from pathlib import Path
from struct import pack
from sys import argv

from elftools.elf.elffile import ELFFile
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB
from unicorn.arm_const import (
    UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R9,
    UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SP,
)


DTS = 0x0B000000
DTS_HD = 0x0C000000
TRUEHD = 0x0E000000
MAT = 0x24000000
SINK, LIST, STREAM, DECODER, STACK, STOP = range(0x200000, 0x206000, 0x1000)


def load_payload(path):
    arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
    with path.open("rb") as source:
        elf = ELFFile(source)
        section = elf.get_section_by_name(".payload")
        arm.mem_map(section["sh_addr"] & ~4095, 4096)
        arm.mem_write(section["sh_addr"], section.data())
        symbols = {sym.name: sym["st_value"] & ~1
                   for sym in elf.get_section_by_name(".symtab").iter_symbols()}
    arm.mem_map(SINK, STOP - SINK + 4096)
    return arm, symbols


def manual_formats(arm, symbols):
    # Include the last slot of the 32-entry list and both Android identifiers
    # for the MAT descriptor. Preserve all other descriptor bytes.
    for caps, selected in product(range(8), range(16)):
        start = bytearray([0x55] * 256)
        for bit, offset in ((1, 0x54), (2, 0x74), (4, 0xD4), (4, 0xED)):
            start[offset] = int(bool(caps & bit))
        expected = start.copy()
        for bit, offset in ((1, 0x54), (2, 0x74), (12, 0xD4), (12, 0xED)):
            if not selected & bit:
                expected[offset] = 0
        entries = bytearray(256)
        for index, bit, codec in ((0, 1, DTS), (1, 2, DTS_HD),
                                  (2, 4, TRUEHD), (31, 8, MAT)):
            if selected & bit:
                entries[index*8:index*8+4] = pack("<I", codec)
        arm.mem_write(SINK, bytes(start))
        arm.mem_write(LIST, bytes(entries))
        arm.mem_write(STACK, pack("<II", 0, STOP | 1))
        arm.reg_write(UC_ARM_REG_SP, STACK)
        arm.reg_write(UC_ARM_REG_R0, SINK)
        arm.reg_write(UC_ARM_REG_R1, LIST)
        arm.emu_start(symbols["hal_manual_formats"] | 1, STOP, count=1000)
        assert arm.reg_read(UC_ARM_REG_PC) == STOP
        assert arm.mem_read(SINK, 256) == expected, (caps, selected)
    print("128 manual HDMI descriptor and preference combinations passed")


def packetizer_modes(arm, symbols):
    # Stop at the vendor callback placeholder, before any vendor code.
    for mode, mask, sink, writer, dual in product(
            range(9), (0x400, 2, 0x402), (DTS, DTS_HD), (DTS, DTS_HD), (0, 1)):
        for offset, value in ((0x194, mode), (0x2DC, mask), (0x364, sink),
                              (0x370, writer), (0x6C4, 1)):
            arm.mem_write(SINK + offset, pack("<I", value))
        for offset, value in ((0x138, DTS_HD), (0x218, DTS_HD),
                              (0x168, SINK), (0x21C, dual)):
            arm.mem_write(STREAM + offset, pack("<I", value))
        arm.mem_write(DECODER + 0x226, b"\xff")
        arm.reg_write(UC_ARM_REG_SP, STACK + 0x800)
        arm.reg_write(UC_ARM_REG_LR, STOP | 1)
        arm.reg_write(UC_ARM_REG_R0, DECODER)
        arm.reg_write(UC_ARM_REG_R9, STREAM)
        end = symbols["original_decoder_call"]
        arm.emu_start(symbols["hal_decoder_gate"] | 1, end, count=100)
        assert arm.reg_read(UC_ARM_REG_PC) == end
        enabled = (mode in (5, 6) and mask == 0x400 and
                   sink == writer == DTS_HD and not dual)
        assert arm.mem_read(DECODER + 0x226, 1)[0] == int(enabled), (
            mode, mask, sink, writer, dual)
    print("216 packetizer mode, output and route combinations passed")


def pcm_routes(arm, symbols):
    # PCM16, 24/32-bit PCM, encoded input, stereo, mixed routes and
    # insufficient sink channel counts must be distinguished independently.
    cases = 0
    for mode, mask, sink, fmt, limit, channels in product(
            (0, 5, 6, 7), (0x400, 2, 0x402), (1, 0x0A000000),
            (1, 3, TRUEHD), (2, 6, 8), (2, 6, 8)):
        direct = (mode == 5 and mask == 0x400 and sink == fmt == 1 and
                  2 < channels <= limit)
        for offset, value in ((0x194, mode), (0x2DC, mask), (0x364, sink),
                              (0x36C, limit), (0x370, 0x09000000)):
            arm.mem_write(SINK + offset, pack("<I", value))
        for offset, value in ((0x648, mode), (0x168, SINK), (0x218, fmt),
                              (0x140, channels)):
            arm.mem_write(STREAM + offset, pack("<I", value))
        before = arm.mem_read(SINK, 0x400)
        stream = arm.mem_read(STREAM, 0x650)
        for entry in ("hal_pcm_route", "hal_pcm_companion", "hal_pcm_writer"):
            writer = entry == "hal_pcm_writer"
            for reg, value in ((UC_ARM_REG_R0, 0), (UC_ARM_REG_R1, limit),
                               (UC_ARM_REG_R4, sink if writer else STREAM),
                               (UC_ARM_REG_R5, STREAM), (UC_ARM_REG_R6, SINK),
                               (UC_ARM_REG_R8, SINK), (UC_ARM_REG_R9, STREAM),
                               (UC_ARM_REG_LR, STOP | 1)):
                arm.reg_write(reg, value)
            if writer:
                arm.mem_write(SINK + 0x36C, pack("<I", 0))
            arm.emu_start(symbols[entry] | 1, STOP, count=80)
            assert arm.reg_read(UC_ARM_REG_PC) == STOP
            if not writer:
                assert arm.reg_read(UC_ARM_REG_R0) == (6 if direct else mode)
            elif direct:
                before[0x370:0x374] = pack("<I", 1)
            assert arm.mem_read(SINK, 0x400) == before
            assert arm.mem_read(STREAM, 0x650) == stream
        cases += 1
    print(f"{cases} multichannel PCM route, companion and writer cases passed")


if __name__ == "__main__":
    machine, names = load_payload(Path(argv[1]))
    manual_formats(machine, names)
    packetizer_modes(machine, names)
    pcm_routes(machine, names)
