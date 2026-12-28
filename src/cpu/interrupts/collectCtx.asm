bits 32

section .text

extern universal_handler
extern KERNEL_DATA_SELECTOR

global collect_ctx
global collect_ctx_noerr


collect_ctx_noerr:
    push dword [esp]
    mov  dword [esp + 4], 0

collect_ctx:
    and dword [esp], 0x000000FF

    push ds
    push es
    push fs
    push gs
    pusha

    cld
    mov ax, KERNEL_DATA_SELECTOR
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax

    mov  ebx, esp
    and  esp, 0xFFFFFFF0
    sub  esp, 12
    push ebx
    call universal_handler
    pop  esp

    popa
    pop gs
    pop fs
    pop es
    pop ds

    add esp, 8
    iret

