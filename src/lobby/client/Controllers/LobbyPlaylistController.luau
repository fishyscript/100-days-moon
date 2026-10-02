--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OrderedSoundPlaylistController = require(ReplicatedStorage.Shared.Modules.OrderedSoundPlaylistController)

return OrderedSoundPlaylistController.Create(GameConfig.AUDIO.LOBBY_PLAYLIST, "LobbyPlaylistController", 90)
