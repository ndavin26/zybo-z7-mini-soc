.section .text
.global _start

_start:
    la sp, _stack_top
    call main

hang:
    j hang

.bss
.space 1024
_stack_top:
