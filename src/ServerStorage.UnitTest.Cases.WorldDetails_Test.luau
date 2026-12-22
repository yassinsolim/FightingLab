--!strict
-- WorldDetails_Test: built props whose pieces must meet: a bench backrest leans away from the sitter and the lobby
-- stall's posts end under its awning.
local ServerStorage = game:GetService("ServerStorage")
local World = ServerStorage.FightingLab.World
local Props = require(World.Props)
local Walkways = require(World.Walkways)
local Runner = require(ServerStorage.UnitTest.RunUnitTest)

return function(t: Runner.T)
	t.test("a bench backrest leans away from the sitter", function()
		local folder = Instance.new("Folder")
		local bench = Props.bench(folder, CFrame.new())
		-- the long board above the seat
		local back: BasePart? = nil
		for _, d in bench:GetDescendants() do
			if d:IsA("BasePart") and d.Size.X > 5 and d.CFrame.Position.Y > 2 then back = d end
		end
		assert(back, "the bench has a backrest")
		local half = back.Size.Y / 2
		local top, bottom = back.CFrame * Vector3.new(0, half, 0), back.CFrame * Vector3.new(0, -half, 0)
		t.expect.truthy(back.CFrame.Position.Z > 0, "the backrest is behind the seat (+Z)")
		t.expect.truthy(top.Z > bottom.Z, string.format("top z %.2f, bottom z %.2f", top.Z, bottom.Z))
		folder:Destroy()
	end)

	t.test("the lobby stall's posts reach its awning without passing through", function()
		local folder = Instance.new("Folder")
		Walkways.build(folder)
		local checked = 0
		for _, stall in folder:GetDescendants() do
			if stall:IsA("Model") and stall.Name == "Stall" then
				-- the awning's strips are the only fabric; the posts are the thin wooden uprights
				local strip: BasePart? = nil
				for _, d in stall:GetDescendants() do
					if d:IsA("BasePart") and d.Material == Enum.Material.Fabric and d.Size.Z > 5 then strip = d end
				end
				assert(strip, "the stall has an awning")
				for _, d in stall:GetDescendants() do
					if d:IsA("BasePart") and d.Material == Enum.Material.Wood and d.Size.Y > 5 and d.Size.X < 0.5 then
						local top = d.CFrame * Vector3.new(0, d.Size.Y / 2, 0)
						-- distance of the post's top below the awning's plane
						local gap = -(strip.CFrame:PointToObjectSpace(top)).Y
						t.expect.truthy(gap > -0.2 and gap < 0.2, string.format("post top %.2f studs under the awning", gap))
						checked += 1
					end
				end
			end
		end
		t.expect.truthy(checked >= 4, "posts found: " .. checked)
		folder:Destroy()
	end)
end
