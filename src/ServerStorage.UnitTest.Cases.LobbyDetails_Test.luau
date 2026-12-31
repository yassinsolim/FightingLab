--!strict
-- LobbyDetails_Test: small lobby behaviours that need neither live GUI events nor a character: a fight entered
-- mid-sprint leaves no camera boost behind, the leaderboard's empty message never covers a row, and the station boards
-- name the control of the device in use.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Client = ReplicatedStorage.FightingLab.Client
local LobbySprint = require(Client.LobbySprint)
local Leaderboard = require(Client.Leaderboard)
local StationBoards = require(Client.StationBoards)
local UIHelpers = require(Client.UIHelpers)
local Runner = require(ServerStorage.UnitTest.RunUnitTest)

return function(t: Runner.T)
	t.test("fights entered mid-sprint leave the lobby camera's field of view alone", function()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 70
		cam.CameraType = Enum.CameraType.Custom
		local allowed = true
		local sprint = LobbySprint.new({ allowed = function() return allowed end, humanoid = function() return nil end,
			camera = function() return cam end, moving = function() return true end })
		sprint.setHeld(true)
		for fight = 1, 3 do
			for _ = 1, 60 do sprint.step(1 / 30) end
			t.expect.near(cam.FieldOfView, 70 + LobbySprint.FOV_BOOST, 1e-3, "fight " .. fight .. ": the boost sits on the lobby FOV")
			-- CameraDirector.beginFight saves the FOV of the running sprint before the sprint's next step cancels it
			local saved = cam.FieldOfView
			cam.CameraType = Enum.CameraType.Scriptable
			allowed = false
			sprint.step(1 / 30)
			cam.FieldOfView = 40
			-- ... and endFight writes it back
			cam.FieldOfView = saved
			cam.CameraType = Enum.CameraType.Custom
			allowed = true
		end
		sprint.setHeld(false)
		sprint.step(1 / 30)
		t.expect.near(cam.FieldOfView, 70, 1e-3, "back at the lobby FOV")
		sprint.destroy()
		cam:Destroy()
	end)

	t.test("the leaderboard's empty message only shows while no row is behind it", function()
		local gui = Instance.new("Folder")
		local board = Leaderboard.build(gui)
		local entries = {}
		for i = 1, Leaderboard.ROWS do
			table.insert(entries, { userId = i, name = "P" .. i, wins = 0, streak = 0 })
			Leaderboard.render(board, entries)
			local message = board.empty.Position.Y.Scale
			local covered = false
			for _, row in board.rows do
				local top = row.frame.Position.Y.Scale
				if row.frame.Visible and top < message + board.empty.Size.Y.Scale and top + row.frame.Size.Y.Scale > message then covered = true end
			end
			t.expect.falsy(board.empty.Visible and covered, i .. " winless players: the message covers a row")
			if i <= 3 then t.expect.truthy(board.empty.Visible, i .. " winless players: the message shows") end
		end
		gui:Destroy()
	end)

	t.test("the practice board names the interact control of the device in use", function()
		local attrs = { Kind = "Practice", State = "Open" }
		local pad = UIHelpers.keyLabel("lobby", "interact", "gamepad")
		local key = UIHelpers.keyLabel("lobby", "interact", "keyboard")
		t.expect.truthy(pad ~= "" and pad ~= key, "the gamepad has its own label")
		local function footer(device: string): string return StationBoards.viewModel(attrs, 0, device).footer end
		t.expect.truthy(string.find(footer("keyboard"), "press " .. key, 1, true) ~= nil, footer("keyboard"))
		t.expect.truthy(string.find(footer("gamepad"), "press " .. pad, 1, true) ~= nil, footer("gamepad"))
		t.expect.truthy(string.find(footer("touch"), "tap the prompt", 1, true) ~= nil, footer("touch"))
	end)
end
