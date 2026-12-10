-- McPuppet Forensics Pack Vol 1 (the pack itself; main.lua only calls its hooks, so a test copy of the Inventory can
-- run it too): a Fingerprint Kit, Bleach and Disposable Gloves - items of the McPuppet Inventory
-- System. The Inventory keeps every item's fingerprints (the last 3 who took it, with the time) and itself uses a print
-- tool on an item (fx_prints.lua: the keys); this pack declares the items, draws the tools in the hands, adds the dust
-- and the mist, and runs the gloves. Without the Inventory mod they are plain game tools nobody is handed.
--   Fingerprint Kit (4 dustings): LMB on an item lying in the world, or drag the kit onto an item in the inventory
--     screen -> the Inventory's card with the last 3 names, newest first.
--   Bleach (4 sprays): the same two ways -> the item's prints are gone.
--   Disposable Gloves (a consumable): use a pair -> for 40 s you leave no prints. Without gloves an item gets your
--     prints when you pick it up and when you drop it (the Inventory's record); what you carry keeps its prints.

FX_KIT, FX_BLEACH, FX_GLOVES = "forensics_kit", "forensics_bleach", "forensics_gloves"
FX_TOOLS = {
	{id = FX_KIT, name = "Fingerprint Kit", prints = "show", price = 400, ammo = 4, materials = "plastic:180 aluminium:60 wood:40 paper:30",
		tip = "LMB on an item lying on the ground: dust it|Shows the last 3 people who touched it|Or drag the kit onto an item in your inventory"},
	{id = FX_BLEACH, name = "Bleach", prints = "wipe", price = 150, ammo = 4, materials = "water:900 plastic:90",
		tip = "LMB on an item lying on the ground: wipe it|Removes every fingerprint on it|Or drag it onto an item in your inventory"},
}
FX_BY_ID = {}
for _, t in ipairs(FX_TOOLS) do FX_BY_ID[t.id] = t end
FX_REACH = 3.0                     -- m from the eye to an item that can be dusted / wiped
FX_GLOVE_TIME = 40                 -- s without prints per pair of gloves

-- the registry keys that make them inventory items: every machine, from both inits (the Inventory's MODDING.md)
function FxRegister()
	for _, t in ipairs(FX_TOOLS) do
		local k = "inventory.tools." .. t.id
		SetBool(k, true)
		SetInt(k .. ".price", t.price)
		SetString(k .. ".icon", "icons/" .. t.id .. ".png")
		SetString(k .. ".tip", t.tip)
		SetString(k .. ".materials", t.materials)
		SetInt(k .. ".ammo", t.ammo)
		SetBool(k .. ".spent", true)
		FxPrintTool(t.id, t.prints)
	end
	local k = "inventory.items." .. FX_GLOVES
	SetString(k .. ".name", "Disposable Gloves")
	SetString(k .. ".kind", "consumable")
	SetInt(k .. ".stack", 10)
	SetInt(k .. ".price", 30)
	SetString(k .. ".icon", "icons/" .. FX_GLOVES .. ".png")
	SetString(k .. ".drop", "vox/drop_" .. FX_GLOVES .. ".vox")
	SetString(k .. ".materials", "rubber:8")
	SetString(k .. ".tip", "Use: for 40 seconds, what you pick up or drop gets no fingerprints")
end

-- ------------------------------------------------------------------------------------------------ host
local svGloves = {}                -- player -> the time their gloves come off
local svUsedSeen = nil
local svUses = {}                  -- player .. id -> uses seen (the Inventory counts them)

function FxServerInit()
	FxRegister()
	for _, t in ipairs(FX_TOOLS) do
		RegisterTool(t.id, t.name, "MOD/prefab/" .. t.id .. ".xml", 6)
	end
end

-- where player p's look meets something, within reach (the dust / the mist goes there)
function FxAimPoint(p)
	local e = GetPlayerEyeTransform(p)
	local fwd = TransformToParentVec(e, Vec(0, 0, -1))
	QueryRejectPlayer(p)
	local tb = GetToolBody(p)
	if tb and tb ~= 0 then QueryRejectBody(tb) end
	local hit, dist = QueryRaycast(e.pos, fwd, FX_REACH, 0.05)
	return VecAdd(e.pos, VecScale(fwd, hit and dist or 1.2))
end

function FxServerTick(dt)
	local now = GetTime()
	for _, p in ipairs(GetAllPlayers()) do
		-- a dusting / a spray the Inventory spent: the dust or the mist, for everybody (in the hands: at what they
		-- look at; dragged onto an item in the screen: nothing to see)
		for _, t in ipairs(FX_TOOLS) do
			local k = p .. t.id
			local n = FxUses(p, t.id)
			if svUses[k] and n > svUses[k] and GetPlayerTool(p) == t.id then
				local at = FxAimPoint(p)
				ClientCall(0, "client.fxPuff", t.prints == "show" and 1 or 2, at[1], at[2], at[3], p)
			end
			svUses[k] = n
		end
		local off = svGloves[p]
		if off and now >= off then
			svGloves[p] = nil
			FxSetNoPrints(p, false)
		end
	end
	-- a pair of gloves used (the Inventory's "used" list: one entry per use)
	local last = GetInt("inventory.used.last")
	if svUsedSeen == nil or svUsedSeen > last then svUsedSeen = last end
	while svUsedSeen < last do
		svUsedSeen = svUsedSeen + 1
		local k = "inventory.used." .. (svUsedSeen % 16)
		if GetString(k .. ".id") == FX_GLOVES then
			local p = GetInt(k .. ".player")
			if IsPlayerValid(p) then
				svGloves[p] = now + FX_GLOVE_TIME
				FxSetNoPrints(p, true)
				ClientCall(p, "client.fxGloves", FX_GLOVE_TIME)
			end
		end
	end
end

-- ------------------------------------------------------------------------------------------------ every machine
local animators = {}
local gloveEnd = nil               -- (this machine's clock: counted from when the host said so)
local sndDust, sndSpray, sndGloves = 0, 0, 0

function FxClientInit()
	FxRegister()
	sndDust = LoadSound("clickdown.ogg")
	sndSpray = LoadSound("tools/spray-loop.ogg")
	sndGloves = LoadSound("clickup.ogg")
end

function client.fxGloves(seconds)
	gloveEnd = GetTime() + seconds
	PlaySound(sndGloves, GetPlayerEyeTransform(GetLocalPlayer()).pos, 0.5, false)
end

-- dust (kind 1, dark powder at the item) or bleach (kind 2, a white mist from the bottle to the item)
function client.fxPuff(kind, x, y, z, p)
	local at = Vec(x, y, z)
	ParticleReset()
	ParticleType("smoke")
	ParticleCollide(0)
	ParticleGravity(kind == 1 and -0.5 or -0.2)
	ParticleDrag(0.6)
	if kind == 1 then
		ParticleColor(0.15, 0.15, 0.17)
		ParticleRadius(0.04, 0.12)
		ParticleAlpha(0.7, 0)
		for _ = 1, 10 do
			SpawnParticle(VecAdd(at, Vec(math.random() * 0.1 - 0.05, 0.05, math.random() * 0.1 - 0.05)),
				Vec(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5), 0.8)
		end
		PlaySound(sndDust, at, 0.5, false)
	else
		ParticleColor(0.95, 0.97, 1.0)
		ParticleRadius(0.03, 0.15)
		ParticleAlpha(0.55, 0)
		local from = at
		if type(p) == "number" and IsPlayerValid(p) then
			local m = GetToolLocationWorldTransform("muzzle", p)
			if m and m.pos then from = m.pos end
		end
		local d = VecSub(at, from)
		local len = math.max(0.1, VecLength(d))
		d = VecScale(d, 1 / len)
		for i = 1, 14 do
			local v = VecAdd(VecScale(d, 2.5 + math.random() * 1.5), Vec(math.random() * 0.6 - 0.3, math.random() * 0.4 - 0.2, math.random() * 0.6 - 0.3))
			SpawnParticle(VecAdd(from, VecScale(d, i * 0.02)), v, 0.6)
		end
		PlaySound(sndSpray, from, 0.5, false)
	end
end

-- the tools in the hands (every player): the game's tool animator, as the game's own spraycan. While prone the held
-- tool is Clamber's (climbing.prone.<p>): stand back.
function FxClientTick(dt)
	local live = {}
	for _, p in ipairs(GetAllPlayers()) do
		live[p] = true
		if FX_BY_ID[GetPlayerTool(p)] and GetPlayerHealth(p) > 0 and not GetBool("climbing.prone." .. p) then
			local a = animators[p]
			if not a then
				a = ToolAnimator()
				animators[p] = a
			end
			tickToolAnimator(a, dt, nil, p)
		end
	end
	for p in pairs(animators) do
		if not live[p] then animators[p] = nil end
	end
	if gloveEnd and GetTime() > gloveEnd then gloveEnd = nil end
end

function FxClientDraw()
	if gloveEnd then
		local s = math.max(0, math.floor(gloveEnd - GetTime()))
		UiPush()
		UiTranslate(UiWidth() - 40, 40)
		UiAlign("right top")
		UiFont("bold.ttf", 22)
		UiColor(0.55, 0.8, 1, 0.9)
		UiText(string.format("Gloves on: no prints  %d:%02d", math.floor(s / 60), s % 60))
		UiPop()
	end
end
