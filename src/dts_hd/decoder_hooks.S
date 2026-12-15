.syntax unified
.thumb
.text

/* r0 = decoder, r1 = access unit, sb = input bytes, r5 = SoftDCA callback. */
.global decoder_dispatch
.thumb_func
decoder_dispatch:
    mov r2, sb
    push.w {r0-r3, r12, lr}
    bl try_dts_hd_frame
    cbnz r0, 1f
    pop.w {r0-r3, r12, lr}
    bx r5
1:
    str r0, [sp]
    pop.w {r0-r3, r12, pc}

/* The stock wrapper labels every IEC burst as DTS core. Detect type IV. */
.global decoder_burst_format
.thumb_func
decoder_burst_format:
    mov.w r0, #0x0b000000
    ldrb.w r1, [r4, #0x226]
    cbz r1, 1f
    ldr r1, [r4, #0x54]
    ldr r2, [r1]
    movw r3, #0xf872
    movt r3, #0x4e1f
    cmp r2, r3
    bne 1f
    ldrb r1, [r1, #4]
    cmp r1, #0x11
    it eq
    moveq.w r0, #0x0c000000
1:
    bx lr

/* Keep the stock 48 kHz/2ch descriptor for DTS I-III. */
.global decoder_burst_carrier
.thumb_func
decoder_burst_carrier:
    push {r0}
    ldr r0, [r4, #0x50]
    cmp.w r0, #0x0c000000
    bne 1f
    movs r1, #8
    movw r3, #0xee00
    movt r3, #2
1:
    str r3, [r4, #0x64]
    strd r2, r1, [r4, #0x5c]
    pop {r0}
    bx lr
