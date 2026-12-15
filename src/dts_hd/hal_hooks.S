.syntax unified
.thumb
.text

/* Both call sites hold the per-stream decoder lock. sb is the output stream.
   Byte 0x226 is padding in the SNA libamladecs SoftDCA instance. */
.global hal_decoder_gate
.thumb_func
hal_decoder_gate:
    push.w {r0-r3, r12, lr}
    ldr.w r1, [sb, #0x138]
    cmp.w r1, #0x0c000000
    bne 2f
    ldr.w r1, [sb, #0x218]
    cmp.w r1, #0x0c000000
    bne 2f
    ldr.w r2, [sb, #0x168]
    ldr.w r1, [r2, #0x6c4]    /* software DTS decoder */
    cbz r1, 2f
    movs r3, #0
    ldr.w r1, [r2, #0x194]    /* digital output mode */
    subs r1, #5              /* Auto (5) or Bypass (6) */
    cmp r1, #1
    bhi 1f
    ldr.w r1, [r2, #0x2dc]    /* active output device mask */
    cmp.w r1, #0x400
    bne 1f
    ldr.w r1, [r2, #0x364]    /* HDMI sink format */
    cmp.w r1, #0x0c000000
    bne 1f
    ldr.w r1, [r2, #0x370]    /* optical format used for raw writes */
    cmp.w r1, #0x0c000000
    bne 1f
    ldrb.w r1, [sb, #0x21c]   /* dual output */
    cbnz r1, 1f
    movs r3, #1
1:
    strb.w r3, [r0, #0x226]
2:
    pop.w {r0-r3, r12, lr}
    push {r3, lr}
.global original_decoder_call
original_decoder_call:
    nop.w
    pop {r3, pc}

/* The stock SPDIF handle is keyed by stream and is reused. Reopen it if
   a raw DTS-HD stream switches between core and type IV bursts. */
.global hal_refresh_dts_handle
.thumb_func
hal_refresh_dts_handle:
    push {r3, lr}
    ldr r0, [r4]
    cbz r0, 1f
    ldr.w r1, [r6, #0x138]
    cmp.w r1, #0x0c000000
    bne 1f
    ldr r1, [r5]
    cmp.w r1, #0x0d000000
    bne 1f
    ldr r1, [r5, #4]
    ldr r2, [r0, #8]
    cmp r1, r2
    beq 1f
.global original_spdif_close
original_spdif_close:
    nop.w
    movs r0, #0
    str r0, [r4]
1:
    cmp r0, #0
    pop {r3, pc}

/* get_hdmi_sink_cap_new has already searched the HDMI descriptor table.
   For an absent DTS, DTS-HD or MAT/TrueHD entry, do not invent fallback
   sampling rates. Android can request these even for an unsupported sink
   if a manual preference was saved on a different HDMI device.
   The displaced pair of PC-relative adds used 0x883e6 and 0x883e8.
   The Thumb return address in lr is 0x883e7. */
.global hal_missing_rates
.thumb_func
hal_missing_rates:
    add r2, lr
    subs r2, #1
    add r3, lr
    adds r3, #1
    cmp.w r7, #0x0b000000
    beq 1f
    cmp.w r7, #0x0c000000
    beq 1f
    cmp.w r7, #0x24000000
    bne 2f
1:
    adds r3, #17  /* terminating NUL of "32000|44100|48000" */
2:
    bx lr

/* The vendor reaches this test only after finding a DTS-HD descriptor.
   The SNA packetizer also accepts raw frames with the software DTS path. */
.global hal_dts_hd_available
.thumb_func
hal_dts_hd_available:
    ldr.w r0, [sb, #0x6c8]
    cbnz r0, 1f
    ldr.w r0, [sb, #0x6c4]
1:
    bx lr

/* update_hdmi_manual_sink_cap has already applied the AC-3, E-AC-3 and
   JOC choices. Filter the actual HDMI descriptors against Android's list.
   The stock tail synthesized DTS descriptors and recognized only MAT (19)
   for the MAT descriptor. Android's TrueHD switch sends TrueHD (14).
   r0 points to the sink, r1 to 32 eight-byte manual format entries.
   Finish the function using its original {r4, lr} stack frame. */
.global hal_manual_formats
.thumb_func
hal_manual_formats:
    movs r2, #32
    movs r3, #0
1:
    ldr r4, [r1], #8
    cmp.w r4, #0x0b000000       /* DTS */
    it eq
    orreq r3, r3, #1
    cmp.w r4, #0x0c000000       /* DTS-HD */
    it eq
    orreq r3, r3, #2
    cmp.w r4, #0x0e000000       /* Dolby TrueHD */
    it ne
    cmpne.w r4, #0x24000000     /* Dolby MAT */
    it eq
    orreq r3, r3, #4
    subs r2, #1
    bne 1b

    /* Only clear unselected capabilities. Never create a descriptor. */
    tst r3, #1
    it eq
    strbeq.w r2, [r0, #0x54]
    tst r3, #2
    it eq
    strbeq.w r2, [r0, #0x74]
    tst r3, #4
    itt eq
    strbeq.w r2, [r0, #0xd4]
    strbeq.w r2, [r0, #0xed]
    pop {r4, pc}

/* The firmware has two PCM outputs. Route multichannel samples to
   HDMI and use the stereo companion configuration for the local DAC.
   Only change the inputs to these two comparisons. Leave both the
   saved stream mode and the device mode untouched. */
.global hal_pcm_route
.thumb_func
hal_pcm_route:
    ldr.w r0, [r4, #0x648]
    mov r1, r4
    b pcm_check

.global hal_pcm_companion
.thumb_func
hal_pcm_companion:
    ldr.w r0, [r6, #0x194]
    mov r1, r5
pcm_check:
    cmp r0, #5
    bne 1f
    ldr.w r2, [r1, #0x168]
    cbz r2, 1f
    ldr.w r3, [r2, #0x2dc]
    cmp.w r3, #0x400
    bne 1f
    ldr.w r3, [r2, #0x364]
    cmp r3, #1
    bne 1f
    ldr.w r3, [r1, #0x218]
    cmp r3, #1
    bne 1f
    ldr.w r1, [r1, #0x140]
    cmp r1, #2
    bls 1f
    ldr.w r3, [r2, #0x36c]
    cmp r3, r1
    blo 1f
    movs r0, #6
1:
    bx lr

/* After resolving the PCM channel limit, keep the HDMI-only stream
   on a PCM writer without requesting optical AC-3. */
.global hal_pcm_writer
.thumb_func
hal_pcm_writer:
    str.w r1, [r8, #0x36c]
    cmp r4, #1
    bne 1f
    ldr.w r0, [r8, #0x194]
    cmp r0, #5
    bne 1f
    ldr.w r0, [r8, #0x2dc]
    cmp.w r0, #0x400
    bne 1f
    ldr.w r0, [sb, #0x218]
    cmp r0, #1
    bne 1f
    ldr.w r0, [sb, #0x140]
    cmp r0, #2
    bls 1f
    cmp r0, r1
    bhi 1f
    str.w r4, [r8, #0x370]
1:
    bx lr
