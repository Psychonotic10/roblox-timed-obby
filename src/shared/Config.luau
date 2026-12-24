--!strict

local Config = {
	ROUND_TIME = 120,
	ROUND_GRACE_PERIOD = 5,
	LAVA_START_Y = -15,
	-- Velocidad de respaldo (studs/s) si no se encuentra el Checkpoint final en Workspace
	LAVA_SPEED = 0.5,
	TOTAL_STAGES = 10,
	SPEED_GAMEPASS_ID = 0,
}

return table.freeze(Config)
