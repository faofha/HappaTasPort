-- ================================================================================================
--  TOUCH  (TASpectrum ui, spec 2 / 8.2): a touch screen without a keyboard (phones, tablets; a touch laptop has
--  its keys) gets the HappaTAS interface with V2's mobile buttons (ui/classic/mobile). This module decides that
--  (Touch.wanted) and runs Test's double-tap quit: during Test one tap asks "Tap again to quit Test" and a second
--  tap within 1 s ends playback (V2's TouchTap quit); a single tap never does. (V3.12: the New interface's touch
--  pad went with it.)
-- ================================================================================================
local Env = import("platform/env")

local Touch = {}
Touch.__index = Touch

local QUIT_WINDOW = 1

-- a touch screen without a keyboard: Roblox's PreferredInput when it has one (a phone can report KeyboardEnabled),
-- else TouchEnabled without KeyboardEnabled
function Touch.wanted(uis)
	if uis == nil then return false end
	local ok, pref = pcall(function() return uis.PreferredInput end)
	if ok and pref ~= nil then return pref == Enum.PreferredInput.Touch end
	return uis.TouchEnabled == true and uis.KeyboardEnabled ~= true
end

-- (3.42) the player is using the touch screen now: Touch.wanted, or the last input was a touch (a phone that
-- reports a keyboard, a touch laptop used by touch)
function Touch.active(uis)
	if Touch.wanted(uis) then return true end
	if uis == nil then return false end
	local ok, last = pcall(function() return uis:GetLastInputType() end)
	return ok and last == Enum.UserInputType.Touch
end

function Touch.new(ui)
	local self = setmetatable({ ui = ui, E = ui.E, lastTap = nil }, Touch)
	ui.life:connect(Env.svc("UserInputService").TouchTap, function() self:tap() end)
	ui.life:own(function() self.dead = true end)
	return self
end

-- a tap during Test: the first asks, a second within QUIT_WINDOW s ends playback
function Touch:tap()
	local E = self.E
	if self.dead then return end
	if E.mode ~= 3 then
		self.lastTap = nil
		return
	end
	local now = os.clock()
	if self.lastTap and now - self.lastTap <= QUIT_WINDOW then
		self.lastTap = nil
		E.quitTest = true
		E.modes:finishTest()
		E.quitTest = false
		E.bus:emit("status", "Test Quit")
		return
	end
	self.lastTap = now
	E.bus:emit("status", "Tap again to quit Test")
end

function Touch:destroy() self.dead = true end

return Touch
