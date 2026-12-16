.syntax unified
.thumb
.section .text.entry,"ax",%progbits
.global yoc_entry
.thumb_func
yoc_entry:
    push.w {r0-r3,r12,lr}
    bl yoc_mat
    cmp r0,#0
    blt stock
    str r0,[sp]
    pop.w {r0-r3,r12,pc}
stock:
    pop.w {r0-r3,r12,lr}
    push {r4-r7,lr}
    sub sp,#28
    b.w old_process
