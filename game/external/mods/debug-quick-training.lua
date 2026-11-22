if getCommandLineValue('-quick-debug-training') == nil then
	return
end

hook.add('main.f_commandLine.player', 'quick-debug-training-opponent', function(fighter)
	if fighter.num ~= 2 then
		return
	end

	local opponent = fighter.character:gsub('\\', '/'):match('^%s*(.-)%s*$')
	if main.t_charDef[opponent:lower()] ~= nil
		or main.f_addChar(opponent .. ', order = 0, ordersurvival = 0, exclude = 1', true, false) then
		fighter.character = opponent
		return
	end

	print('Opponent "' .. opponent .. '" not found. Using kfm_zss.')
	fighter.character = 'kfm_zss'
end)

hook.add('main.f_commandLine', 'quick-debug-training', function()
	setGameMode('training')
	setHomeTeam(1)

	local trainingStage = gameOption('Config.TrainingStage')
	if trainingStage ~= '' then
		local stage = start.f_getStageRef(trainingStage)
		if stage ~= nil then
			selectStage(stage)
		end
	end

	local playMatch = game
	game = function(...)
		game = playMatch
		menu.f_trainingReset()
		return playMatch(...)
	end
end)
