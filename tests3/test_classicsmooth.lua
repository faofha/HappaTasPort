-- needs: ui
-- ================================================================================================
-- TASpectrum: the HappaTAS interface's animations (3.5).
--   * NohBoard's options sit behind one drop-down button on the right side of the Settings tab; a press slides them
--     out, another back in, and the tab's scroll length follows
--   * Smooth Animations (on by default): off = nothing tweens, every change is there at once
--   * no interface sounds any more, and no setting for them (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local ui = E.ui
local s = E.settings
local Settings = __T3("engine/settings")
local guard = 0
while not E.char:loaded() and guard < 200 do M.step(1 / 60); guard = guard + 1 end
s:set("interface", "HappaTAS")
M.steps(1)
local c = ui.classic
local rows = c.settingsRows
local list, frame = c.byPath["MainMenu.SettingsFrame.List"], c.byPath["MainMenu.SettingsFrame"]
c.menu.Visible = true
c:tab("Settings")
M.tweenLog = {}
local function tweens() local n = #M.tweenLog; M.tweenLog = {}; return n end

section("NohBoard's options behind one button")
local drop = rows["drop:NohBoard"]
check(drop ~= nil, "the drop-down row")
do
	check(rows.showNohBoard.frame.Parent == list, "Show NohBoard stays in the list")
	eq(drop.label.Text, "NohBoard Options", "its name")
	check(drop.button:IsA("TextButton") and drop.button.Position.X.Scale > 0.5, "a button on the right side")
	local n = 0
	for _, def in ipairs(Settings.SCHEMA) do
		if def.section == "NohBoard" and def.key ~= "showNohBoard" then
			n = n + 1
			check(rows[def.key].frame.Parent == drop.box, def.key .. ": in the drop-down")
		end
	end
	check(n >= 15, "all of them (" .. n .. ")")
	eq(drop.box.ClipsDescendants, true, "what isn't out yet is cut off")
	eq(drop.box.Visible, false, "closed at first")
	eq(drop.box.Size.Y.Offset, 0, "no height")
	local shut, canvas = list.Size.Y.Offset, frame.CanvasSize.Y.Offset
	tweens()
	drop.button.MouseButton1Click:Fire()
	check(tweens() > 0, "it slides out")
	M.steps(30, 1 / 60)
	local h = drop.box.Size.Y.Offset
	eq(drop.box.Visible, true, "open")
	eq(h, n * 30, "a row each")
	eq(list.Size.Y.Offset, shut + h, "the list is longer by it")
	eq(frame.CanvasSize.Y.Offset, canvas + h, "and the scroll length")
	eq(drop.arrow.Rotation, 180, "the arrow turned")
	drop.button.MouseButton1Click:Fire()
	check(tweens() > 0, "it slides back")
	M.steps(30, 1 / 60)
	eq(drop.box.Visible, false, "closed")
	eq(list.Size.Y.Offset, shut, "the list as before")
	eq(frame.CanvasSize.Y.Offset, canvas, "the scroll length too")
	M.steps(60, 1 / 60)
	eq(tweens(), 0, "nothing tweens while nothing moves")
	-- (opened again right after it was closed: the end of the first slide doesn't hide it)
	drop.button.MouseButton1Click:Fire()
	drop.button.MouseButton1Click:Fire()
	drop.button.MouseButton1Click:Fire()
	M.steps(60, 1 / 60)
	eq(drop.box.Visible, true, "quick presses: open")
	eq(drop.box.Size.Y.Offset, h, "all of it")
	-- (the rows in it still work)
	rows.nohboardAllKeys.switch.MouseButton1Click:Fire()
	eq(s:get("nohboardAllKeys"), 1, "a switch in it")
	s:set("nohboardAllKeys", 0)
	drop.button.MouseButton1Click:Fire()
	M.steps(30, 1 / 60)
end

section("Smooth Animations")
do
	local def = Settings.byKey.smoothAnimations
	check(def ~= nil and def.kind == "toggle", "a switch")
	eq(def and def.default, 1, "on by default")
	eq(def and def.name, "Smooth Animations", "its name")
	check(rows.smoothAnimations ~= nil, "in the Settings tab")
	tweens()
	s:set("statsTextSize", 12)
	rows.replayChat.switch.MouseButton1Click:Fire()
	check(tweens() > 0, "on: a switch's knob slides")
	c:status("Hello")
	check(tweens() > 0, "a message fades in")
	s:set("smoothAnimations", 0)
	M.steps(400, 1 / 60)
	tweens()
	local knob = rows.replayChat.knob
	rows.replayChat.switch.MouseButton1Click:Fire()
	eq(knob.Position.X.Scale, s:on("replayChat") and 1 or 0, "off: the knob is there at once")
	c:status("Hello again")
	eq(c.byPath.Status.TextTransparency, 0, "the message too")
	drop.button.MouseButton1Click:Fire()
	eq(drop.box.Visible, true, "the NohBoard options too")
	check(drop.box.Size.Y.Offset > 0, "all of them")
	eq(drop.arrow.Rotation, 180, "with the arrow")
	drop.button.MouseButton1Click:Fire()
	eq(drop.box.Visible, false, "and gone at once")
	M.steps(400, 1 / 60)
	eq(tweens(), 0, "nothing tweened")
	eq(__T3("ui/tween").length(s), 0, "Tasability's moves take no time either")
	s:set("smoothAnimations", 1)
	check(__T3("ui/tween").length(s) > 0, "on again")
end

section("no interface sounds")
do
	eq(Settings.byKey.uiSounds, nil, "no Interface sounds setting")
	eq(Settings.byKey.uiSoundVolume, nil, "no Sound volume setting")
	eq(ui.sounds, nil, "nothing that plays them")
	eq(isfolder("TASpectrum/Sounds"), false, "no Sounds folder written")
	local n = 0
	for _, d in ipairs(ui.root.gui:GetDescendants()) do if d:IsA("Sound") then n = n + 1 end end
	eq(n, 0, "no Sound in the interface")
end
finish()
