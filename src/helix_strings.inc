; Helix 0.13.1 text runtime. Included by helix.asm and assembled into the NASM engine.
; Text is valid UTF-8 (U+0000 is rejected), length-delimited, and capped at 65,535 bytes.

%define HELIX_TEXT_MAX 65535
%define HELIX_TEXT_SLOT 65536
%define HELIX_MAX_VARIABLES 64

section .rodata
bi_text_length: db 'text_length',0
bi_text_bytes:  db 'text_bytes',0
bi_text_equal:  db 'text_equal',0
fmt_text_line:  db '%.*s',10,0

section .bss
text_names:             resb 2048
text_lengths:           resq 64
text_scalars:           resq 64
text_values:            resb 64*65536
text_count:             resq 1
text_saved_names:       resb 2048
text_saved_lengths:     resq 64
text_saved_scalars:     resq 64
text_saved_values:      resb 64*65536
text_saved_count:       resq 1
text_parse_dest:        resq 1
text_value_pointer:     resq 1
text_value_length:      resq 1
text_value_scalars:     resq 1
text_quote:             resb 1
text_saved_cursor:      resq 1
text_target_index:      resq 1
text_target_pointer:    resq 1
text_target_length:     resq 1
text_target_scalars:    resq 1
text_builtin_value:     resq 1
text_builtin_pointer:   resq 1
text_builtin_length:    resq 1
text_builtin_scalars:   resq 1
text_input_pointer:     resq 1
text_input_length:      resq 1
text_input_seen:        resb 1
text_arg_a:             resb 65536
text_arg_b:             resb 65536
text_temp:              resb 65536
input_pending_flag:     resb 1
input_pending_char:     resd 1

section .text

; Return pending stdin byte if present, otherwise call getchar().
helix_getchar:
    PROLOGUE
    cmp byte [input_pending_flag], 0
    je .read_real
    mov byte [input_pending_flag], 0
    mov eax, [input_pending_char]
    EPILOGUE
.read_real:
    call getchar
    EPILOGUE

; Find id_buffer in the text table. Return slot index or -1 in RAX.
lookup_text_variable:
    xor r10d, r10d
.loop:
    cmp r10, [text_count]
    jae .missing
    mov rax, r10
    shl rax, 5
    lea r11, [rel text_names]
    lea rdi, [r11 + rax]
    lea rsi, [rel id_buffer]
    mov ecx, 32
    cld
    repe cmpsb
    je .found
    inc r10
    jmp .loop
.found:
    mov rax, r10
    ret
.missing:
    mov rax, -1
    ret

; Parse a quoted literal into [text_parse_dest], decoding \n, \r, \t, \\, \", and \'.
; On return text_value_pointer/length/scalars describe the validated UTF-8 value.
parse_text_literal:
    PROLOGUE
    mov rsi, [cursor]
    mov al, [rsi]
    mov [text_quote], al
    inc rsi
    mov [cursor], rsi
    mov qword [text_value_length], 0
.decode:
    mov rsi, [cursor]
    mov al, [rsi]
    test al, al
    jz error_syntax
    cmp al, 10
    je error_syntax
    cmp al, 13
    je error_syntax
    cmp al, [text_quote]
    je .close_quote
    inc rsi
    mov [cursor], rsi
    cmp al, 92
    jne .append_byte
    mov al, [rsi]
    test al, al
    jz error_syntax
    cmp al, 10
    je error_syntax
    cmp al, 13
    je error_syntax
    inc rsi
    mov [cursor], rsi
    cmp al, 'n'
    je .escape_newline
    cmp al, 'r'
    je .escape_return
    cmp al, 't'
    je .escape_tab
    cmp al, 92
    je .append_byte
    cmp al, '"'
    je .append_byte
    cmp al, 39
    je .append_byte
    jmp error_syntax
.escape_newline:
    mov al, 10
    jmp .append_byte
.escape_return:
    mov al, 13
    jmp .append_byte
.escape_tab:
    mov al, 9
.append_byte:
    test al, al
    jz error_text
    mov rdx, [text_value_length]
    cmp rdx, HELIX_TEXT_MAX
    jae error_text
    mov rdi, [text_parse_dest]
    mov [rdi+rdx], al
    inc rdx
    mov [text_value_length], rdx
    jmp .decode
.close_quote:
    inc rsi
    mov [cursor], rsi
    mov rdi, [text_parse_dest]
    mov rsi, [text_value_length]
%ifdef WIN_BUILD
    mov rcx, rdi
    mov rdx, rsi
%endif
    call helix_utf8_count
    cmp rax, -1
    je error_utf8
    mov [text_value_scalars], rax
    mov rax, [text_parse_dest]
    mov [text_value_pointer], rax
    EPILOGUE

; Parse a text literal or an existing text variable. Caller selects text_parse_dest
; for literal staging. Missing names and cross-type reads produce distinct errors.
parse_text_value:
    PROLOGUE
    call skip_spaces
    mov rsi, [cursor]
    cmp byte [rsi], '"'
    je .literal
    cmp byte [rsi], 39
    je .literal
    call parse_identifier
    test eax, eax
    jz error_syntax
    call lookup_text_variable
    cmp rax, -1
    je .not_text
    lea r11, [rel text_lengths]
    mov rdx, [r11+rax*8]
    mov [text_value_length], rdx
    lea r11, [rel text_scalars]
    mov rdx, [r11+rax*8]
    mov [text_value_scalars], rdx
    mov rdx, rax
    shl rdx, 16
    lea r11, [rel text_values]
    lea rax, [r11+rdx]
    mov [text_value_pointer], rax
    EPILOGUE
.not_text:
    call lookup_variable
    cmp rax, -1
    jne error_type
    jmp error_unknown
.literal:
    call parse_text_literal
    EPILOGUE

; Store parsed text_value_* in the cell named by id_buffer; create it if absent.
set_text_value:
    call lookup_text_variable
    cmp rax, -1
    jne .store
    call lookup_variable
    cmp rax, -1
    jne error_type
    mov rax, [var_count]
    add rax, [text_count]
    cmp rax, HELIX_MAX_VARIABLES
    jae error_toomany
    mov rax, [text_count]
    inc qword [text_count]
    mov [text_target_index], rax
    mov rdx, rax
    shl rdx, 5
    lea rdi, [rel text_names]
    add rdi, rdx
    lea rsi, [rel id_buffer]
    mov ecx, 32
    cld
    rep movsb
    mov rax, [text_target_index]
.store:
    mov [text_target_index], rax
    mov rdx, rax
    shl rdx, 16
    lea rdi, [rel text_values]
    add rdi, rdx
    mov rsi, [text_value_pointer]
    mov rcx, [text_value_length]
    cld
    rep movsb
    mov rax, [text_target_index]
    lea r11, [rel text_lengths]
    mov rdx, [text_value_length]
    mov [r11+rax*8], rdx
    lea r11, [rel text_scalars]
    mov rdx, [text_value_scalars]
    mov [r11+rax*8], rdx
    mov rdx, rax
    shl rdx, 16
    lea r11, [rel text_values]
    add r11, rdx
    mov rdx, [text_value_length]
    mov byte [r11+rdx], 0
    ret

; `text NAME := value` declaration. Values are another text cell or a quoted literal.
helix_text_declaration:
    PROLOGUE
    add qword [cursor], 4
    call skip_spaces
    call parse_identifier
    test eax, eax
    jz error_syntax
    call copy_target
    call skip_spaces
    mov rsi, [cursor]
    cmp byte [rsi], ':'
    jne .equals
    inc rsi
    cmp byte [rsi], '='
    jne error_syntax
    inc rsi
    mov [cursor], rsi
    jmp .value
.equals:
    cmp byte [rsi], '='
    jne error_syntax
    inc rsi
    mov [cursor], rsi
.value:
    lea rax, [rel text_temp]
    mov [text_parse_dest], rax
    call parse_text_value
    call ensure_line_end
    call restore_target
    call set_text_value
    EPILOGUE

; `text_append NAME value` appends a text literal or a text cell to an existing cell.
helix_text_append:
    PROLOGUE
    add qword [cursor], 11
    call skip_spaces
    call parse_identifier
    test eax, eax
    jz error_syntax
    call copy_target
    call lookup_text_variable
    cmp rax, -1
    je .target_not_text
    mov [text_target_index], rax
    lea r11, [rel text_lengths]
    mov rdx, [r11+rax*8]
    mov [text_target_length], rdx
    lea r11, [rel text_scalars]
    mov rdx, [r11+rax*8]
    mov [text_target_scalars], rdx
    mov rdx, rax
    shl rdx, 16
    lea r11, [rel text_values]
    lea rax, [r11+rdx]
    mov [text_target_pointer], rax
    lea rax, [rel text_temp]
    mov [text_parse_dest], rax
    call parse_text_value
    call ensure_line_end
    mov rax, [text_target_length]
    add rax, [text_value_length]
    cmp rax, HELIX_TEXT_MAX
    ja error_text
    mov [text_input_length], rax
    mov rdi, [text_target_pointer]
    add rdi, [text_target_length]
    mov rsi, [text_value_pointer]
    mov rcx, [text_value_length]
    cld
    rep movsb
    mov rax, [text_target_index]
    lea r11, [rel text_lengths]
    mov rdx, [text_input_length]
    mov [r11+rax*8], rdx
    lea r11, [rel text_scalars]
    mov rdx, [text_target_scalars]
    add rdx, [text_value_scalars]
    mov [r11+rax*8], rdx
    mov rdx, [text_target_pointer]
    mov rax, [text_input_length]
    mov byte [rdx+rax], 0
    EPILOGUE
.target_not_text:
    call lookup_variable
    cmp rax, -1
    jne error_type
    jmp error_unknown

; `pulse` text support. Returns EAX=1 if it handled a text value, otherwise 0
; and restores cursor so the numeric expression parser can handle the statement.
helix_text_pulse:
    PROLOGUE
    call skip_spaces
    mov rax, [cursor]
    mov [text_saved_cursor], rax
    mov rsi, rax
    cmp byte [rsi], '"'
    je .literal
    cmp byte [rsi], 39
    je .literal
    call parse_identifier
    test eax, eax
    jz .not_text
    call lookup_text_variable
    cmp rax, -1
    je .not_text
    mov [text_target_index], rax
    lea r11, [rel text_lengths]
    mov rdx, [r11+rax*8]
    mov [text_value_length], rdx
    mov rdx, rax
    shl rdx, 16
    lea r11, [rel text_values]
    lea rax, [r11+rdx]
    mov [text_value_pointer], rax
    call ensure_line_end
    call helix_text_print
    mov eax, 1
    EPILOGUE
.literal:
    lea rax, [rel text_temp]
    mov [text_parse_dest], rax
    call parse_text_literal
    call ensure_line_end
    call helix_text_print
    mov eax, 1
    EPILOGUE
.not_text:
    mov rax, [text_saved_cursor]
    mov [cursor], rax
    xor eax, eax
    EPILOGUE

helix_text_print:
    PROLOGUE
%ifdef WIN_BUILD
    lea rcx, [rel fmt_text_line]
    mov edx, [text_value_length]
    mov r8, [text_value_pointer]
%else
    lea rdi, [rel fmt_text_line]
    mov esi, [text_value_length]
    mov rdx, [text_value_pointer]
%endif
    xor eax, eax
    call printf
%ifdef WIN_BUILD
    xor ecx, ecx
%else
    xor edi, edi
%endif
    call fflush
    EPILOGUE

; If the target of an assignment is a text variable, parse/store a text value and
; return EAX=1. Otherwise leave cursor intact and return EAX=0 for numeric parsing.
helix_text_assignment_if_target:
    PROLOGUE
    mov rax, [cursor]
    mov [text_saved_cursor], rax
    call lookup_text_variable
    cmp rax, -1
    je .not_text
    lea rax, [rel text_temp]
    mov [text_parse_dest], rax
    call parse_text_value
    call ensure_line_end
    call restore_target
    call set_text_value
    mov eax, 1
    EPILOGUE
.not_text:
    mov rax, [text_saved_cursor]
    mov [cursor], rax
    xor eax, eax
    EPILOGUE

; If `sense` targets an existing text variable, read and validate one UTF-8 line.
; Otherwise return EAX=0 so the legacy numeric sense path remains unchanged.
helix_text_sense:
    PROLOGUE
    call lookup_text_variable
    cmp rax, -1
    je .not_text
    mov [text_target_index], rax
    mov rdx, rax
    shl rdx, 16
    lea r11, [rel text_values]
    lea rax, [r11+rdx]
    mov [text_input_pointer], rax
    call ensure_line_end
    call helix_text_read_line
    mov rax, [text_target_index]
    lea r11, [rel text_lengths]
    mov rdx, [text_input_length]
    mov [r11+rax*8], rdx
    lea r11, [rel text_scalars]
    mov rdx, [text_value_scalars]
    mov [r11+rax*8], rdx
    mov eax, 1
    EPILOGUE
.not_text:
    xor eax, eax
    EPILOGUE

helix_text_read_line:
    PROLOGUE
    mov qword [text_input_length], 0
    mov byte [text_input_seen], 0
.read_byte:
    call helix_getchar
    cmp eax, -1
    je .eof
    cmp eax, 10
    je .terminated
    cmp eax, 13
    je .carriage_return
    test eax, eax
    jz error_text_input
    mov rdx, [text_input_length]
    cmp rdx, HELIX_TEXT_MAX
    jae error_text
    mov rdi, [text_input_pointer]
    mov [rdi+rdx], al
    inc rdx
    mov [text_input_length], rdx
    mov byte [text_input_seen], 1
    jmp .read_byte
.carriage_return:
    call helix_getchar
    cmp eax, 10
    je .terminated
    cmp eax, -1
    je .terminated
    mov [input_pending_char], eax
    mov byte [input_pending_flag], 1
.terminated:
    mov byte [text_input_seen], 1
    jmp .finish
.eof:
    cmp byte [text_input_seen], 0
    je error_text_input
.finish:
    mov rdi, [text_input_pointer]
    mov rsi, [text_input_length]
%ifdef WIN_BUILD
    mov rcx, rdi
    mov rdx, rsi
%endif
    call helix_utf8_count
    cmp rax, -1
    je error_utf8
    mov [text_value_scalars], rax
    mov rdx, [text_input_pointer]
    mov rax, [text_input_length]
    mov byte [rdx+rax], 0
    EPILOGUE

; Roll back all text names, values and lengths after a successful test block.
helix_text_snapshot:
    mov rax, [text_count]
    mov [text_saved_count], rax
    lea rsi, [rel text_names]
    lea rdi, [rel text_saved_names]
    mov ecx, 2048
    cld
    rep movsb
    lea rsi, [rel text_lengths]
    lea rdi, [rel text_saved_lengths]
    mov ecx, 64
    rep movsq
    lea rsi, [rel text_scalars]
    lea rdi, [rel text_saved_scalars]
    mov ecx, 64
    rep movsq
    mov rcx, [text_count]
    shl rcx, 16
    lea rsi, [rel text_values]
    lea rdi, [rel text_saved_values]
    cld
    rep movsb
    ret

helix_text_restore:
    mov rax, [text_saved_count]
    mov [text_count], rax
    lea rsi, [rel text_saved_names]
    lea rdi, [rel text_names]
    mov ecx, 2048
    cld
    rep movsb
    lea rsi, [rel text_saved_lengths]
    lea rdi, [rel text_lengths]
    mov ecx, 64
    rep movsq
    lea rsi, [rel text_saved_scalars]
    lea rdi, [rel text_scalars]
    mov ecx, 64
    rep movsq
    mov rcx, [text_count]
    shl rcx, 16
    lea rsi, [rel text_saved_values]
    lea rdi, [rel text_values]
    cld
    rep movsb
    ret

; Numeric expression built-ins: text_length(value), text_bytes(value), text_equal(a,b).
; Return EAX=1 and store integer result in text_builtin_value when recognized.
helix_text_builtin:
    lea rsi, [rel id_buffer]
    lea rdi, [rel bi_text_length]
    mov ecx, 12
    cld
    repe cmpsb
    je .length
    lea rsi, [rel id_buffer]
    lea rdi, [rel bi_text_bytes]
    mov ecx, 11
    cld
    repe cmpsb
    je .bytes
    lea rsi, [rel id_buffer]
    lea rdi, [rel bi_text_equal]
    mov ecx, 11
    cld
    repe cmpsb
    je .equal
    xor eax, eax
    ret
.length:
    lea rax, [rel text_arg_a]
    mov [text_parse_dest], rax
    call .open_call
    call parse_text_value
    mov rax, [text_value_scalars]
    mov [text_builtin_value], rax
    call .close_call
    mov eax, 1
    ret
.bytes:
    lea rax, [rel text_arg_a]
    mov [text_parse_dest], rax
    call .open_call
    call parse_text_value
    mov rax, [text_value_length]
    mov [text_builtin_value], rax
    call .close_call
    mov eax, 1
    ret
.equal:
    lea rax, [rel text_arg_a]
    mov [text_parse_dest], rax
    call .open_call
    call parse_text_value
    mov rax, [text_value_pointer]
    mov [text_builtin_pointer], rax
    mov rax, [text_value_length]
    mov [text_builtin_length], rax
    mov rax, [text_value_scalars]
    mov [text_builtin_scalars], rax
    call skip_spaces
    mov rsi, [cursor]
    cmp byte [rsi], ','
    jne error_arity
    inc rsi
    mov [cursor], rsi
    lea rax, [rel text_arg_b]
    mov [text_parse_dest], rax
    call parse_text_value
    mov qword [text_builtin_value], 0
    mov rax, [text_builtin_length]
    cmp rax, [text_value_length]
    jne .equal_close
    test rax, rax
    jz .equal_yes
    mov rsi, [text_builtin_pointer]
    mov rdi, [text_value_pointer]
    mov rcx, rax
    cld
    repe cmpsb
    jne .equal_close
.equal_yes:
    mov qword [text_builtin_value], 1
.equal_close:
    call .close_call
    mov eax, 1
    ret
.open_call:
    call skip_spaces
    mov rsi, [cursor]
    cmp byte [rsi], '('
    jne error_arity
    inc rsi
    mov [cursor], rsi
    ret
.close_call:
    call skip_spaces
    mov rsi, [cursor]
    cmp byte [rsi], ')'
    jne error_arity
    inc rsi
    mov [cursor], rsi
    ret
