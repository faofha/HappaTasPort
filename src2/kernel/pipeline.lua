-- ================================================================================================
--  PIPELINE  (TASpectrum kernel): the one place that decides what runs in each Roblox event, in what
--  order. Stages, in the order measured in the client: PreRender, PreSimulation, physics,
--  PostSimulation, Heartbeat, then LateRender (BindToRenderStep at Last + 1). A frame without a physics
--  step has no PreSimulation / PostSimulation (Roblox steps physics at 240 Hz), so those handlers aren't
--  called; Heartbeat runs every frame.
--  Handlers run by ascending order number (ties in the order they were added), each on a thread of its
--  own: an error or a yield is reported and the next handler still runs; when a handler's last 5 calls
--  all failed, every handler of its module (all stages) is switched off (bus event "moduleDisabled" with
--  the module's name). Handlers must not yield.
-- ================================================================================================
local Env = import("platform/env")

local Pipeline = {}
Pipeline.__index = Pipeline
local STAGES = { "PreRender", "PreSimulation", "PostSimulation", "Heartbeat", "LateRender" }
local MAX_FAILS = 5
local LATE_BIND = "TASpectrumLate"

function Pipeline.new(life, errs, bus)
	local stages = {}
	for _, s in ipairs(STAGES) do stages[s] = {} end
	return setmetatable({ life = life, errs = errs, bus = bus, stages = stages, runners = {}, kept = {}, seq = 0, stopped = false,
		frame = 0, snaps = {} }, Pipeline)
end

-- (each stage runs a snapshot of its list, made again only after an add or a remove: a handler that adds or
-- removes one mid-stage doesn't change the list being run, and no list is copied every frame)
local function removeEntry(self, stage, e)
	local list = self.stages[stage]
	e.on = false
	local i = table.find(list, e)
	if i then table.remove(list, i) end
	self.snaps[stage] = nil
end

-- module: the module the handler belongs to (defaults to its name); switched off together
function Pipeline:add(stage, order, name, fn, module)
	local list = self.stages[stage]
	if not list then error("TASpectrum: unknown pipeline stage " .. tostring(stage), 2) end
	self.seq = self.seq + 1
	local e = { order = order, seq = self.seq, name = name, fn = fn, fails = 0, on = true, module = module or name }
	local at = #list + 1
	for i, other in ipairs(list) do
		if other.order > order then at = i break end
	end
	table.insert(list, at, e)
	self.snaps[stage] = nil
	return function() removeEntry(self, stage, e) end
end

-- a module that is never switched off after errors (the engine: its errors are reported, the frame goes on)
function Pipeline:keep(module) self.kept[module] = true end

function Pipeline:disableModule(module, err)
	for _, s in ipairs(STAGES) do
		local list = self.stages[s]
		for i = #list, 1, -1 do
			if list[i].module == module then removeEntry(self, s, list[i]) end
		end
	end
	self.bus:emit("moduleDisabled", module, err)
end

local function cancel(co)
	if not pcall(task.cancel, co) then pcall(coroutine.close, co) end
end

-- One runner thread per stage runs the handlers one after another: each handler is resumed in it and the
-- runner yields DONE when the handler returns (a new thread per call was ~12,000 threads a second at 240
-- FPS: garbage-collection lag). The runner is kept for the next frame. A handler that errors kills it, one
-- that yields leaves it suspended somewhere else: either way it is dropped and the next handler gets a new one.
local DONE = {}
local function runnerLoop(fn, dt)
	while true do
		fn(dt)
		fn, dt = coroutine.yield(DONE)
	end
end

-- With pipe.timing on (the Inspector's Performance section shows), every 4th frame's stages are timed with
-- os.clock: their time is added to pipe.timeSum and the frames to pipe.timeFrames (an average needs no more);
-- off, nothing extra runs.
-- With pipe.profiler set (the MicroProfiler is open), each stage and the handlers it times are reported to it:
-- stageBegin(stage, dt) / stageEnd(stage) around the stage, entryBegin(e) / entryEnd(e) around a handler whose
-- name is in pipe.profiler.entries.
local SAMPLE_EVERY = 4
function Pipeline:run(stage, dt)
	if stage == "PreRender" then self.sampling = self.timing and self.frame % SAMPLE_EVERY == 0 end
	local pr = self.profiler
	if pr then pr.stageBegin(stage, dt) end
	if self.sampling and self.timing then
		local t0 = os.clock()
		self:runStage(stage, dt)
		self.timeSum = (self.timeSum or 0) + (os.clock() - t0)
		if stage == "PreRender" then self.timeFrames = (self.timeFrames or 0) + 1 end
	else
		self:runStage(stage, dt)
	end
	if pr then pr.stageEnd(stage) end
end

function Pipeline:runStage(stage, dt)
	if self.stopped then return end
	if stage == "PreRender" then self.frame = self.frame + 1 end
	local list = self.stages[stage]
	if #list == 0 then return end
	local snap = self.snaps[stage]
	if not snap then
		snap = table.clone(list)
		self.snaps[stage] = snap
	end
	local runner = self.runners[stage]
	self.runners[stage] = nil -- (taken while running: a nested run of the same stage makes its own)
	local pr = self.profiler
	for _, e in ipairs(snap) do
		if self.stopped then return end
		if e.on then
			if not runner then runner = coroutine.create(runnerLoop) end
			-- (whether the profiler times this handler: worked out again only when pipe.profiler changes)
			if e.pr ~= pr then
				e.pr = pr
				e.timed = pr ~= nil and pr.entries[e.name] ~= nil
			end
			local t = pr and e.timed
			if t then pr.entryBegin(e) end
			local ok, res = coroutine.resume(runner, e.fn, dt)
			if t then pr.entryEnd(e) end
			local err = res
			if not ok then
				runner = nil
			elseif res ~= DONE then
				cancel(runner)
				runner = nil
				ok, err = false, "yielded (handlers must not yield)"
			end
			if ok then
				e.fails = 0
			else
				e.fails = e.fails + 1
				self.errs:report(e.name, err)
				if e.fails >= MAX_FAILS and not self.kept[e.module] then self:disableModule(e.module, err) end
			end
		end
	end
	self.runners[stage] = runner
end

function Pipeline:start()
	local rs = Env.svc("RunService")
	local life = self.life
	life:connect(rs.PreRender, function(dt) self:run("PreRender", dt) end)
	life:connect(rs.PreSimulation, function(dt) self:run("PreSimulation", dt) end)
	life:connect(rs.PostSimulation, function(dt) self:run("PostSimulation", dt) end)
	life:connect(rs.Heartbeat, function(dt) self:run("Heartbeat", dt) end)
	local okB = pcall(function()
		rs:BindToRenderStep(LATE_BIND, Enum.RenderPriority.Last.Value + 1, function(dt) self:run("LateRender", dt) end)
	end)
	if okB then
		life:own(function() pcall(function() rs:UnbindFromRenderStep(LATE_BIND) end) end)
	end
end

function Pipeline:stop()
	self.stopped = true
end

return Pipeline
