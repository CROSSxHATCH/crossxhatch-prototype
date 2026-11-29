local selectScreen = start.f_selectScreen
local buildDrawList = start.updateDrawList
local drawPortraits = start.f_drawPortraits
local drawCursor = start.f_drawCursor

local cfg = motif.select_info
local screenWidth, screenHeight = motif.info.localcoord[1], motif.info.localcoord[2]
local cellWidth, cellHeight = cfg.cell.size[1], cfg.cell.size[2]
local stepX, stepY = cellWidth + cfg.cell.spacing[1], cellHeight + cfg.cell.spacing[2]
local gridLeft, gridTop = cfg.pos[1] - 2, cfg.pos[2] - 2

local shutterHold = 9
local shutterEnd = 31
local flipDuration = 16
local slideDuration = 30

local overlay = rectNew()
rectSetLocalcoord(overlay, screenWidth, screenHeight)
rectSetLayerno(overlay, 2)

local intro

local function cellDelay(col, row)
	local distance = math.floor(math.abs(col - (cfg.columns - 1) / 2))
	return shutterEnd + distance * 4 + row * 7
end

local gridEnd = cellDelay(0, cfg.rows - 1) + flipDuration

local function flipWidth(age)
	return math.max(.035, math.sin(math.min(1, age / flipDuration) * math.pi / 2))
end

local function drawBox(left, top, right, bottom, alpha, r, g, b)
	if left >= right or top >= bottom or alpha <= 0 then
		return
	end
	rectSetWindow(overlay, left, top, right, bottom)
	rectSetColor(overlay, r, g, b)
	rectSetAlpha(overlay, alpha, 256 - alpha)
	rectDraw(overlay)
end

local function updateGrid()
	local count = 0
	for _, entry in ipairs(intro.entries) do
		local age = intro.tick - entry.delay
		if age >= 0 then
			local width = flipWidth(age)
			local item = entry.item
			item.x = entry.center + (entry.x - entry.center) * width
			item.y = entry.y - 5 * math.max(0, 1 - age / flipDuration)
			item.scale[1] = entry.scaleX * width
			count = count + 1
			intro.visible[count] = item
		end
	end
end

function start.f_selectScreen(...)
	intro = {tick = 0, previewStart = {}}
	local selected = selectScreen(...)
	intro = nil
	return selected
end

function start.updateDrawList(...)
	local items = buildDrawList(...)
	if intro == nil or intro.tick >= gridEnd then
		return items
	end

	intro.entries = {}
	intro.visible = {}
	for _, item in ipairs(items) do
		-- Portrait offsets within the card share the timing of its background.
		local col = math.floor((item.x - cfg.pos[1]) / stepX + .5)
		local row = math.floor((item.y - cfg.pos[2]) / stepY + .5)
		local copy = {}
		for key, value in pairs(item) do
			copy[key] = value
		end
		copy.scale = {item.scale[1], item.scale[2]}
		intro.entries[#intro.entries + 1] = {
			item = copy,
			x = item.x,
			y = item.y,
			center = gridLeft + col * stepX + cellWidth / 2,
			scaleX = item.scale[1],
			delay = cellDelay(col, row),
		}
	end
	updateGrid()
	return intro.visible
end

function start.f_drawCursor(player, col, row, ...)
	if intro == nil or intro.tick >= cellDelay(col, row) + flipDuration then
		return drawCursor(player, col, row, ...)
	end
end

function start.f_drawPortraits(portraits, side, screen, ...)
	if intro == nil or screen ~= cfg or #portraits == 0 then
		return drawPortraits(portraits, side, screen, ...)
	end

	-- In team modes, the first preview is only available after team selection.
	if intro.tick < shutterEnd then
		return
	end
	local firstTick = intro.previewStart[side] or intro.tick
	intro.previewStart[side] = firstTick
	local progress = (intro.tick - firstTick) / slideDuration
	if progress >= 1 then
		return drawPortraits(portraits, side, screen, ...)
	end

	local slide = (1 - progress) ^ 2 * screenWidth * (side == 1 and -.36 or .36)
	local player = screen['p' .. side]
	local face, art = player.face.pos, player.face2.pos
	local faceX, artX = face[1], art[1]
	face[1], art[1] = faceX + slide, artX + slide
	drawPortraits(portraits, side, screen, ...)
	face[1], art[1] = faceX, artX
end

hook.add('start.f_selectScreen', 'crosshatch-select-intro', function()
	if intro == nil then
		return
	end

	local tick = intro.tick
	if tick < shutterEnd then
		local progress = math.max(0, (tick - shutterHold) / (shutterEnd - shutterHold))
		local halfGap = screenWidth / 2 * progress ^ 2
		local left = screenWidth / 2 - halfGap
		local right = screenWidth / 2 + halfGap
		drawBox(0, 0, left, screenHeight, 256, 0, 0, 0)
		drawBox(right, 0, screenWidth, screenHeight, 256, 0, 0, 0)
	elseif tick < gridEnd then
		for row = 0, cfg.rows - 1 do
			for col = 0, cfg.columns - 1 do
				local age = tick - cellDelay(col, row)
				if age >= 0 and age < flipDuration then
					local width = cellWidth * flipWidth(age)
					local center = gridLeft + col * stepX + cellWidth / 2
					local top = gridTop + row * stepY - 5 * (1 - age / flipDuration)
					local alpha = math.floor(244 * (1 - (age / flipDuration) ^ 2))
					drawBox(center - width / 2, top, center + width / 2, top + cellHeight, alpha, 255, 242, 224)
				end
			end
		end
	end

	intro.tick = tick + 1
	if intro.entries ~= nil then
		updateGrid()
		if intro.tick >= gridEnd then
			intro.entries, intro.visible = nil, nil
		end
	end
end)
