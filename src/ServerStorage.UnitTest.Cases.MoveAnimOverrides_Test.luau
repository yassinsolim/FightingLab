--!strict
-- Per-fighter animation hints (Motion.MoveAnimOverrides) are looked up by fighter id and move key, so an entry for a
-- renamed or removed move is silently ignored (Kael's FlickerJab, gone since Roster.removedKeys).
local Lab = game:GetService("ReplicatedStorage"):WaitForChild("FightingLab")
local Roster = require(Lab:WaitForChild("Roster"))
local Motion = Lab:WaitForChild("Client"):WaitForChild("Motion")
local Overrides: { [string]: { [string]: any } } = require(Motion:WaitForChild("MoveAnimOverrides")) :: any

return function(t: any)
	t.test("every animation override names a move its fighter has", function()
		for id, moves in Overrides do
			if id == "*" then
				continue
			end
			t.expect.truthy(Roster.has(id), id .. " is a fighter")
			for key in moves do
				t.expect.truthy(Roster.get(id).moves[key], id .. "." .. key)
			end
		end
	end)
end
