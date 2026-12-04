ENTRY(start)

SECTIONS
{
    . = 0x7C00;

    .boot : { *(.boot) }

    . = 0x7E00;

    .text   : { *(.text) *(.text.*) }
    .rodata : { *(.rodata) *(.rodata.*) }
    .data   : { *(.data)   *(.data.*)   }
    .bss    : {
        __bss_start = .;
        *(.bss)
        *(.bss.*)
        *(COMMON)
        __bss_end = .;
    }

    . = ALIGN(16);
    __kernel_end = .;    

    ASSERT(__kernel_end <= 0x80000, "Kernel exceeds memory before EBDA")            

    /DISCARD/ : {
    *(.eh_frame)
    *(.eh_frame_hdr)
    *(.eh_frame.*)
    *(.comment)
    *(.note.*)
    *(.note.GNU-stack)
    *(.rel.eh_frame)
    *(.rela.eh_frame)
    *(.rel.eh_frame_hdr)
    *(.rela.eh_frame_hdr)
    }
}