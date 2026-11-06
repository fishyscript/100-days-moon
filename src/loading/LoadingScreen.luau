--!strict

-- The game place's loading screen: a thin React wrapper that keeps the bootstrap contract
-- (ready / forceDismiss in, onMounted / onFinished out) and hands the visuals to LoadingView,
-- the Brush Title screen (approved concept A, 2026-10-19).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local LoadingView = require(script.Parent.LoadingView)

local CONFIG = GameConfig.HUD.LOADING_SCREEN

-- The typing tick is decoration, so the tips type silently until SoundCues is ready. It is
-- required only once both it and its config have replicated: a require that failed on a
-- missing config would stay failed for every later require, the HUD's included.
local soundCues: any = nil
task.spawn(function(): ()
	local wait = CONFIG.TIP_TYPE_SOUND_WAIT_SECONDS
	local modules = Shared:WaitForChild("Modules", wait)
	local module = if modules then modules:WaitForChild("SoundCues", wait) else nil
	local cueConfig = Config:WaitForChild("SoundCueConfig", wait)
	if module ~= nil and module:IsA("ModuleScript") and cueConfig ~= nil then
		local loaded, result = pcall(require, module)
		if loaded then
			soundCues = result
		end
	end
end)
local function playTipTyped(): ()
	if soundCues ~= nil then
		soundCues.play(CONFIG.TIP_TYPE_CUE)
	end
end
local e = React.createElement

type LoadingScreenProps = {
	forceDismiss: boolean,
	ready: boolean,
	onMounted: () -> (),
	onFinished: () -> (),
}

local function noop() end

local function LoadingScreen(props: LoadingScreenProps)
	local hostRef = React.useRef(nil)
	local viewRef = React.useRef(nil)
	local sequenceComplete, setSequenceComplete = React.useState(false)
	local dismissAllowed = props.ready or props.forceDismiss

	React.useEffect(function()
		local host = hostRef.current :: Frame?
		if host == nil then
			return noop
		end
		local view = LoadingView.Mount(host, CONFIG, function(): ()
			setSequenceComplete(true)
		end, playTipTyped)
		viewRef.current = view
		view.SetReady(props.ready)
		props.onMounted()
		return function()
			view.Destroy()
			viewRef.current = nil
		end
	end, {})

	React.useEffect(function()
		local view = viewRef.current :: LoadingView.Handle?
		if view then
			view.SetReady(props.ready)
		end
		return noop
	end, { props.ready })

	React.useEffect(function()
		if not dismissAllowed or not sequenceComplete then
			return noop
		end
		local view = viewRef.current :: LoadingView.Handle?
		if view then
			view.Exit(props.onFinished)
		else
			props.onFinished()
		end
		return noop
	end, { dismissAllowed, sequenceComplete })

	return e("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		ref = hostRef,
	}, {
		InputBlocker = e("TextButton", {
			Active = true,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Modal = true,
			Selectable = false,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			ZIndex = 100,
		}),
	})
end

return LoadingScreen
