; Helix 0.13.0 UTF-8 scalar-count helper used by the text runtime.
; Internal ABI: pointer + byte length; return Unicode scalar count or -1.
; User-facing text syntax is implemented by src/helix_strings.inc.

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
section .text

default rel

global helix_utf8_count

; Count Unicode scalar values in a UTF-8 byte span.
; SysV x86-64: RDI=pointer, RSI=byte length.
; Win64:      RCX=pointer, RDX=byte length.
; RAX=count on valid UTF-8; RAX=-1 on malformed UTF-8 or null pointer
; with nonzero length. Embedded NUL is accepted as U+0000.
helix_utf8_count:
%ifidn __OUTPUT_FORMAT__, win64
    mov r8, rcx
    mov r9, rdx
%else
    mov r8, rdi
    mov r9, rsi
%endif
    xor r10d, r10d
    test r9, r9
    jz .valid
    test r8, r8
    jz .invalid

.next:
    test r9, r9
    jz .valid
    movzx eax, byte [r8]
    cmp eax, 0x7f
    jbe .one_byte
    cmp eax, 0xc2
    jb .invalid
    cmp eax, 0xdf
    jbe .two_bytes
    cmp eax, 0xef
    jbe .three_bytes
    cmp eax, 0xf4
    jbe .four_bytes
    jmp .invalid

.one_byte:
    inc r8
    dec r9
    inc r10
    jmp .next

.two_bytes:
    cmp r9, 2
    jb .invalid
    movzx edx, byte [r8+1]
    cmp edx, 0x80
    jb .invalid
    cmp edx, 0xbf
    ja .invalid
    add r8, 2
    sub r9, 2
    inc r10
    jmp .next

.three_bytes:
    cmp r9, 3
    jb .invalid
    movzx edx, byte [r8+1]
    cmp edx, 0x80
    jb .invalid
    cmp edx, 0xbf
    ja .invalid
    cmp al, 0xe0
    jne .three_not_e0
    cmp edx, 0xa0
    jb .invalid
    jmp .three_check_last
.three_not_e0:
    cmp al, 0xed
    jne .three_check_last
    cmp edx, 0x9f
    ja .invalid
.three_check_last:
    movzx ecx, byte [r8+2]
    cmp ecx, 0x80
    jb .invalid
    cmp ecx, 0xbf
    ja .invalid
    add r8, 3
    sub r9, 3
    inc r10
    jmp .next

.four_bytes:
    cmp r9, 4
    jb .invalid
    movzx edx, byte [r8+1]
    cmp edx, 0x80
    jb .invalid
    cmp edx, 0xbf
    ja .invalid
    cmp al, 0xf0
    jne .four_not_f0
    cmp edx, 0x90
    jb .invalid
    jmp .four_check_tail
.four_not_f0:
    cmp al, 0xf4
    jne .four_check_tail
    cmp edx, 0x8f
    ja .invalid
.four_check_tail:
    movzx ecx, byte [r8+2]
    cmp ecx, 0x80
    jb .invalid
    cmp ecx, 0xbf
    ja .invalid
    movzx r11d, byte [r8+3]
    cmp r11d, 0x80
    jb .invalid
    cmp r11d, 0xbf
    ja .invalid
    add r8, 4
    sub r9, 4
    inc r10
    jmp .next

.valid:
    mov rax, r10
    ret
.invalid:
    mov rax, -1
    ret
