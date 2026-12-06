[Remap]
x = x
y = y
z = z
a = a
b = b
c = c
s = s

;-| Default Values |-------------------------------------------------------
[Defaults]
command.time = 15
command.buffer.time = 1

;==================================================================================================
;Super Inputs
;==================================================================================================

;==================================================================================================
;Special Inputs
;==================================================================================================


;==================================================================================================
;Motion Only Inputs
;==================================================================================================
[Command]
name = "FF"
command = F,F
time = 10

[Command]
name = "meterdash"
command = F,F
time = 15
buffer.time = 4
buffer.hitpause = 1

[Command]
name = "BB"
command = B,B
time = 10

[Command]
name = "DU"
command = $D,/$U
time = 8

;==================================================================================================
;Button Only Inputs
;==================================================================================================
[Command]
name = "recovery"
command = a
time = 1

[Command]
name = "recovery"
command = b
time = 1

[Command]
name = "recovery"
command = c
time = 1

[Command]
name = "recovery"
command = x
time = 1

[Command]
name = "recovery"
command = y
time = 1

[Command]
name = "recovery"
command = z
time = 1

;==================================================================================================
;Button Only Inputs
;==================================================================================================
[Command]
name = "L"
command = a
time = 1

[Command]
name = "H"
command = b
time = 1

[Command]
name = "S"
command = c
time = 1

[Command]
name = "throw"
command = a+b
time = 1

[Command]
name = "throw"
command = x
time = 1

[Command]
name = "y"
command = y
time = 1

[Command]
name = "z"
command = z
time = 1

[Command]
name = "Hold_L"
command = /a
time = 1

[Command]
name = "Hold_H"
command = /b
time = 1

[Command]
name = "Hold_S"
command = /c
time = 1

[Command]
name = "Hold_x"
command = /x
time = 1

[Command]
name = "Hold_y"
command = /y
time = 1

[Command]
name = "Hold_z"
command = /z
time = 1

[Command]
name = "start"
command = s
time = 1

;==================================================================================================
;Hold Direction Inputs
;==================================================================================================
[Command]
name = "holdfwd";Required (do not remove)
command = /$F
time = 1

[Command]
name = "holdback";Required (do not remove)
command = /$B
time = 1

[Command]
name = "holdup" ;Required (do not remove)
command = /$U
time = 1

[Command]
name = "holddown";Required (do not remove)
command = /$D
time = 1

;==================================================================================================
;Commands
;==================================================================================================
