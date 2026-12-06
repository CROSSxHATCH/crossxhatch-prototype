local bridge = os.getenv('IKEMEN_RELAY_BRIDGE')
local requestId = 0

local function warning(message)
	main.f_warning(message, motif[main.group], motif[main.background])
end

local function send(action, code)
	requestId = requestId + 1
	local temporary = bridge .. '/command.tmp'
	local ok, err = pcall(jsonEncode, {
		id = requestId,
		action = action,
		code = code or '',
		port = tonumber(gameOption('Netplay.ListenPort')),
	}, temporary)
	if not ok then return nil, err end
	local moved, moveError = os.rename(temporary, bridge .. '/command.json')
	if not moved then return nil, moveError end
	return requestId
end

local function getStatus(id)
	local ok, status = pcall(jsonDecode, bridge .. '/status.json')
	if ok and type(status) == 'table' and status.id == id then return status end
	return {}
end

local function waitFor(id, netplay)
	local section, background = motif[main.group], motif[main.background]
	local overlay = motif.title_info.connecting.overlay.RectData
	local text = motif.title_info.connecting.TextSpriteData
	local status, framesUntilPoll = {}, 0
	local deadline = os.time() + 45
	resetKey()
	while true do
		if framesUntilPoll == 0 then
			status, framesUntilPoll = getStatus(id), 6
		end
		framesUntilPoll = framesUntilPoll - 1
		if esc() or getInput(-1, section.menu.cancel.key) then
			esc(false)
			return false
		end
		if status.state == 'ended' then return false, status.message end
		if netplay and connected() then return true end
		if not netplay and status.state == 'ready' then return true end
		if os.time() >= deadline and (netplay or status.state ~= 'waiting') then
			return false, 'Timed out while connecting to the online room.'
		end

		local message = 'Connecting to the relay'
		if netplay then
			message = 'Connecting both games'
		elseif status.state == 'waiting' then
			message = 'Room code  ' .. status.code .. '\\nWaiting for the other player'
		end
		textImgReset(text)
		textImgSetText(text, message .. '\\n\\nPress Back to cancel')
		clearColor(background.bgclearcolor[1], background.bgclearcolor[2], background.bgclearcolor[3])
		bgDraw(background.BGDef, 0)
		rectDraw(overlay)
		textImgDraw(text)
		bgDraw(background.BGDef, 1)
		refresh()
	end
end

local function startRoom(action)
	if bridge == nil or bridge == '' then
		warning('Online rooms need the relay helper. Open the game with its launch script.')
		return
	end
	local code
	if action == 'join' then
		local section = motif[main.group]
		code = main.f_drawInput(section.textinput.TextSpriteData, 'Enter room code', section,
			motif[main.background], section.textinput.overlay.RectData)
		code = code:upper():match('^%s*(.-)%s*$')
		if code == '' then return end
		if #code ~= 4 or not code:match('^[A-HJ-NP-Z2-9]+$') then
			warning('Enter the room code shown by the host.')
			return
		end
	end
	main.f_waitForPreloads(true)
	local id, requestError = send(action, code)
	if not id then
		print('IKEMEN relay request: ' .. tostring(requestError))
		warning('Could not contact the relay helper.')
		return
	end

	local rollback = gameOption('Netplay.RollbackNetcode')
	local netplayStarted = false
	local ok, message = pcall(function()
		local ready, reason = waitFor(id, false)
		if not ready then return reason end
		modifyGameOption('Netplay.RollbackNetcode', true)
		netplayStarted = true
		enterNetPlay(action == 'host' and '' or '127.0.0.1')
		ready, reason = waitFor(id, true)
		if not ready then return reason end
		replayRecord('save/replays/' .. os.date('%Y-%m-%d_%Hh%Mm%Ss') .. '_online.replay')
		if synchronize() then
			main.f_clearShuffleTables()
			main.f_menuSnap(motif[main.group])
			main.f_menuItemBgAnimReset(motif[main.group])
			fadeInInit(motif[main.group].fadein.FadeData)
			main.menu.submenu.server.loop()
		end
	end)
	if netplayStarted then
		replayStop()
		exitNetPlay()
		exitReplay()
		modifyGameOption('Netplay.RollbackNetcode', rollback)
		message = message or getSessionWarning()
	end
	send('stop')
	resetKey()
	resetTokenGuard()
	if not ok then
		print('IKEMEN relay netplay: ' .. tostring(message))
		warning('Could not start the online match. See the engine log for details.')
	elseif message and message ~= '' then
		warning(message)
	end
end

main.t_itemname.relayhost = function(t, item)
	hook.run('main.t_itemname', t, item)
	startRoom('host')
end

main.t_itemname.relayjoin = function(t, item)
	hook.run('main.t_itemname', t, item)
	startRoom('join')
end
