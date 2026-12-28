-- needs: ui
-- ================================================================================================
-- TASpectrum, phase 5a: the interface's controls (button, field) in a
-- window: clicks, typed values (Review Focus 5), destroy (headless mock)
-- ================================================================================================
check(boot(30), "boots")
local E = getgenv().__TASpectrum_T.engine
local ui = E.ui
local wm = ui.wm
UIH.sharedRoot(E) -- (the shared windows live while Tasability is up, V3.12)
local Button = __T3("ui/kit/button")
local Field = __T3("ui/kit/field")
local win
wm:define("kit", { title = "Kit", w = 500, h = 600, minW = 300, minH = 200, build = function(body, w) win = w end })
wm:open("kit")
check(win ~= nil and win.ctx ~= nil, "the window has a ctx for its controls")
local ctx, body = win.ctx, win.body
local function holder(y, h)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Position = UDim2.new(0, 0, 0, y)
	f.Size = UDim2.new(1, 0, 0, h or 40)
	f.Parent = body
	return f
end

section("button")
local clicks = 0
local btn = Button.new(ctx, holder(0), { text = "Apply", kind = "primary" })
btn.onClick = function() clicks = clicks + 1 end
UIH.click(btn.gui)
eq(clicks, 1, "a click")
UIH.press(UIH.center(btn.gui))
UIH.release(UIH.center(btn.gui) + Vector2.new(0, 200))
eq(clicks, 1, "a press released elsewhere isn't a click")
local reset = Button.new(ctx, holder(40), { kind = "reset" })
eq(reset.gui.Size, UDim2.new(0, 24, 0, 24), "the reset button is 24 px")

section("field: commit on Enter and on focus lost")
local commits = {}
local ESC = { KeyCode = Enum.KeyCode.Escape, UserInputType = Enum.UserInputType.Keyboard }
local fd = Field.new(ctx, holder(280), { placeholder = "Name", w = 160, onCommit = function(t) commits[#commits + 1] = t; return t ~= "bad" end })
UIH.typeInto(fd.box, "Night", true)
eq(commits[1], "Night", "Enter commits")
UIH.typeInto(fd.box, "Day", false)
eq(commits[2], "Day", "focus lost commits")
fd:set("Kept")
UIH.typeInto(fd.box, "bad", true)
eq(fd.box.Text, "Kept", "a refused commit shows the old text again")
local nc = #commits
fd.box:CaptureFocus()
fd.box.Text = "Typo"
M.focusedBox = nil
fd.box.FocusLost:Fire(false, ESC)
eq(#commits, nc, "Esc that ended the focus: no commit")
eq(fd.box.Text, "Kept", "and the old text back")
local search = Field.new(ctx, holder(320), { placeholder = "Search settings", search = true, w = 300 })
eq(search.gui.Size.Y.Offset, 32, "the search box is 32 px high")
eq(search.box.TextYAlignment, Enum.TextYAlignment.Center, "its text vertically centred")
check(search.icon ~= nil and search.icon.Position.X.Scale == 1, "the magnifier on the right")
local typed = {}
search.onInput = function(t) typed[#typed + 1] = t end
search.box.Text = "fra"
eq(typed[#typed], "fra", "onInput as you type")

section("destroy removes the controls' rects")
local before = #ui.pointer.rects
reset:destroy()
fd:destroy()
check(#ui.pointer.rects < before, "fewer rects (" .. before .. " -> " .. #ui.pointer.rects .. ")")
eq(reset.gui.Parent, nil, "the button gone")

section("controls over the game: the engine never sees their clicks")
E.modes:request("create")
M.steps(3)
UIH.click(btn.gui)
M.steps(3)
eq(E.paused, true, "a button click doesn't Unpause")
E.modes:request("idle")
M.steps(3)
finish()
