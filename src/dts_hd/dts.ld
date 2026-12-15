SECTIONS {
  .payload ONN_PAYLOAD : ALIGN(4) {
    *(.text .text.*)
    *(.rodata .rodata.*)
  }
  /DISCARD/ : { *(.ARM.exidx*) *(.ARM.extab*) *(.comment) *(.note*) }
}
