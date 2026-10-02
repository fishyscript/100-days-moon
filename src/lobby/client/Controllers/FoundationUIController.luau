--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FoundationUIClient = require(ReplicatedStorage.Shared.UI.Foundation.FoundationUIClient)

local FoundationUIController = {
	Priority = 35,
}

local cleanup: (() -> ())? = nil

function FoundationUIController.Init()
	cleanup = FoundationUIClient.Mount("Lobby", script)
end

return FoundationUIController
