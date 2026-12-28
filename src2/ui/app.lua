-- ================================================================================================
--  APP  (TASpectrum ui): starts the interface after the engine (E.ui). It owns the root, the pointer and
--  the Menu key, tells the engine when the pointer is on the interface (E.inputs.mouseOverOwn: a click
--  there is never a Pause / Unpause) and when a window is open (E.modalOpen: the mouse is free), and has
--  its text boxes count as typing (E.typing:watch). Everything is undone on Unload (its own scope).
--  The Menu key shows / hides the whole interface; it works even when the game took the key, never while
--  the player types (V2.37.1).
--  Interface: TASpectrum (the menu, stats and save slots; V2's look, called Classic before V3.12) or Tasability
--  (ui/compact: one window with tabs). Only one is live; the other is hidden and does no per-frame work (bus
--  "uiShown" with tasabilityActive()), and the engine's hooks answer for the live one. Tasability runs on this
--  module's machinery (root, pointer, theme, toasts, the Merge window); TASpectrum has its own ScreenGui.
--  A touch screen without a keyboard always gets TASpectrum (it goes with V2's mobile buttons): the setting is kept
--  as saved but has no effect there. (V3.12: the New interface is gone.)
-- ================================================================================================
local Env = import("platform/env")
local W = import("ui/write")
local Root = import("ui/root")
local Pointer = import("ui/pointer")
local Theme = import("ui/theme")
local Tween = import("ui/tween")
local Windows = import("ui/windows")
local Layout = import("ui/layout")
local Toast = import("ui/toast")
local MergeWin = import("ui/win/merge")
local Classic = import("ui/classic/classic")
local Compact = import("ui/compact/compact")
local Square = import("ui/compact/square")
local Touch = import("ui/touch")

local UI = {}
UI.__index = UI

function UI.start(E)
	local life = E.life:scope("ui")
	local self = setmetatable({ E = E, life = life, shown = true, wm = nil, modal = false, live = nil, classic = nil }, UI)
	E.ui = self
	self.root = Root.new(E)
	life:own(function() self.root:destroy() end)
	if self.root.refused then
		E.bus:emit("status", "The interface needs gethui or CoreGui (this executor has neither)", true)
		return self
	end
	self.pointer = Pointer.new(E, self.root, life)
	Layout.probeParent = self.root.gui
	self.theme = Theme.new(E, life)
	self.tween = Tween.new(E, life)
	self.wm = Windows.new(E, self)
	self.toast = Toast.new(self)
	-- (a phone: TASpectrum only, and Test's double-tap quit)
	self.classicOnly = Touch.wanted(Env.svc("UserInputService"))
	if self.classicOnly then self.touch = Touch.new(self) end
	MergeWin.define(self)
	E.inputs.mouseOverOwn = function(m)
		-- (the MicroProfiler, open over either interface: a click on it is its own, V2's ClickOnOwnUI)
		local prof = E.profiler
		if prof and prof.active and prof.IsMouseOver(m) then return true end
		if self.live == "HappaTAS" then return self.classic ~= nil and self.classic:pointerOver(m) end
		return self:pointerOver()
	end
	-- (asked several times a frame by the camera and the cursor: a stored answer, kept up to date below)
	E.modalOpen = function() return self.modal end -- (E.modal: the same answer as a field, for per-frame readers)
	life:own(self.wm:changed(function() self:updateModal() end))
	self:updateModal()
	life:own(function()
		E.inputs.mouseOverOwn = nil
		E.modalOpen = nil
		E.modal = nil
	end)
	E.typing:watch(self.root.gui)
	local uis = Env.svc("UserInputService")
	life:connect(uis.InputBegan, function(inp)
		if E.typing:active(inp) then return end
		if E.controls:matches(inp, "menu") then
			if self.live == "HappaTAS" and self.classic then self.classic:toggle() else self:toggle() end
		end
	end)
	-- (the interface chosen, now and whenever the setting changes)
	life:own(E.settings:changed("interface", function(v) self:setInterface(v) end))
	self:setInterface(E.settings:get("interface"))
	return self
end

-- the Tasability interface is live and shown: its per-frame work runs only then
function UI:tasabilityActive() return self.live == "Tasability" and self.shown end

-- the Tasability interface is live
function UI:isCompact() return self.live == "Tasability" end

-- the live interface is shown
function UI:liveShown()
	if self.live == "HappaTAS" then return self.classic ~= nil and self.classic.shown end
	return self.shown
end

-- typing in a box of ours and waiting for a key to bind end (they belong to the interface going away)
function UI:endTyping()
	local E = self.E
	local own = E.typing.own
	if own then pcall(function() own:ReleaseFocus() end) end
	E.typing.own = nil
	if self.classic and self.classic.stopWaiting then self.classic.stopWaiting() end
	if self.compact then self.compact:endTyping() end
	E.typing.rebinding = false
end

-- "HappaTAS" or "Tasability" (anything else is TASpectrum): the other hidden, in the same frame
function UI:setInterface(name)
	if name ~= "Tasability" then name = "HappaTAS" end
	if self.classicOnly then name = "HappaTAS" end
	if name == self.live then return end
	self:endTyping()
	if name == "Tasability" and not self.compact then
		self.compact = Compact.new(self)
		local cp = self.compact
		self.life:own(function() cp:destroy() end)
	end
	if name == "HappaTAS" and not self.classic then
		self.classic = Classic.new(self)
		local c = self.classic
		self.life:own(function() c:destroy() end)
		self.E.typing:watch(c.gui)
	end
	self.live = name
	-- (Tasability: every corner square; the corners' own radii are kept first and put back first)
	if self.root and self.root.layer then
		self.square = self.square or Square.new(self.root.layer)
		self.square:set(name == "Tasability")
	end
	if self.theme then self.theme:setCompact(name == "Tasability") end
	if self.compact then self.compact:setLive(name == "Tasability") end
	self:applyShown()
	if self.classic then self.classic.gui.Enabled = name == "HappaTAS" and self.classic.shown end
	if self.classic and name ~= "HappaTAS" and self.classic.picker then self.classic.picker:close() end
	-- (a merge goes on across the switch: the live interface shows its own way to finish it)
	if self.E.merge then
		if name == "HappaTAS" then self.classic.saves.showMerge() elseif self.startMerge then self.startMerge(nil) end
	end
	self:updateModal()
	self.E.bus:emit("uiShown", self:tasabilityActive())
end

-- the root's layer (Tasability's window, the toasts, the Merge window) shown while Tasability is live and shown
function UI:applyShown()
	local active = self:tasabilityActive()
	self.root.shown = active -- (the pointer ignores a hidden interface: Pointer:over)
	self.root.gui.Enabled = self.live == "Tasability" -- (its small Inspector shows while the menu is closed, 3.5)
	W.set(self.root.layer, "Visible", active)
	W.bump()
end

function UI:updateModal()
	if self.live == "HappaTAS" then
		self.modal = self.classic ~= nil and self.classic:modal()
	else
		self.modal = self.shown and self.compact ~= nil and self.compact:modal()
	end
	self.E.modal = self.modal
end

-- Tasability shown / hidden (the Menu key while it is live)
function UI:setShown(on)
	self.shown = on == true
	self:applyShown()
	self:updateModal()
	self.E.bus:emit("uiShown", self:tasabilityActive())
end

function UI:toggle() self:setShown(not self.shown) end

-- the pointer is on the interface (or a press that started on it isn't released yet)
function UI:pointerOver()
	return self:tasabilityActive() and self.pointer ~= nil and self.pointer:busy()
end

-- a window is open
function UI:anyWindowOpen()
	return self:tasabilityActive() and self.wm ~= nil and self.wm:anyOpen()
end

return UI
