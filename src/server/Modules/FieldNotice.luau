--!strict

-- One short notice from the server to one player, through replicated player attributes (the
-- oxygen hint's pattern): the text, then a bumped revision the client listens for. Used by
-- FieldItemSystem and BlueprintSystem. The client shows it on the existing notice path.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local NOTICE = GameConfig.FIELD_ITEMS.NOTICE

local FieldNotice = {}

function FieldNotice.Send(player: Player, text: string): ()
	if text == "" or player.Parent == nil then
		return
	end
	local revision = player:GetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME)
	player:SetAttribute(NOTICE.TEXT_ATTRIBUTE_NAME, text)
	player:SetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME, if type(revision) == "number" then revision + 1 else 1)
end

return FieldNotice
