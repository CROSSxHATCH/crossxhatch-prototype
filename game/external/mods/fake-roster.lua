local selectMenu = start.f_selectMenu
local slotSelected = start.f_slotSelected
local timer = motif.select_info.timer

for _, char in ipairs(main.t_selChars) do
	if char.hoveronly == 1 then
		char.exclude = 1
		for _, orders in pairs(main.t_orderChars) do
			start.f_excludeChar(orders, char.char_ref)
		end
	end
end
main.f_updateRandomChars()

function start.f_selectMenu(...)
	local count = timer.count
	local state, changed = selectMenu(...)
	timer.count = count
	return state, changed
end

function start.f_slotSelected(cell, side, cmd, ...)
	if start.f_selGrid(cell).hoveronly ~= 1 then
		return slotSelected(cell, side, cmd, ...)
	end

	timer.count = -1
	if cmd ~= nil and main.f_btnPalNo(cmd) > 0 then
		local sound = motif.select_info.cancel.snd
		sndPlay(motif.Snd, sound[1], sound[2])
	end
	return false, false
end
