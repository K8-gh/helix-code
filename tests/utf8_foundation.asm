default rel

global main
extern helix_utf8_count

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
section .text
%endif

section .rodata
ascii_text:       db 'Helix'
utf8_two:         db 0xc3, 0xa9                         ; U+00E9
utf8_three:       db 0xe2, 0x82, 0xac                   ; U+20AC
utf8_four:        db 0xf0, 0x9f, 0x8c, 0x8d             ; U+1F30D
utf8_mixed:       db 'A', 0xc3, 0xa9, 0xf0, 0x9f, 0x8c, 0x8d
utf8_with_nul:    db 'A', 0x00, 'B'
overlong_two:     db 0xc0, 0x80
truncated_three:  db 0xe2, 0x82
surrogate:        db 0xed, 0xa0, 0x80
above_unicode:    db 0xf4, 0x90, 0x80, 0x80
stray_continuation: db 0x80
invalid_lead:     db 0xf5, 0x80, 0x80, 0x80

section .text

%macro CHECK_COUNT 3
    lea rdi, [rel %1]
    mov esi, %2
    call helix_utf8_count
    cmp rax, %3
    jne .failed
%endmacro

main:
    push rbp
    mov rbp, rsp
    CHECK_COUNT ascii_text, 5, 5
    CHECK_COUNT utf8_two, 2, 1
    CHECK_COUNT utf8_three, 3, 1
    CHECK_COUNT utf8_four, 4, 1
    CHECK_COUNT utf8_mixed, 7, 3
    CHECK_COUNT utf8_with_nul, 3, 3
    CHECK_COUNT overlong_two, 2, -1
    CHECK_COUNT truncated_three, 2, -1
    CHECK_COUNT surrogate, 3, -1
    CHECK_COUNT above_unicode, 4, -1
    CHECK_COUNT stray_continuation, 1, -1
    CHECK_COUNT invalid_lead, 4, -1
    xor edi, edi
    xor esi, esi
    call helix_utf8_count
    test rax, rax
    jne .failed
    xor edi, edi
    mov esi, 1
    call helix_utf8_count
    cmp rax, -1
    jne .failed
    xor eax, eax
    leave
    ret
.failed:
    mov eax, 1
    leave
    ret
