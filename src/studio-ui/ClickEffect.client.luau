--!strict

local Players = game:GetService("Players")

-- Keep the authored GameHUD.Click instance as a hidden compatibility template.
-- The former unlocked-cursor click animation was intentionally retired because
-- it obscured interactions and tutorial guidance.
local template = script.Parent
if not template:IsA("ImageLabel") then
	error("[ClickEffect] GameHUD.Click must be an ImageLabel", 2)
end
template.Visible = false

-- Existing PlayerGui clones can retain the old runtime overlay across a live
-- Rojo sync. Remove only that generated layer; authored GameHUD instances stay intact.
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local staleOverlay = playerGui:FindFirstChild("HitEffectOverlay")
if staleOverlay ~= nil then
	staleOverlay:Destroy()
end
