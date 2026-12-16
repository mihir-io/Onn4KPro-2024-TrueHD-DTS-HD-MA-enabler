/*
 * DTS-HD type IV encapsulation for the SNA URO4.260304.092 libamladecs.
 * The vendor parser supplies an access unit beginning with a 16-bit BE DTS
 * core. Keep the original decoder path for other layouts. The IEC 60958
 * carrier runs at 192 kHz with eight 16-bit channels.
 */
typedef __UINT8_TYPE__ u8;
typedef __UINT16_TYPE__ u16;
typedef __UINT32_TYPE__ u32;

enum {
    output_pcm = 0x0c,
    output_iec = 0x54,
    pcm_size = 0x114,
    iec_size = 0x118,
    pcm_rate = 0x124,
    pcm_channels = 0x128,
    is_iec_input = 0x224,
    enable_dts_hd = 0x226,
    vendor_iec_capacity = 65536,
};

static unsigned read_bits(const u8 *bytes, unsigned offset, unsigned count)
{
    unsigned value = 0;
    for (unsigned bit = offset; bit < offset + count; ++bit)
        value = (value << 1) | ((bytes[bit >> 3] >> (7 - (bit & 7))) & 1);
    return value;
}

static unsigned read_be32(const u8 *bytes)
{
    return (unsigned)bytes[0] << 24 | (unsigned)bytes[1] << 16 |
           (unsigned)bytes[2] << 8 | bytes[3];
}

static void put_le16(u8 *bytes, unsigned value)
{
    bytes[0] = (u8)value;
    bytes[1] = (u8)(value >> 8);
}

unsigned dts_hd_burst(const u8 *frame, unsigned input_size, u8 *burst,
                      unsigned capacity, unsigned *samples)
{
    if (input_size < 10 || read_be32(frame) != 0x7ffe8001 ||
        ((frame[8] >> 2) & 15) != 13)
        return 0;

    unsigned core_bytes = 1 + read_bits(frame, 46, 14);
    unsigned core_samples = 32 * (1 + read_bits(frame, 39, 7));
    if (core_bytes < 10 || core_bytes > input_size ||
        (core_samples != 512 && core_samples != 1024))
        return 0;

    /* DTS extensions begin on a 32-bit boundary after the core frame. */
    unsigned offset = (core_bytes + 3) & ~3u;
    if (input_size < offset + 10 || read_be32(frame + offset) != 0x64582025)
        return 0;

    do {
        const u8 *extension = frame + offset;
        unsigned wide_header = read_bits(extension, 42, 1);
        unsigned header_bits = wide_header ? 12 : 8;
        unsigned header_bytes = 1 + read_bits(extension, 43, header_bits);
        unsigned extension_bytes = 1 + read_bits(extension, 43 + header_bits,
                                                 wide_header ? 20 : 16);
        if (header_bytes < 10 || extension_bytes < header_bytes ||
            extension_bytes > input_size - offset)
            return 0;
        offset += extension_bytes;
    } while (input_size - offset >= 10 && read_be32(frame + offset) == 0x64582025);

    /* The wrapper rounds a frame up to an even byte count when reading. */
    if (input_size - offset > 1)
        return 0;

    unsigned burst_bytes = core_samples * 64;
    if (burst_bytes > capacity)
        return 0;

    /* A full type IV burst can carry the core alone when an extension
       exceeds the carrier's payload capacity. This keeps the link locked. */
    unsigned payload = offset;
    if (payload + 20 > burst_bytes || ((payload + 35) & ~15u) - 8 > 65535)
        payload = core_bytes;

    unsigned payload_length = ((payload + 35) & ~15u) - 8;
    if (payload_length + 8 > burst_bytes)
        return 0;

    unsigned subtype = core_samples == 512 ? 4 : 5;
    put_le16(burst, 0xf872);
    put_le16(burst + 2, 0x4e1f);
    put_le16(burst + 4, (subtype << 8) | 0x11);
    put_le16(burst + 6, payload_length);
    put_le16(burst + 8, 0x0100);
    put_le16(burst + 10, 0);
    put_le16(burst + 12, 0);
    put_le16(burst + 14, 0);
    put_le16(burst + 16, 0xfefe);
    put_le16(burst + 18, payload);

    unsigned byte = 0;
    for (; byte + 1 < payload; byte += 2) {
        burst[20 + byte] = frame[byte + 1];
        burst[21 + byte] = frame[byte];
    }
    if (byte != payload) {
        burst[20 + byte] = 0;
        burst[21 + byte] = frame[byte];
        byte += 2;
    }
    for (unsigned i = 20 + byte; i < burst_bytes; ++i)
        burst[i] = 0;

    *samples = core_samples;
    return burst_bytes;
}

/* Called in place of one SoftDCA process call, with the same framed input.
   Keep the silent PCM timing buffer the stock passthrough decoder supplies. */
unsigned try_dts_hd_frame(u8 *decoder, const u8 *input, unsigned size)
{
    if (!decoder[enable_dts_hd] || decoder[is_iec_input] || !size)
        return 0;

    u8 *burst = *(u8 **)(decoder + output_iec);
    u8 *pcm = *(u8 **)(decoder + output_pcm);
    if (!burst || !pcm)
        return 0;

    unsigned samples;
    unsigned bytes = dts_hd_burst(input, size, burst, vendor_iec_capacity, &samples);
    if (!bytes)
        return 0;

    unsigned silent_bytes = samples * 4;
    for (unsigned i = 0; i < silent_bytes; ++i)
        pcm[i] = 0;

    *(u32 *)(decoder + pcm_size) = silent_bytes;
    *(u32 *)(decoder + iec_size) = bytes;
    *(u32 *)(decoder + pcm_rate) = 48000;
    *(u32 *)(decoder + pcm_channels) = 2;
    return size;
}
