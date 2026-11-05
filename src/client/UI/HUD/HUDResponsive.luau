--!strict

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)

type Controller = {
	GetRoot: () -> Frame?,
	Changed: RBXScriptSignal,
}

local CONFIG = HUDConfig.RESPONSIVE
local HUDResponsive = {}

local scaledNames: { [string]: boolean } = {}
for _, name in CONFIG.SCALED_PIECES do
	scaledNames[name] = true
end

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Owns Main's Size/Position (top-bar clearance), a phone UIScale on HotBar and Bars, and the
-- HUD's SafeAreaCompatibility while bound.
-- Main itself is resized rather than padded because HUDHotbar places its labels in Main space.
function HUDResponsive.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local gui: ScreenGui? = nil
	local authoredSize = UDim2.new()
	local authoredPosition = UDim2.new()
	local authoredCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension
	local scales: { [GuiObject]: UIScale } = {}
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}

	local function apply(): ()
		local root, screen = main, gui
		if root == nil or screen == nil then
			return
		end
		local size = screen.AbsoluteSize
		local phoneScale = ResponsiveUIRules.GetPhoneHudScale(size)
		for _, scale in scales do
			scale.Scale = phoneScale
		end
		if size.Y <= 0 then
			return
		end
		-- AbsolutePosition and GetInsetArea share the CoreUI-safe origin, while TopbarInset is
		-- measured from the top of the screen, so shift it by the fullscreen area's origin.
		local topbarBottom = GuiService.TopbarInset.Max.Y + GuiService:GetInsetArea(Enum.ScreenInsets.None).Min.Y
		local anchor = root.AnchorPoint.Y
		local height = size.Y * authoredSize.Y.Scale + authoredSize.Y.Offset
		local top = screen.AbsolutePosition.Y
			+ size.Y * authoredPosition.Y.Scale
			+ authoredPosition.Y.Offset
			- anchor * height
		local overlap = topbarBottom + CONFIG.TOPBAR_GAP_PIXELS - (top + height * CONFIG.TOP_BAND_TOP_SCALE)
		-- Main keeps its bottom edge, so the band only moves (1 - TOP_BAND_TOP_SCALE) per shifted
		-- pixel. Offsets are whole pixels; rounding up keeps the band clear of the top bar.
		local shift = math.ceil(math.max(0, overlap / (1 - CONFIG.TOP_BAND_TOP_SCALE)))
		root.Size =
			UDim2.new(authoredSize.X.Scale, authoredSize.X.Offset, authoredSize.Y.Scale, authoredSize.Y.Offset - shift)
		root.Position = UDim2.new(
			authoredPosition.X.Scale,
			authoredPosition.X.Offset,
			authoredPosition.Y.Scale,
			authoredPosition.Y.Offset + math.round(shift * (1 - anchor))
		)
	end

	local function addScale(piece: Instance): ()
		if not (piece:IsA("GuiObject") and scaledNames[piece.Name] == true) then
			return
		end
		if scales[piece] then
			return
		end
		local scale = Instance.new("UIScale")
		scale.Name = CONFIG.SCALE_NAME
		scale.Scale = if gui then ResponsiveUIRules.GetPhoneHudScale(gui.AbsoluteSize) else 1
		scale.Parent = piece
		scales[piece] = scale
	end

	local function unbind(): ()
		disconnectAll(rootConnections)
		for _, scale in scales do
			scale:Destroy()
		end
		table.clear(scales)
		local root, screen = main, gui
		if root then
			root.Size, root.Position = authoredSize, authoredPosition
		end
		if screen then
			screen.SafeAreaCompatibility = authoredCompatibility
		end
		main, gui = nil, nil
	end

	local function reconcile(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		local parent = if root then root.Parent else nil
		local screen = if parent and parent:IsA("ScreenGui") then parent else nil
		if root ~= main or screen ~= gui then
			unbind()
			if root and screen then
				main, gui = root, screen
				authoredSize, authoredPosition = root.Size, root.Position
				-- FullscreenExtension stretches a direct child sized exactly {1,0},{1,0} over the unsafe
				-- area, and any top-bar shift breaks that match, so Main would jump between the full
				-- screen and the safe area. None keeps Main in the device safe area at every shift,
				-- which the top-bar math assumes. Desktop has no unsafe area, so it is unchanged.
				authoredCompatibility = screen.SafeAreaCompatibility
				screen.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
				-- Only Main's own children are watched; the UIScales live one level down, and
				-- nothing is parented under the ScreenGui, whose ChildAdded refreshes the HUD.
				for _, piece in root:GetChildren() do
					addScale(piece)
				end
				table.insert(rootConnections, root.ChildAdded:Connect(addScale))
				-- A rebuilt piece (the day clock) leaves Main; drop its scale with it.
				table.insert(
					rootConnections,
					root.ChildRemoved:Connect(function(piece: Instance): ()
						local scale = scales[piece :: GuiObject]
						if scale then
							scale:Destroy()
							scales[piece :: GuiObject] = nil
						end
					end)
				)
				table.insert(rootConnections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(apply))
				table.insert(rootConnections, screen:GetPropertyChangedSignal("AbsolutePosition"):Connect(apply))
			end
		end
		apply()
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	table.insert(connections, GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(apply))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		unbind()
	end
end

return HUDResponsive
