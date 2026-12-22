--!strict
-- MotionRoundEnd_Test: the sim freezes both fighters' state when a round ends. Once the final hit was held, every
-- frozen state gives way to the result pose, and a body caught mid-fall finishes falling and stays down.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lab = ReplicatedStorage.FightingLab
local Config = require(Lab.CombatConfig)
local States = require(Lab.Client.Motion.States)
local Runner = require(ServerStorage.UnitTest.RunUnitTest)

local function fighterView(extra: { [string]: any }): any
	local v: { [string]: any } = { pos = Vector3.zero, facing = Vector3.xAxis, state = "Idle", moveFrame = 0, walkPhase = 0, stun = 0,
		crouched = false, moveX = 0, characterId = "Kael", rootHeight = 4.1, legLength = 3.18, velocityY = 0 }
	for k, value in extra do v[k] = value end
	return v
end

local function request(view: any, winner: number, settling: boolean, clock: number?, keyStarted: number?, key: string?): any
	return States.request(view, { now = 10, phase = "RoundOver", winner = winner }, 1, "Kael", 1.35,
		{ clock = clock or 10, keyStarted = keyStarted or 9, key = key, settling = settling, config = Config } :: any)
end

return function(t: Runner.T)
	t.test("every frozen standing state gives way to the result pose", function()
		local frozen: { [string]: { [string]: any } } = {
			stance = { state = "Stance", stance = "Pocket", stanceFrames = 40 },
			["high crush"] = { state = "Crouch", crush = "High" },
			["low crush"] = { state = "Idle", crush = "Low" },
			dash = { state = "Dash" },
			blockstun = { state = "Blockstun", stun = 8 },
			hitstun = { state = "Hitstun", stun = 8 },
			stagger = { state = "Stagger", stun = 8 },
			airborne = { state = "Airborne", pos = Vector3.new(0, 3, 0), velocityY = -4 },
			getup = { state = "Getup", stun = 10 },
		}
		for name, extra in frozen do
			t.expect.equal(request(fighterView(extra), 1, true).key, "Victory", name .. ", won")
			t.expect.equal(request(fighterView(extra), 2, true).key, "Defeat", name .. ", lost")
			t.expect.truthy(request(fighterView(extra), 1, false).key ~= "Victory", name .. ": the final hit is held first")
		end
		for _, state in { "KO", "Landing", "Knockdown" } do
			local key = request(fighterView({ state = state, stun = 4 }), 2, true).key
			t.expect.truthy(key ~= "Defeat", state .. " stays on the floor, got " .. key)
		end
	end)

	t.test("a fall frozen by the end of the round finishes and stays down", function()
		for _, side in { "FaceUp", "FaceDown" } do
			for _, from in { "Hit:1", "Airborne:1" } do
				-- two frames into the fall
				local view = fighterView({ state = "Landing", stun = Config.LandingFrames - 2, knockdown = side })
				local fallFrames = States.fallFrames(Config)
				-- the clock bookkeeping of MotionPlayer.sample
				local clock, started, key, timeKey = 10, 10, from, nil :: string?
				local last: any = nil
				for _ = 1, 180 do
					clock += 1 / 60
					local req = request(view, 2, clock > 11.1, clock, started, key)
					if req.key ~= key and (req.timeKey == nil or req.timeKey ~= timeKey) then started = clock end
					key, timeKey = req.key, req.timeKey
					t.expect.equal(string.sub(key, 1, 5), "Down:", side .. " from " .. from .. ": stays down")
					last = req
				end
				local done = last.timeMode == "progress" and last.progress >= 1 or (last.frames or 0) >= fallFrames
				t.expect.truthy(done, string.format("%s from %s: the fall ends (%s, frame %s of %s)", side, from, last.key, tostring(last.frames), tostring(fallFrames)))
			end
		end
	end)
end
