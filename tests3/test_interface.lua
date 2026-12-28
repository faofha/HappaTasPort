-- needs: ui
-- ================================================================================================
-- TASpectrum: Interface: TASpectrum / Tasability (V3.12: the New interface is gone, Classic is called TASpectrum).
-- One interface is live, the other hidden and idle; the switch takes effect in the same frame, keeps recording /
-- merging / typing / rebinding sane, and the Menu key shows / hides the live one (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local T = getgenv().__TASpectrum_T
local E = T.engine
local ui = E.ui
local wm = ui.wm
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
local function classicGui()
	for _, root in ipairs({ gethui and gethui(), game:GetService("CoreGui") }) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d.Name == "TASpectrumClassic" and d:IsA("ScreenGui") then return d end
			end
		end
	end
	return nil
end
local function uiHandlers()
	local n = 0
	for _, list in pairs(T.pipe.stages) do
		for _, e in ipairs(list) do
			if e.on and (e.name:find("^ui%.compact") or e.name:find("^ui%.inspector")) then n = n + 1 end
		end
	end
	return n
end

section("default TASpectrum")
eq(E.settings:get("interface"), "HappaTAS", "the setting")
eq(ui.live, "HappaTAS", "TASpectrum is live")
local cg = classicGui()
check(cg ~= nil and cg.Enabled, "its ScreenGui shown")
eq(cg and cg.AutoLocalize, false, "no auto-translation")
eq(ui.root.gui.Enabled, false, "the shared windows (Tasability's) hidden")

section("the switch takes effect at once")
local classic = ui.classic
E.settings:set("interface", "Tasability")
eq(ui.live, "Tasability", "Tasability live")
eq(ui.root.gui.Enabled, true, "Tasability shown in the same frame")
eq(cg.Enabled, false, "TASpectrum hidden in the same frame")
E.settings:set("interface", "HappaTAS")
eq(ui.root.gui.Enabled, false, "back: Tasability hidden")
eq(cg.Enabled, true, "TASpectrum shown")
eq(ui.classic, classic, "TASpectrum isn't built again")
eq(classicGui(), cg, "the same ScreenGui")

section("a hidden interface does nothing")
E.modes:request("create")
M.steps(3)
E.modes:request("unpause")
M.steps(5)
eq(uiHandlers(), 0, "TASpectrum live: no Tasability or Inspector handler")
M.writeLog = {}
M.steps(60, 1 / 60)
local writes = 0
for _, e in ipairs(M.writeLog) do if e[1]:IsDescendantOf(ui.root.gui) then writes = writes + 1 end end
M.writeLog = nil
eq(writes, 0, "nothing written under the hidden Tasability interface over 60 recorded frames")
E.settings:set("interface", "Tasability")
M.steps(2)
check(uiHandlers() > 0, "Tasability live again: its handler back")
UIH.key(Enum.KeyCode.M)
M.steps(2)
eq(ui.shown, false, "the Menu key hid it")
eq(uiHandlers(), 1, "hidden by the Menu key: only the small Inspector's (3.5)")
E.settings:set("inspectorClosed", 0)
M.steps(1)
eq(uiHandlers(), 0, "that switched off: none")
E.settings:set("inspectorClosed", 1)
UIH.key(Enum.KeyCode.M)
M.steps(2)
check(uiHandlers() > 0, "shown again")

section("switching at awkward moments")
-- (recording goes on)
local n0 = E.tl:count()
E.settings:set("interface", "HappaTAS")
M.steps(10, 1 / 60)
eq(E.paused, false, "still recording")
check(E.tl:count() > n0 + 5, "frames keep coming")
E.settings:set("interface", "Tasability")
E.modes:request("pause")
M.steps(2)
-- (a merge goes on)
local frames = E.tl:toV2All()
check(E.mergeRun:startMerge(frames, "after"), "a merge started")
E.settings:set("interface", "HappaTAS")
M.steps(3)
eq(E.merge, true, "still merging")
eq(ui.classic.byPath.MergeStats.Visible, true, "TASpectrum shows Merge Stats for a merge started elsewhere (review)")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(wm:isOpen("merge"), true, "Tasability shows its Merge window (review)")
eq(ui.mergeWin.state, "merging", "in its merging state")
E.mergeCanComplete = false
ui.mergeWin.buttons.finish.onClick()
M.steps(2)
eq(E.merge, false, "finished from there")
-- (a text box focused: typing ends)
local box = ui.compact.search.box
box:CaptureFocus()
M.steps(1)
eq(E.typing:active(nil), true, "typing in Tasability's search")
E.settings:set("interface", "HappaTAS")
M.steps(1)
eq(E.typing:active(nil), false, "the switch ended the typing")
E.settings:set("interface", "Tasability")
M.steps(2)
-- (a key being rebound: the wait ends)
local cp = ui.compact
cp:showTab("controls")
M.steps(2)
local kr = cp.keys.rows.pause
UIH.click(kr.gui.AbsolutePosition + Vector2.new(10, 11))
M.steps(1)
eq(E.typing.rebinding, true, "waiting for a key")
E.settings:set("interface", "HappaTAS")
M.steps(1)
eq(E.typing.rebinding, false, "the switch ended the wait")
eq(E.controls:get("pause"), "Left Click", "the key unchanged")
-- (Tasability's window frees the mouse; TASpectrum with its menu closed doesn't)
E.settings:set("interface", "Tasability")
M.steps(1)
eq(E.modal, true, "Tasability's window open: the mouse is free")
E.settings:set("interface", "HappaTAS")
M.steps(1)
eq(E.modal, false, "TASpectrum, its menu closed: the mouse isn't")
eq(E.modalOpen(), false, "E.modalOpen agrees")

section("the Menu key: in TASpectrum it opens / closes V2's menu (V2's rule), Tasability stays hidden")
eq(ui.classic.menu.Visible, false, "the menu closed")
UIH.key(Enum.KeyCode.M)
M.steps(1)
eq(ui.classic.menu.Visible, true, "Menu: opened")
eq(E.modal, true, "the mouse is free")
eq(ui.root.gui.Enabled, false, "Tasability stays hidden")
UIH.key(Enum.KeyCode.M)
M.steps(1)
eq(ui.classic.menu.Visible, false, "Menu: closed")
eq(E.modal, false, "the mouse back to the game")
E.settings:set("interface", "Tasability")
M.steps(2)
eq(ui.root.gui.Enabled, true, "Tasability shown on the switch back")
finish()
