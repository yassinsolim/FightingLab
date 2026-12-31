--!strict
-- CPU perception history: CombatAI.observe keeps the last 120 frames of both fighters. The match clock also runs in
-- hitstop, when the CPU observes nothing; rows that expired there used to stay for ever, so a long Training spar grew
-- `aiHistory` without bound (1,731 rows after five minutes).
local Lab = game:GetService("ReplicatedStorage"):WaitForChild("FightingLab")
local Sim = require(Lab:WaitForChild("CombatSim"))
local AI = require(Lab:WaitForChild("CombatAI"))

local HISTORY = 120

local function rows(m: any): (number, number)
	local count, oldest = 0, math.huge
	for frame in m.aiHistory do
		count += 1
		oldest = math.min(oldest, frame)
	end
	return count, oldest
end

return function(t: any)
	local test, expect = t.test, t.expect

	test("a long Training spar keeps only the last 120 frames of CPU history", function()
		local m = Sim.newMatch("Training", "Kael", "Sierra")
		m.difficulty = "Hard"
		m.aiSeed = 11
		local hitstopFrames = 0
		for _ = 1, 3600 do
			Sim.trainerInput(m, 1)
			Sim.trainerInput(m, 2)
			Sim.step(m)
			if m.hitstop > 0 then
				hitstopFrames += 1
			end
			for _, f in m.fighters do
				f.health = math.max(f.health, 60)
			end
		end
		expect.truthy(hitstopFrames > 120, "the spar has hitstop")
		local count, oldest = rows(m)
		expect.truthy(count <= HISTORY, string.format("%d rows kept", count))
		expect.truthy(oldest > m.aiHistoryFrame - HISTORY, "the oldest row is inside the window")
	end)

	test("the first look after a clock gap drops what expired and keeps what the CPU can still see", function()
		local m = Sim.newMatch("Training", "Kael", "Sierra")
		for frame = 1, 200 do
			m.frame = frame
			AI.observe(m)
		end
		local count, oldest = rows(m)
		expect.equal(count, HISTORY)
		expect.equal(oldest, 81)
		m.frame = 218 -- an 18-frame hitstop
		AI.observe(m)
		count, oldest = rows(m)
		expect.equal(count, 103, "99..200 and 218")
		expect.equal(oldest, 99)
		expect.equal(AI.perceive(m, 1, 18).frame, 200)
		expect.equal(AI.perceive(m, 2, 5).frame, 200, "a hitstop gap falls back to the latest older row")
		m.frame = 1000 -- longer than the whole window
		AI.observe(m)
		count, oldest = rows(m)
		expect.equal(count, 1)
		expect.equal(oldest, 1000)
	end)
end
