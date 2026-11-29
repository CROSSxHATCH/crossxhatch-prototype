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

[Statedef -1]

;==================================================================================================
;Special Cancel Logic
;==================================================================================================
[State -1, Combo condition Reset]
type = VarSet
trigger1 = 1
var(0) = 0

[State -1, Combo condition Check]
type = VarSet
trigger1 = ctrl
trigger2 = (stateno = [200,299]) || (stateno = [400,499]) || (stateno = [600,699]) || (stateno = [800,899])
trigger2 = stateno != [280,290]
trigger2 = var(5) = 1
var(0) = 1

;==================================================================================================
;Super Inputs
;==================================================================================================
;---------------------------------------------------------------------------
;Super 1
[State -1, Super 1]
type = ChangeState
value = 3000
triggerall = (command = "S") && ((command = "L") || (command = "H"))
triggerall = command != "holdfwd"
triggerall = power >= 1000
triggerall = numhelper(3005) = 0
triggerall = statetype != A
trigger1 = var(0) = 1
trigger2 = stateno = [1000,2999]
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Super 2
[State -1, Super 2]
type = ChangeState
value = 3100
triggerall = (command = "S") && ((command = "L") || (command = "H"))
triggerall = command = "holdfwd"
triggerall = power >= 1000
triggerall = statetype != A
trigger1 = var(0) = 1
trigger2 = stateno = [1000,2999]
trigger2 = var(5) = 1

;==================================================================================================
;Special Inputs
;==================================================================================================
;---------------------------------------------------------------------------
;Special 1
[State -1, Special 1]
type = ChangeState
value = 1000
triggerall = command = "S"
triggerall = command != "holddown"
triggerall = NumHelper(1005) = 0
trigger1 = statetype != A
trigger1 = var(0) = 1

;---------------------------------------------------------------------------
;Special 2
[State -1, Special 2]
type = ChangeState
value = 1100
triggerall = command = "S"
triggerall = command = "holddown"
trigger1 = statetype != A
trigger1 = var(0) = 1

;==================================================================================================
;Universal Inputs
;==================================================================================================
;---------------------------------------------------------------------------
;Throw
[State -1, Throw]
type = ChangeState
value = 900
triggerall = command = "throw"
trigger1 = statetype != A
trigger1 = ctrl
trigger2 = (stateno = [200,499]) || (stateno = [800,899])
trigger2 = time < 3

;---------------------------------------------------------------------------
;Taunt
[State -1, Taunt]
type = ChangeState
value = 195
triggerall = command = "start"
triggerall = statetype != A
trigger1 = var(0) = 1

;---------------------------------------------------------------------------
;Super Jump
[State -1, Super Jump]
type = ChangeState
value = 60
triggerall = command = "DU"
triggerall = statetype != A
trigger1 = ctrl
trigger2 = power >= 500
trigger2 = var(5) = 1
trigger2 = (stateno = [200,499]) || (stateno = [800,899])

;---------------------------------------------------------------------------
;Meter Dash Cancel
[State -1, Meter Dash Cancel]
type = ChangeState
triggerall = command = "meterdash"
triggerall = power >= 500
triggerall = var(2) = 0
trigger1 = movetype = A
trigger1 = !ctrl
trigger1 = MoveContact > 0
value = 940

;---------------------------------------------------------------------------
;Dash Back
[State -1, Dash Back]
type = ChangeState
value = 105
triggerall = command = "BB"
triggerall = statetype != A
triggerall = stateno != 105
triggerall = var(2) = 0
trigger1 = ctrl

;---------------------------------------------------------------------------
;Dash Fwd
[State -1, Dash Fwd]
type = ChangeState
value = 100
triggerall = command = "FF"
triggerall = statetype != A
triggerall = stateno != 100
triggerall = var(2) = 0
trigger1 = ctrl

;---------------------------------------------------------------------------
;Air Dash Back
[State -1, Air Dash Back]
type = ChangeState
value = 115
triggerall = command = "BB"
triggerall = statetype = A
triggerall = stateno != 115
triggerall = var(2) = 0
trigger1 = ctrl

;---------------------------------------------------------------------------
;Air Dash Fwd
[State -1, Air Dash Fwd]
type = ChangeState
value = 110
triggerall = command = "FF"
triggerall = statetype = A
triggerall = stateno != 110
triggerall = var(2) = 0
trigger1 = ctrl

;===========================================================================
;---------------------------------------------------------------------------
;Standing L
[State -1, Standing L]
type = ChangeState
value = 200
triggerall = command = "L"
triggerall = command != "holddown"
trigger1 = statetype != A
trigger1 = ctrl
trigger2 = (stateno = 200) || (stateno = 400)
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Standing H
[State -1, Standing H]
type = ChangeState
value = 210
triggerall = command = "H"
triggerall = command != "holddown"
trigger1 = statetype != A
trigger1 = ctrl
trigger2 = (stateno = 200) || (stateno = 400)
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Crouching L
[State -1, Crouching L]
type = ChangeState
value = 400
triggerall = command = "L"
triggerall = command = "holddown"
trigger1 = statetype != A
trigger1 = ctrl
trigger2 = (stateno = 200) || (stateno = 400)
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Crouching H
[State -1, Crouching H]
type = ChangeState
value = 410
triggerall = command = "H"
triggerall = command = "holddown"
trigger1 = statetype != A
trigger1 = ctrl
trigger2 = (stateno = 200) || (stateno = 400)
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Jumping L
[State -1, Jumping L]
type = ChangeState
value = 600
triggerall = command = "L"
trigger1 = statetype = A
trigger1 = ctrl
trigger2 = (stateno = [600,610])
trigger2 = var(5) = 1

;---------------------------------------------------------------------------
;Jumping H
[State -1, Jumping H]
type = ChangeState
value = 610
triggerall = command = "H"
trigger1 = stateno != 610
trigger1 = statetype = A
trigger1 = ctrl
trigger2 = (stateno = 600)
trigger2 = var(5) = 1
trigger3 = stateno = 610
trigger3 = time > 19
