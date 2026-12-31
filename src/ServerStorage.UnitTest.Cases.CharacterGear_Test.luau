--!strict
-- CharacterGear_Test: a fighter whose gloves could not be loaded keeps visible hands; only a hand that gear or a fist
-- covers is hidden.
local ServerStorage = game:GetService("ServerStorage")
local Factory = require(ServerStorage.FightingLab.CharacterFactory) :: any
local Runner = require(ServerStorage.UnitTest.RunUnitTest)

local function rig(): (Model, BasePart, BasePart)
	local model = Instance.new("Model")
	model.Name = "GearRig"
	Instance.new("Humanoid").Parent = model
	local hands = {}
	for i, name in { "LeftHand", "RightHand" } do
		local hand = Instance.new("Part")
		hand.Name = name
		hand.Size = Vector3.new(0.8, 0.4, 0.8)
		hand.Parent = model
		hands[i] = hand
	end
	return model, hands[1], hands[2]
end

return function(t: Runner.T)
	t.test("hideHands hides a hand only when something covers it", function()
		local model, left, right = rig()
		-- -1 is no catalog asset: that glove is skipped
		local spec = { id = "GearTest", hideHands = true, accessories = {}, gear = {
			{ assetId = -1, name = "LeftGlove", target = "LeftHand", hideTarget = true } :: any,
			{ band = { width = 0.3 }, name = "RightGlove", target = "RightHand", hideTarget = true },
		} }
		Factory.dressCharacter(model, spec)
		t.expect.equal(left.Transparency, 0, "the bare hand stays visible")
		t.expect.equal(right.Transparency, 1, "the gloved hand is hidden")
		model:Destroy()
	end)
end
