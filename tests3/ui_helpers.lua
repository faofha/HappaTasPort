-- ================================================================================================
-- TASpectrum UI suites (-- needs: ui): pointer and keyboard helpers. Positions are in the interface's own
-- space (GuiObject.AbsolutePosition: the top bar inset taken off); the mock's mouse is in
-- GetMouseLocation space, so the inset is added back here.
-- ================================================================================================
UIH = {}
function UIH.move(pos) M.moveMouse(pos.X, pos.Y + M.inset) end
function UIH.press(pos) UIH.move(pos); M.mouseDown(1, false) end
function UIH.release(pos) UIH.move(pos); M.mouseUp(1, false) end
function UIH.center(gui) return gui.AbsolutePosition + gui.AbsoluteSize / 2 end
local function at(x) if typeof(x) == "Vector2" then return x end return UIH.center(x) end
function UIH.click(guiOrPos)
	local p = at(guiOrPos)
	UIH.press(p)
	UIH.release(p)
end
function UIH.drag(from, to, steps)
	local a, b = at(from), at(to)
	steps = steps or 6
	UIH.press(a)
	for i = 1, steps do UIH.move(a:Lerp(b, i / steps)) end
	UIH.release(b)
end
function UIH.wheel(guiOrPos, z) UIH.move(at(guiOrPos)); M.wheel(z) end
-- types into a TextBox the way Roblox does: focus, Text set, focus lost (enter = true for Enter)
function UIH.typeInto(box, text, enter)
	box:CaptureFocus()
	box.Text = text
	if enter == nil then enter = true end
	M.focusedBox = nil
	box.FocusLost:Fire(enter, nil)
end
function UIH.key(kc) M.pressKey(kc); M.releaseKey(kc) end
-- every GuiObject under root whose Text is text (first one)
function UIH.find(root, text)
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and d.Text == text then return d end
	end
	return nil
end
-- V3.12: the shared interface root (pointer, kit pieces, windows, toasts, the Merge window) is live only while the
-- Tasability interface is; suites that test that machinery switch to it and hide its own window, so the window
-- doesn't cover what they build (the pointer ignores hidden GUI)
function UIH.sharedRoot(E)
	E.settings:set("interface", "Tasability")
	M.steps(2)
	local cp = E.ui.compact
	if cp then
		if not cp.folded then cp:setFolded(true) end -- (folded: it doesn't free the mouse)
		cp.gui.Visible = false
		for _, p in pairs(cp.panels or {}) do if p.gui then p.gui.Visible = false end end
	end
	M.steps(1)
	return cp
end
-- scrolls the nearest ScrollingFrame above gui so gui sits near its top (a click there then lands on it)
function UIH.scrollInto(gui)
	local sf = gui.Parent
	while sf and not sf:IsA("ScrollingFrame") do sf = sf.Parent end
	if not sf then return end
	sf.CanvasPosition = Vector2.new(0, math.max(0, gui.AbsolutePosition.Y - sf.AbsolutePosition.Y + sf.CanvasPosition.Y - 40))
	M.steps(1)
end
-- V3.12: Help, About, the Library and the Inspector live only in Tasability (tabs and side panels): shows one there
-- and returns its window object (what ui.helpWin / libraryWin / aboutWin / inspector used to be)
function UIH.hosted(E, id)
	if E.settings:get("interface") ~= "Tasability" then
		E.settings:set("interface", "Tasability")
		M.steps(2)
	end
	local cp = E.ui.compact
	cp.gui.Visible = true -- (UIH.sharedRoot may have hidden it)
	if cp.folded then cp:setFolded(false) end
	if id == "library" or id == "inspector" then cp:setPanel(id, true) else cp:showTab(id == "about" and "more" or id) end
	M.steps(2)
	-- (HELP and MORE are Tasability pages of their own, not hosted windows; "about" is MORE's old name)
	if id == "help" then return cp.helpPage end
	if id == "more" or id == "about" then return cp.morePage end
	local h = cp.hosted[id]
	return h and h.obj, h
end
-- the hosted window object for id once it is built (nil before)
function UIH.win(E, id)
	local cp = E.ui.compact
	local h = cp and cp.hosted[id]
	return h and h.obj
end
-- the window manager with "library" / "inspector" opening and closing Tasability's side panels (V3.12: they are
-- only there now); everything else goes to the real one
function UIH.panelWm(E)
	local real = E.ui.wm
	local function panel(id) return id == "library" or id == "inspector" end
	return setmetatable({
		open = function(_, id)
			if panel(id) then return UIH.hosted(E, id) end
			return real:open(id)
		end,
		close = function(_, id)
			if panel(id) then
				if E.ui.compact then E.ui.compact:setPanel(id, false) end
				M.steps(1)
				return
			end
			return real:close(id)
		end,
		isOpen = function(_, id)
			if panel(id) then return E.ui.compact ~= nil and E.ui.compact.panels[id].open == true end
			return real:isOpen(id)
		end,
	}, { __index = function(_, k)
		local v = real[k]
		if type(v) == "function" then return function(_, ...) return v(real, ...) end end
		return v
	end })
end
