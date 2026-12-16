#!/usr/bin/env python3
"""Build the firmware-specific Thumb patches against the verified YOC blobs."""
from hashlib import sha256
from pathlib import Path
from struct import pack, pack_into, unpack_from
from sys import argv

from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB
from elftools.elf.elffile import ELFFile
from keystone import Ks, KS_ARCH_ARM, KS_MODE_THUMB

PAGE = 4096
PAYLOAD_OFFSET = 0x200
ARM = Ks(KS_ARCH_ARM, KS_MODE_THUMB)

# Firmware-native addresses, before ASLR.
HAL_BASE = 0x127000
DECODER_BASE = 0x14000
TRUEHD_HAL_SHA = '136bc6592ea94e8a6beaa7287c325e25af077a1557ea36887a5948f15d009b4a'
DECODER_SHA = 'a315dabe05956610f40b2b3b7cdb2fc1c22244b2783bc3c516380dbbb2ceccb5'


HAL_CALL_1 = '7df05cef'
HAL_CALL_2 = '7df074e8'
DEC_CALL = '4a46a847'
DEC_FORMAT = '4ff03060'
DEC_CARRIER = '6366c4e91721'


def align_page(value):
    return (value + PAGE - 1) & ~(PAGE - 1)


def thumb_instruction(kind, pc, target):
    encoded = bytes(ARM.asm(f'{kind} {target:#x}', pc)[0])
    instruction = next(Cs(CS_ARCH_ARM, CS_MODE_THUMB).disasm(encoded, pc))
    if len(encoded) != 4 or int(instruction.op_str[1:], 16) != target:
        raise ValueError(f'Unexpected {kind} encoding at {pc:#x}')
    return encoded


def patch_library(source, expected_hash, payload_file, base, hooks, arm_calls=()):
    source_bytes = bytearray(source.read_bytes())
    if sha256(source_bytes).hexdigest() != expected_hash:
        raise ValueError(f'Unexpected {source.name} hash')

    with payload_file.open('rb') as file:
        payload_elf = ELFFile(file)
        payload_section = payload_elf.get_section_by_name('.payload')
        payload = bytearray(payload_section.data())
        symbols = {
            symbol.name: symbol['st_value'] & ~1
            for symbol in payload_elf.get_section_by_name('.symtab').iter_symbols()
        }
    if payload_section['sh_addr'] != base + PAYLOAD_OFFSET:
        raise ValueError(f'Unexpected address in {payload_file}')
    for name, target in arm_calls:
        pc = symbols[name]
        offset = pc - (base + PAYLOAD_OFFSET)
        if payload[offset:offset + 4] != bytes.fromhex('aff30080'):
            raise ValueError(f'Missing ARM-call placeholder {name}')
        payload[offset:offset + 4] = thumb_instruction('blx', pc, target)

    # Add an RX segment with a relocated program header table. This gives
    # the code its own pages, with all original code/data VAs and offsets
    # retained. PT_PHDR points inside the new mapped segment.
    phoff = unpack_from('<I', source_bytes, 0x1c)[0]
    entsize, count = unpack_from('<HH', source_bytes, 0x2a)
    if entsize != 32 or (count + 1) * entsize > PAYLOAD_OFFSET:
        raise ValueError('Unexpected ELF program header sizes')
    headers = [list(unpack_from('<8I', source_bytes, phoff + n * entsize))
               for n in range(count)]
    loads = [header for header in headers if header[0] == 1]
    if align_page(max(header[2] + header[5] for header in loads)) != base:
        raise ValueError('Unexpected end of existing load segments')

    for pc, name, expected in hooks:
        load = next(header for header in loads if header[2] <= pc < header[2] + header[4])
        offset = pc - load[2] + load[1]
        old = bytes.fromhex(expected)
        if source_bytes[offset:offset + len(old)] != old:
            raise ValueError(f'Unexpected original bytes at {pc:#x}')
        target = symbols[name]
        instruction = thumb_instruction('bl', pc, target)
        source_bytes[offset:offset + len(old)] = instruction + b'\x00\xbf' * ((len(old) - 4) // 2)

    new_offset = align_page(len(source_bytes))
    table_size = (count + 1) * entsize
    segment_size = PAYLOAD_OFFSET + len(payload)
    phdr = next(header for header in headers if header[0] == 6)
    phdr[1:6] = [new_offset, base, base, table_size, table_size]
    headers.append([1, new_offset, base, base, segment_size, segment_size, 5, PAGE])
    source_bytes += b'\0' * (new_offset - len(source_bytes))
    source_bytes += b''.join(pack('<8I', *header) for header in headers)
    source_bytes += b'\0' * (PAYLOAD_OFFSET - table_size)
    source_bytes += payload
    pack_into('<I', source_bytes, 0x1c, new_offset)
    pack_into('<H', source_bytes, 0x2c, count + 1)
    return source_bytes


def main(directory):
    hal = patch_library(
        directory / 'audio.primary.amlogic.auto-truehd.so', TRUEHD_HAL_SHA,
        directory / 'hal_payload.elf', HAL_BASE,
        [(0xb561e, 'hal_pcm_route', 'd4f84806'),
         (0x8da42, 'hal_pcm_writer', 'c8f86c13'),
         (0xa0c70, 'hal_pcm_companion', 'd6f89401'),
         (0x87ccc, 'hal_manual_formats', '0a68b2f1306f'),
         (0x88086, 'hal_dts_hd_available', 'd9f8c806'),
         (0x883e2, 'hal_missing_rates', '7a447b44'),
         (0x9f974, 'hal_decoder_gate', HAL_CALL_1),
         (0xa0746, 'hal_decoder_gate', HAL_CALL_2),
         (0x9f72c, 'hal_refresh_dts_handle', '20680028')],
        [('original_decoder_call', 0x11d830), ('original_spdif_close', 0x11ac20)],
    )
    decoder = patch_library(
        directory / 'libamladecs.so', DECODER_SHA,
        directory / 'decoder_payload.elf', DECODER_BASE,
        [(0x732a, 'decoder_dispatch', DEC_CALL),
         (0x7490, 'decoder_burst_format', DEC_FORMAT),
         (0x74c4, 'decoder_burst_carrier', DEC_CARRIER)],
    )
    for name, data in [('audio.primary.amlogic.dts-hd.so', hal), ('libamladecs.dts-hd.so', decoder)]:
        (directory / name).write_bytes(data)
        print(sha256(data).hexdigest(), name)


if __name__ == '__main__':
    main(Path(argv[1]))
