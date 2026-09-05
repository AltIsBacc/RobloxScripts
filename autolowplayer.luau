local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local MGUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/AltIsBacc/RobloxScripts/master/mgui.luau"))()

export type SearchOptions = {
	MinPlayer: number,
	MaxPlayer: number,
	MinPing: number,
	MaxPing: number,
	ServersPerPage: number,
	ServerPages: number,
	Debug: boolean,
	Callback: (success: boolean, result: any) -> (),
}

function FetchPage(placeId: number, serversPerPage: number, cursor: string?, debug: boolean?)
	local url = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=%d%s",
		placeId,
		serversPerPage,
		cursor and ("&cursor=" .. cursor) or ""
	)

	if debug then
		print("[ServerAPI] GET " .. url)
	end

	local ok, response = pcall(function()
		return HttpService:JSONDecode(game:HttpGet(url))
	end)

	if not ok then
		warn("[ServerAPI] Request failed: " .. tostring(response))
		return nil
	end

	return response
end

function FindCandidate(servers, opts: SearchOptions)
	for _, server in ipairs(servers.data) do
		local playing = tonumber(server.playing) or 0
		local ping = tonumber(server.ping)

		if ping
			and playing >= opts.MinPlayer
			and playing <= opts.MaxPlayer
			and ping >= opts.MinPing
			and ping <= opts.MaxPing
		then
			return server
		end
	end
	return nil
end

--============================================================
-- Search orchestration
--============================================================

local function FindServer(opts: SearchOptions)
	local servers = FetchPage(game.PlaceId, opts.ServersPerPage, nil, opts.Debug)

	if opts.Debug and servers then
		print(HttpService:JSONEncode(servers))
	end

	if not servers or servers.error or #servers.data == 0 then
		opts.Callback(false, servers and servers.error or "No servers returned")
		return
	end

	for _ = 1, opts.ServerPages do
		local candidate = FindCandidate(servers, opts)
		if candidate then
			opts.Callback(true, candidate)
			return
		end

		if not servers.nextPageCursor then
			break -- no more pages to check
		end

		servers = FetchPage(game.PlaceId, opts.ServersPerPage, servers.nextPageCursor, opts.Debug)
		if not servers or servers.error then
			opts.Callback(false, servers and servers.error or "Request failed mid-search")
			return
		end
	end

	opts.Callback(false, "No matching server found")
end

local function ReadSearchOptionsFromUI(fields)
	return {
		MinPlayer = tonumber(fields.MinPlayer:GetText()) or 0,
		MaxPlayer = tonumber(fields.MaxPlayer:GetText()) or math.huge,
		MinPing = tonumber(fields.MinPing:GetText()) or 0,
		MaxPing = tonumber(fields.MaxPing:GetText()) or math.huge,
		ServersPerPage = tonumber(fields.ServersPerPage:GetText()) or 100,
		ServerPages = tonumber(fields.ServerPages:GetText()) or 1,
		Debug = fields.DebugToggle:GetState(),
	}
end

local function Main()
	local winOpt = MGUI.DefaultWindowOptions
	winOpt.WindowTitle = "AutoLowPlayer"
	winOpt.WindowSize = { X = 340, Y = 300 }
	winOpt.ResetOnSpawn = false

	local mainWindow = MGUI.CreateWindow(winOpt)

	local mainSection = mainWindow:CreateSection("Main")
	local statusLabel = mainSection:CreateLabel("Hello!")
	local serverInfoLabel = mainSection:CreateLabel("Server Info: nil")

	local foundServer = nil

	local function UpdateServerInfoLabel(server)
		serverInfoLabel:UpdateLabel(
			string.format("Server Info: Players = %s, Ping: %s", tostring(server.playing), tostring(server.ping))
		)
	end

	local function DoTeleport()
		if not foundServer then
			return
		end

		mainWindow:Notify("Teleporting to " .. tostring(foundServer.id) .. "!")
		task.wait(1)
		TeleportService:TeleportToPlaceInstance(game.PlaceId, foundServer.id, Players.LocalPlayer)
	end

	local teleportButton = mainSection:CreateButton("Teleport!!", DoTeleport)
	teleportButton:SetDisabled(true)

	local configTab = mainWindow:CreateTab("Config")
	local configSection = configTab:CreateSection("Config")

	local fields = {
		MinPlayer = configSection:CreateInputField("Min server players", 0, 0),
		MaxPlayer = configSection:CreateInputField("Max server players", 20, 20),
		MinPing = configSection:CreateInputField("Min server ping", 0, 0),
		MaxPing = configSection:CreateInputField("Max server ping", 1000, 1000),
	}
	local joinWhenFound = configSection:CreateToggle("Join when server found", false)

	local extrasSection = configTab:CreateSection("Extras")
	fields.ServersPerPage = extrasSection:CreateInputField("Servers per page", 100, 100) -- dropdown would be better
	fields.ServerPages = extrasSection:CreateInputField("Server pages", 1, 1)

	local debugSection = configTab:CreateSection("Debug")
	fields.DebugToggle = debugSection:CreateToggle("Debug logs", false)

	mainSection:CreateButton("Search!", function(button)
		button:SetDisabled(true)
		teleportButton:SetDisabled(true)
		statusLabel:UpdateLabel("Searching...")

		local opts = ReadSearchOptionsFromUI(fields)
		opts.Callback = function(success: boolean, result: any)
			if success then
				foundServer = result
				UpdateServerInfoLabel(result)

				if joinWhenFound:GetState() then
					DoTeleport()
				else
					statusLabel:UpdateLabel("Found server!")
					teleportButton:SetDisabled(false)
					mainWindow:Notify("AutoLowPlayer", "Found server! Check the GUI!")
				end
			else
				statusLabel:UpdateLabel("Failed to find servers.")
				teleportButton:SetDisabled(true)
				mainWindow:Notify("AutoLowPlayer", "Failed to find server! Check the GUI!")

				if opts.Debug then
					warn("[AutoLowPlayer] Search failed: " .. tostring(result))
				end
			end

			button:SetDisabled(false)
		end

		FindServer(opts)
	end)

	print(string.format("Alive and running on game id: %d", game.GameId))
end

Main()
