--!strict

local M = {}

local Hook = {}
Hook.__index = Hook

local Scope = {}
Scope.__index = Scope

--============================================================
-- Scope: everything registered here is undone on Disable
--============================================================

function Scope.Add(self: any, cleanup: () -> ())
	table.insert(self._cleanups, cleanup)
end

function Scope.Connect(self: any, signal: any, func: (...any) -> ())
	local connection = signal:Connect(func)
	self:Add(function()
		connection:Disconnect()
	end)
	return connection
end

function Scope.Thread(self: any, func: () -> ())
	local thread = task.spawn(func)
	self:Add(function()
		task.cancel(thread)
	end)
	return thread
end

-- Replaces the existing listeners of a signal with `handler`.
-- `fire(...)` calls the original listeners. Returns false if there are none yet.
function Scope.Override(self: any, signal: any, handler: (fire: (...any) -> (), ...any) -> ()): boolean
	local getConnections: any = (getfenv() :: any).getconnections
	assert(getConnections, "executor has no getconnections")

	local originals = getConnections(signal)
	if #originals == 0 then
		return false
	end

	local function fire(...: any)
		for _, connection in originals do
			connection:Fire(...)
		end
	end

	self:Connect(signal, function(...)
		handler(fire, ...)
	end)

	for _, connection in originals do
		connection:Disable()
		self:Add(function()
			connection:Enable()
		end)
	end

	return true
end

--============================================================
-- Hook
--============================================================

local function RunCleanups(scope: any)
	for i = #scope._cleanups, 1, -1 do
		local ok, err = pcall(scope._cleanups[i])
		if not ok then
			warn("[HookLib] Cleanup failed: " .. tostring(err))
		end
	end
	table.clear(scope._cleanups)
end

function M.new(name: string, setup: (scope: any) -> ())
	return setmetatable({
		Name = name,
		_setup = setup,
		_scope = nil :: any,
		_listeners = {} :: { (boolean) -> () },
	}, Hook)
end

function Hook.IsEnabled(self: any): boolean
	return self._scope ~= nil
end

function Hook.OnChanged(self: any, listener: (boolean) -> ())
	table.insert(self._listeners, listener)
end

local function Emit(hook: any, state: boolean)
	for _, listener in hook._listeners do
		task.spawn(listener, state)
	end
end

function Hook.Enable(self: any): (boolean, string?)
	if self._scope then
		return true, nil
	end

	local scope = setmetatable({ _cleanups = {} }, Scope)
	self._scope = scope

	local ok, err = pcall(self._setup, scope)
	if not ok then
		RunCleanups(scope)
		self._scope = nil
		return false, tostring(err)
	end

	Emit(self, true)
	return true, nil
end

function Hook.Disable(self: any)
	local scope = self._scope
	if not scope then
		return
	end

	self._scope = nil
	RunCleanups(scope)
	Emit(self, false)
end

function Hook.SetEnabled(self: any, state: boolean): (boolean, string?)
	if state then
		return self:Enable()
	end

	self:Disable()
	return true, nil
end

function Hook.Toggle(self: any): (boolean, string?)
	return self:SetEnabled(not self:IsEnabled())
end

return M
