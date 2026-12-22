-- Runs the unit specs (src/ServerStorage.UnitTest.Cases.*_Test.luau) outside Studio, under Lune, through the game's own
-- ServerStorage.UnitTest.RunUnitTest, so an assertion means the same thing here and in Studio.
--   lune run tools/offline/run_specs.luau [filter] [--src <dir>] [--all] [--verbose]
-- The modules under src/ are placed in an @lune/roblox DataModel as ModuleScripts and required from there. What needs the
-- engine or the place's models is listed in STUDIO_ONLY (a whole spec, or "Spec > test") and reported as skipped; --all
-- tries it too. Exits with 1 when a test fails, a spec cannot load, or nothing matched the filter.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")

local PLACE = "uses models saved in the place"
local GUI = "builds live GUI or world prompts (property signals, input events, layout)"
local CAMERA = "reads the camera viewport"
local STUDIO_ONLY: { [string]: string } = {
	ArenaLook_Test = "measures the built world and the engine's lighting",
	CameraFraming_Test = PLACE,
	CharacterLook_Test = "checks the fighter templates built in Play",
	FighterRigEnvelope_Test = PLACE,
	FighterRig_Test = PLACE,
	HudController_Test = GUI,
	LobbyCamera_Test = GUI,
	LobbyUI_Test = GUI,
	MotionGround_Test = PLACE,
	MotionPreview_Test = PLACE,
	MotionQARound5_Test = PLACE,
	MotionQA_Test = PLACE,
	PracticeTools_Test = GUI,
	UIControls_Test = GUI,
	UITheme_Test = GUI,
	VfxUltimate_Test = CAMERA,
	World_Test = "measures the world built in Play",
	["ClientModules_Test > character and stage registries include baseline ids"] = PLACE,
	["CombatMoveList_Test > fillList renders group headers, every move and the COMBOS section; fillCombos renders the combo page"] = GUI,
	["CombatSim_Test > launcher and sweep poses retract with recovery"] = PLACE,
	["CreditsScreen_Test > credits page renders one row per item and scrolls safely"] = GUI,
	["DuelAppearance_Test > the gate never holds a character longer than the cap, and forgets removed ones"] = "reads an instance after Destroy, which Lune forbids",
	["FaceController_Test > expressions write FACS weights and ease back toward focus"] = "writes FaceControls properties",
	["FlashDetector_Test > recorder: bare frames only while visible, pose pops only between visible frames"] = "reads Motor6D.Transform",
	["MotionClip_Test > contact aim lands at the same height whether the striker leans or stands upright"] = PLACE,
	["MotionClip_Test > measured contact aim: the striking limb reaches the opponent's measured standing height"] = PLACE,
	["MotionClip_Test > throw grips hold the hand on the partner's real body point; the defender glides into the clinch"] = PLACE,
	["MotionPlayer_Test > a KO during a hitstop freeze keeps the arms' bend continuous (no spin when the freeze ends)"] = PLACE,
	["MotionPlayer_Test > posePreview poses viewport clones without moving roots or local fighters"] = PLACE,
	["MotionPlayer_Test > presenter clones every roster template and applies finite transforms"] = PLACE,
	["MotionPlayer_Test > presenter rejects malformed character templates"] = PLACE,
	["MotionUltimate_Test > in Play a fighter's root moves only with the step that shows its joints (no frame mixes two poses)"] = PLACE,
	["UIPrompts_Test > world prompts: local prompts on circles and dojo pads, kiosk restyled, E from Controls"] = GUI,
	["UITutorial_Test > LobbyUI runs the lesson: dummy behaviour per step, skip, completion card"] = GUI,
	["VfxV2_Test > arena presentation never clones stages or changes global lighting and restores fades"] = PLACE,
	["VfxV2_Test > camera snaps on the round reset, the same frame the bodies cut"] = CAMERA,
	["VfxV2_Test > spectator avatars in the fight camera's view fade and are restored after the fight"] = "uses CollectionService tags",
}

local filter: string? = nil
local src = "src"
local all, verbose = false, false
do
	local i = 1
	while i <= #process.args do
		local arg = process.args[i]
		if arg == "--src" then
			i += 1
			src = assert(process.args[i], "--src needs a directory")
		elseif arg == "--all" then
			all = true
		elseif arg == "--verbose" then
			verbose = true
		else
			filter = arg
		end
		i += 1
	end
end

-- Engine stand-ins -------------------------------------------------------------------------------------------------

roblox.implementMethod("Instance", "WaitForChild", function(self, name: string)
	return self:FindFirstChild(name) or error(("WaitForChild: %s has no child %s"):format(self:GetFullName(), name), 2)
end)
roblox.implementMethod("Workspace", "GetServerTimeNow", function()
	return os.clock()
end)

-- BindableEvent: listeners run at once, in connection order.
local listeners: { [any]: { any } } = setmetatable({}, { __mode = "k" }) :: any
roblox.implementProperty("BindableEvent", "Event", function(event)
	return {
		Connect = function(_, callback: (...any) -> ())
			local connection = { Connected = true, callback = callback }
			function connection.Disconnect()
				connection.Connected = false
			end
			listeners[event] = listeners[event] or {}
			table.insert(listeners[event], connection)
			return connection
		end,
	}
end)
roblox.implementMethod("BindableEvent", "Fire", function(event, ...)
	for _, connection in table.clone(listeners[event] or {}) do
		if connection.Connected then
			connection.callback(...)
		end
	end
end)
roblox.implementMethod("HttpService", "JSONEncode", function(_, value: any)
	return serde.encode("json", value)
end)

-- Random with the engine's interface; a Park-Miller generator, so not the engine's sequence.
local Random = {}
Random.__index = Random
function Random.new(seed: number?)
	return setmetatable({ s = (math.floor(seed or os.clock() * 1e6) % 2147483646) + 1 }, Random)
end
function Random.NextNumber(self, min: number?, max: number?): number
	self.s = (self.s * 16807) % 2147483647
	local low = min or 0
	return low + ((max or 1) - low) * (self.s - 1) / 2147483646
end
function Random.NextInteger(self, min: number, max: number): number
	return math.min(max, min + math.floor(self:NextNumber() * (max - min + 1)))
end

-- Lune raises error objects for engine errors; RunUnitTest hands them to debug.traceback, which only takes strings.
local debugLibrary = setmetatable({
	traceback = function(message: any?): string
		return debug.traceback(if message == nil then nil else tostring(message))
	end,
}, { __index = debug })

-- Module tree ------------------------------------------------------------------------------------------------------

local game = roblox.Instance.new("DataModel")

-- src/<Full.Roblox.Path>.luau -> a ModuleScript at that path.
local sources: { [string]: string } = {}
local names: { string } = {}
for _, file in fs.readDir(src) do
	local path = string.match(file, "^(.+)%.luau$")
	if path then
		sources[path] = src .. "/" .. file
		table.insert(names, path)
	end
end
table.sort(names)
local fileOf: { [any]: string } = {}
for _, path in names do
	local parts = string.split(path, ".")
	local node = game:GetService(parts[1])
	for i = 2, #parts do
		local child = node:FindFirstChild(parts[i])
		if not child then
			local file = sources[table.concat(parts, ".", 1, i)]
			child = roblox.Instance.new(if file then "ModuleScript" else "Folder")
			child.Name = parts[i]
			child.Parent = node
			if file then
				fileOf[child] = file
			end
		end
		node = child
	end
end

local loaded: { [any]: { value: any } } = {}
local requireModule: (any) -> any

local function environment(script: any): { [string]: any }
	return setmetatable({
		game = game,
		workspace = game:GetService("Workspace"),
		script = script,
		require = requireModule,
		task = task,
		debug = debugLibrary,
		tick = os.clock,
		time = os.clock,
		Random = Random,
		Instance = roblox.Instance,
		Enum = roblox.Enum,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Rect = roblox.Rect,
		Font = roblox.Font,
		Ray = roblox.Ray,
		Region3 = roblox.Region3,
		BrickColor = roblox.BrickColor,
		NumberRange = roblox.NumberRange,
		PhysicalProperties = roblox.PhysicalProperties,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
	}, { __index = _G }) :: any
end

local function run(module: any, env: { [string]: any }): any
	local file = fileOf[module] or error("no source for " .. module:GetFullName(), 3)
	local bytecode = luau.compile(fs.readFile(file), { optimizationLevel = 2, debugLevel = 1 })
	return luau.load(bytecode, { debugName = module.Name, environment = env, codegenEnabled = true })()
end

function requireModule(module: any): any
	local hit = loaded[module]
	if not hit then
		hit = { value = run(module, environment(module)) }
		loaded[module] = hit
	end
	return hit.value
end

-- Specs ------------------------------------------------------------------------------------------------------------

local unitTest = game:GetService("ServerStorage"):FindFirstChild("UnitTest")
local cases = unitTest:FindFirstChild("Cases")
local runner = unitTest:FindFirstChild("RunUnitTest")
local skipped: { string } = {}

-- RunUnitTest gets each suite without the tests that need Studio, and prints through `report`.
local env = environment(runner)
env.require = function(case: any): any
	local suite = requireModule(case)
	return function(t: any)
		suite({
			expect = t.expect,
			test = function(name: string, ...)
				local full = case.Name .. " > " .. name
				local reason = STUDIO_ONLY[full]
				if reason and not all then
					if not filter or string.find(full, filter, 1, true) then
						table.insert(skipped, full .. ": " .. reason)
					end
					return
				end
				t.test(name, ...)
			end,
		})
	end
end
env.print = function(line: string)
	if string.find(line, "^%[SUMMARY%]") then
		return
	end
	if verbose or not string.find(line, "^%[PASS%]") then
		print(line)
	end
end
local runUnitTest = run(runner, env)

-- One RunUnitTest run per spec: a spec that cannot load is reported and does not hide the others.
local specs = cases:GetChildren()
table.sort(specs, function(a, b)
	return a.Name < b.Name
end)
for _, spec in specs do
	spec.Parent = nil
end
local ran, passed, broken = 0, 0, 0
for _, spec in specs do
	local reason = STUDIO_ONLY[spec.Name]
	if reason and not all then
		if not filter or string.find(spec.Name, filter, 1, true) then
			table.insert(skipped, spec.Name .. ": " .. reason)
		end
		continue
	end
	spec.Parent = cases
	local ok, a, b = pcall(runUnitTest, filter, 60)
	spec.Parent = nil
	if ok then
		ran += a
		passed += b
	else
		broken += 1
		print("[NOT LOADED] " .. spec.Name .. ": " .. tostring(a))
	end
end

for _, line in skipped do
	print("[STUDIO ONLY] " .. line)
end
print(
	("[OFFLINE] %d run, %d passed, %d failed; %d specs not loaded; %d entries need Studio"):format(
		ran,
		passed,
		ran - passed,
		broken,
		#skipped
	)
)
process.exit(if ran > 0 and ran == passed and broken == 0 then 0 else 1)
