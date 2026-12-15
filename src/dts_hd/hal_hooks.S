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
    cmp r1, #5
    bne 1f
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
