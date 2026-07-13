.data
v:
	.dword 4 -6 7 5 8 -9 11 32 -2 18
	.text
	la x25, v
	lw x10, 0(x25)
	addi x26, x0,10
	addi x27,x0,1
	add x11,x10,x0
Loop: 
	bge x27,x26,Exit 
	slli x5, x27, 3
	add x5,x5,x25
	lw x9,0(x5)
	addi x27, x27,1
	add x11,x11,x9
	bge x9,x10,Loop 
	mv x10,x9 
	jal x0,Loop
Exit: