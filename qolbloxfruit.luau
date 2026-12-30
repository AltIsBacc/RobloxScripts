local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MGUI = --[[ require("./mgui") or ]] loadstring(game:HttpGet("https://raw.githubusercontent.com/AltIsBacc/RobloxScripts/master/mgui.luau"))()
local HookLib = --[[ require("./hooklib") or ]] loadstring(game:HttpGet("https://raw.githubusercontent.com/AltIsBacc/RobloxScripts/master/hooklib.luau"))()

local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

--============================================================
-- AFK black screen (3 quick taps to exit)
--============================================================

local AfkScreen
AfkScreen = HookLib.new("AFK black screen", function(scope)
	local oldCap = getfpscap and getfpscap() or 60

	local gui = Instance.new("ScreenGui")
	gui.Name = "QoL-AfkScreen"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 2147483647
	gui.ResetOnSpawn = false
	scope:Add(function()
		gui:Destroy()
	end)

	local black = Instance.new("TextButton")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.AutoButtonColor = false
	black.Text = ""
	black.Modal = true
	black.Parent = gui
	gui.Parent = gethui and gethui() or game:GetService("CoreGui")

	RunService:Set3dRenderingEnabled(false)
	scope:Add(function()
		RunService:Set3dRenderingEnabled(true)
	end)

	if setfpscap then
		setfpscap(10)
		scope:Add(function()
			setfpscap(oldCap)
		end)
	end

	local taps, lastTap = 0, 0
	scope:Connect(black.Activated, function()
		local now = os.clock()
		taps = (now - lastTap <= 1) and taps + 1 or 1
		lastTap = now

		if taps >= 3 then
			AfkScreen:Disable()
		end
	end)
end)

--============================================================
-- Stop camera drags from pressing HUD buttons
--============================================================

local DragFix = HookLib.new("Camera drag fix", function(scope)
	assert(getconnections, "executor has no getconnections")

	local startedOn = {} -- touch -> GUI objects under it when it began
	local hooked = {}

	scope:Connect(UserInputService.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			local position = input.Position
			startedOn[input] = PlayerGui:GetGuiObjectsAtPosition(position.X, position.Y)
		end
	end)

	scope:Connect(UserInputService.InputEnded, function(input)
		task.delay(0.2, function()
			startedOn[input] = nil
		end)
	end)

	local function HookButton(button)
		if hooked[button] then
			return
		end

		hooked[button] = scope:Override(button.Activated, function(fire, input, clicks)
			if input and input.UserInputType == Enum.UserInputType.Touch then
				local under = startedOn[input]
				if not (under and table.find(under, button)) then
					return -- this finger started somewhere else
				end
			end
			fire(input, clicks)
		end)
	end

	scope:Thread(function()
		while true do -- also catches buttons recreated later
			local root = PlayerGui:FindFirstChild("HUDRoot")
			if root then
				for _, object in root:GetDescendants() do
					if object:IsA("GuiButton") then
						HookButton(object)
					end
				end
			end
			task.wait(1)
		end
	end)
end)

--============================================================
-- UI
--============================================================

local function Main()
	local env = getgenv and getgenv() or _G
	if env.QoLBloxFruitCleanup then
		env.QoLBloxFruitCleanup()
	end

	local winOpt = MGUI.DefaultWindowOptions
	winOpt.WindowTitle = "QoL BloxFruit"
	winOpt.WindowSize = { X = 340, Y = 220 }
	winOpt.ResetOnSpawn = false

	local mainWindow = MGUI.CreateWindow(winOpt)
	local mainSection = mainWindow:CreateSection("Main")
	local hooks = { AfkScreen, DragFix }

	for _, hook in hooks do
		local toggle
		toggle = mainSection:CreateToggle(hook.Name, false, function(state)
			local ok, err = hook:SetEnabled(state)
			if not ok then
				warn("[QoL] " .. hook.Name .. ": " .. tostring(err))
				mainWindow:Notify(hook.Name, "Failed to enable, check the console.")
				toggle:SetState(false)
			end
		end)

		-- keeps the toggle in sync when a hook disables itself
		hook:OnChanged(function(state)
			if toggle:GetState() ~= state then
				toggle:SetState(state)
			end
		end)
	end

	env.QoLBloxFruitCleanup = function()
		for _, hook in hooks do
			hook:Disable()
		end
	end
end

Main()
