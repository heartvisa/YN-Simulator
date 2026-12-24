--!strict
-- Robbery 1.2: a gang member robs you at gunpoint.
--
-- A gang member comes up from behind, pulls a pistol and wants your cash.
-- Stand still: he takes everything on you (cash, dirty money, drugs, guns) and runs (and now and then shoots
-- anyway). Run, or aim at him: he shoots. He keeps the gun on you before he goes, and
-- turns on you when you follow close, push him or aim at him. Kill him or knock him
-- out and walk up to him to get your
-- money and your guns back (the same guns, without what was fitted to them), and a
-- little of his. Die before that and they are gone. He is made out of sight for the robbery, and the
-- game takes him away again when he is far off.
-- Not in missions, cars or buildings, with stars, or without cash. Your bank is
-- never touched.
--
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	testing = false, -- true: one every 2 to 4 minutes
	-- No timer: every half minute out on foot there is a tiny chance, so it can come
	-- at any moment or not for days. On average once in this many hours on foot,
	every_hours = 3,
	-- by day with little cash on you it is this much of that chance,
	not_lackin = 0.33,
	-- and never again within this many real hours of the last one.
	rest_hours = 20,
	first = 600, -- seconds after the game starts without any
	-- Lackin: at night, or with this much on you.
	lackin_cash = 2000,
	min_cash = 50, -- nobody robs you for less than this
	shoots_anyway = 0.10, -- the chance he shoots after you gave it up
	time_to_choose = 5, -- seconds he waits for your pockets
	ran = 4.5, -- metres you may move before it counts as running
	covers_s = 2.5, -- seconds he keeps the gun on you before he goes
	too_close = 5, -- metres: follow him closer than this and he turns on you
	health = 0, -- his; 0: as the game makes him (200)
	keep_fitted = false, -- true: take the guns themselves, with what is fitted to them (they could not be picked up)
	takes_guns = true, -- the handguns and long guns on you too
	extra_min = 60, -- what he had on him himself
	extra_max = 400,
	accuracy = 45, -- 0 to 100
}

local Notes = require("zoe_notes") -- dirty money and drugs, kept by ZoeLife
local TAG = "robbery: "
local POLL_S = 0.15
local WALLET = 0x96F2DE61
local PISTOL = 0x5875B5DC -- Klose K17
local NO_HASH64 = "0x0000000000000000"
-- The street sets' people (model keys, names from ZoeLife's list). FAP's are left out:
-- they look like they just got off work. Take a line out if its people look wrong.
local GANGS = {
	{ "Cash City", "0x724ABB11BF7F968F" },
	{ "San4San", "0xBC50B64D025B33B9" },
	{ "San4San", "0x9745BC8892786254" },
	{ "San4San", "0xC65A0E25F6817F49" },
	{ "Final Chapter", "0xF409F72CEE49EDE6" },
	{ "Final Chapter", "0x760B47539CCB62EF" },
	{ "M7 Mara", "0x738D7DEA1347CCC9" },
	{ "M7 Mara", "0x704825B738D59AD6" },
}

-- Every gun the game has (VISE Menu's list): looked for on you before he takes them.
local GUNS: { [number]: string } = {
	[0x63701876] = "Duke 1922",
	[0x29EB8AE0] = "Fairview Kalinga .50",
	[0xB46F4EFE] = "Girardi ES18",
	[0x362C337E] = "Girardi ES9",
	[0x5875B5DC] = "Klose K17",
	[0x58A6DAA2] = "Klose K17 MCD",
	[0x9FCAD864] = "Schlamm DRX",
	[0xA0F6D6A7] = "Scorpio Nipper .38",
	[0x7F0243FE] = "Pistol",
	[0x63900E61] = "Duke Mustang .357",
	[0xB0942FB7] = "Hawk & Little .38",
	[0x796A1F2A] = "Hawk & Little Morgan",
	[0xA96D4140] = "Scorpio Akulus",
	[0x40C2BFB8] = "Wortham WCR1",
	[0x78F78BAD] = "AdB PD-90",
	[0x5EA6E528] = "BZI Vatra",
	[0x3B209582] = "Deever Tech DSG",
	[0x42A2194A] = "Schlamm DW-9",
	[0x9B877501] = "Vom Feuer VF5",
	[0xEDDA1BF8] = "Vom Feuer VF5C",
	[0x241C85A2] = "Wortham W-10",
	[0x817F229B] = "Zhang Wu Type 9",
	[0x73C0E6BD] = "Fortune & Son Gorse 425",
	[0xF238661C] = "Fortune & Son Moreland 850",
	[0x2E40179C] = "Girardi AZ1200",
	[0xA4C51AAE] = "Girardi Super400",
	[0x218CBD7D] = "Girardi Verro",
	[0x8A47693C] = "Goodwin Comshot 12",
	[0x62315124] = "Kozlov KVGA-12",
	[0x6EE185AC] = "Mason & Keen Longshot",
	[0xDD26FA33] = "Mason & Keen Shortstraw",
	[0x3A7F4DE1] = "Shrewsbury Drifter",
	[0xF6A49C8C] = "Shrewsbury Hobo",
	[0xE33BF980] = "Shotgun",
	[0xD20C3144] = "AdB FRA",
	[0x298D4E30] = "Duke 556",
	[0x1CDD313E] = "Hillinger Heathen",
	[0x01B42DD9] = "Kozlov Hind",
	[0x5DD5E66D] = "Kozlov KZ-59",
	[0xB371B958] = "Vom Feuer VF-G1",
	[0xE685E32F] = "Hawk & Little Mediator",
	[0xACBF3E81] = "Hillinger M306",
	[0xCF339C0D] = "Hillinger M306 TMR",
	[0x77080F3E] = "Wortham W-14",
	[0x5694B416] = "Wortham W-22",
	[0xA13BCF8E] = "Assault Rifle",
	[0xF6F083A9] = "Fairview FF-50",
	[0x2F824957] = "Fairview FF-SR",
	[0x13A8DC79] = "Fortune & Son Laird 350",
	[0x3DB03763] = "Shrewsbury SM-69",
	[0xC4E9D4ED] = "Shrewsbury SMS-01",
	[0xD1882243] = "AdB M350 Combat MG",
	[0xF2FB85F4] = "Goodwin LMG 6",
	[0x9C7767FE] = "Arras Bullhead",
	[0x7115D13A] = "Deever Tech GLR40",
	[0x1FEF3CBD] = "Hauners H-AT RPG",
	[0x9A605B86] = "Hillinger Boomer",
	[0xCECD88AB] = "Arras Flasher",
	[0x5DDF8E20] = "Hauners H-AT (Homing)",
	[0xF591E1D5] = "Coil Shocker",
}

local function log(m: string)
	vise.log(string.sub(TAG .. m, 1, 250))
end
local function call(name: string, sig: string, ...: any): (boolean, any, any, any)
	return pcall(vise.native.call :: any, name, sig, ...)
end
local function yes(name: string, sig: string, ...: any): boolean
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
-- An order to him. A failed one is in the log, never an error.
local function order(name: string, sig: string, ...: any): boolean
	local ok, why = call(name, sig, ...)
	if not ok then
		log(name .. " did not work: " .. tostring(why))
	end
	return ok
end
-- Kept on disk too: after a crash it says how far things got.
local function step(m: string)
	log(m)
	pcall(vise.storage.set :: any, "last_step", m)
end
local function say(title: string, body: string, seconds: number?)
	local shown = pcall(vise.gameui.notice :: any, "card", title, body, nil, seconds or 6)
	log(title .. ": " .. body .. (if shown then "" else " (could not be shown)"))
end
local function wallet(change: number): number
	local ok, v = call("VISE::_ADD_CASH", "u32,i64->i64", WALLET, change)
	return if ok then tonumber(v) or -1 else -1
end
local function dollars(n: number): string
	local s, more = string.format("%d", n), 1
	while more > 0 do
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return "$" .. s
end
local function where(h: any): (number?, number, number)
	local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
	if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
		return x, y, z
	end
	return nil, 0, 0
end
local function exists(h: any): boolean
	return h ~= nil and vise.native.handle_valid(h) and yes("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
end
local function dead(h: any): boolean
	return yes("ENTITY::IS_ENTITY_DEAD", "h->b", h)
end

-- Out cold (the checks The Contractor uses), not only knocked over.
local function out_cold(h: any): boolean
	return yes("PED::WAS_PED_KNOCKED_OUT", "h->b", h) or yes("PED::IS_PED_INCAPACITATED", "h->b", h)
		or yes("PED::_IS_INCAPACITATED", "h,b,b->b", h, false, false) or yes("PED::_IN_DOWNED_MOTION_STATE", "h->b", h)
end

local now, since = 0.0, 0.0
local me: any = nil
local mx, my, mz = 0.0, 0.0, 0.0
local FIRST_S = if SETTINGS.testing then 60 else SETTINGS.first
local next_at = FIRST_S
local picked = false -- it is your turn: somebody is on his way, or will be
-- idle, load, find (he is being made), walk, draw, hold, cover
-- (he has it, gun still on you), run (with your cash), fight, body (dead or out cold)
local state, state_t = "idle", 0.0
local him: any = nil
local taken = 0
local guns: { number } = {} -- what was on you when he took them
local limp_t, close_t = 0.0, 0.0 -- how long he has been lying there, and you behind him
local ordered_t = -100.0 -- the last order to walk or aim
local gave_t, gave_n = -100.0, 0 -- the pistol
local sx, sy, sz = 0.0, 0.0, 0.0 -- where you stood when he pulled it
local gang, model = "", ""
local px, py, pz = 0.0, 0.0, 0.0 -- where he is made
local looked_t = -100.0
local ask_all = false
local other = "" -- the last person found there who was not him
local floored, gun_gone, rearmed = false, false, 0 -- been on the ground, gun not in hand, times given again
local hx, hy, moved_t = 0.0, 0.0, 0.0 -- where he last was, and when he last got anywhere

local function go(to: string, why: string)
	state, state_t = to, now
	step(to .. ": " .. why)
end
local function wait_for_next(soon: boolean?)
	picked = soon == true
	next_at = now + (if soon then 20 elseif SETTINGS.testing then 120 + math.random() * 120 else 30)
end
-- Back to his own life.
type Real = { gun: number, obj: any, t: number }
local real: { Real } = {} -- the guns themselves, on him
local lying: { Real } = {} -- on the ground for you
local place, last_obj = -1, nil :: any -- the place being tried; -1: not at it
local function lose_real()
	for _, o in real do
		if exists(o.obj) then
			order("ENTITY::DELETE_ENTITY", "buf->", buffer.fromstring(o.obj))
		end
	end
	real = {}
end
local let_go_street: () -> ()
local function let_go(why: string, soon: boolean?)
	if him ~= nil and exists(him) and not dead(him) then
		order("PED::SET_PED_KEEP_TASK", "h,b->", him, false)
		order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", him, false)
		if state == "walk" or state == "draw" or state == "hold" then
			order("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", him, 10.0, 0)
		end
	end
	if him ~= nil and exists(him) then
		-- The game may take him away when you are far.
		order("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(him))
	end
	if state == "load" or state == "find" then
		order("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", model)
	end
	him, taken = nil, 0
	let_go_street()
	guns = {}
	if place >= 0 then
		place = -1
		vise.storage.set("dropping", false)
	end
	if last_obj ~= nil then
		table.insert(real, { gun = 0, obj = last_obj, t = now })
		last_obj = nil
	end
	lose_real()
	go("idle", why)
	wait_for_next(soon)
end

local function distance_to_him(): number
	local x, y, z = where(him)
	if x == nil then
		return 1e9
	end
	return math.sqrt((x - mx) ^ 2 + (y - my) ^ 2 + (z - mz) ^ 2)
end

local function in_mission(): boolean
	return yes("VISE::_IS_MISSION_ACTIVE", "->b")
end
local function in_car(): boolean
	return yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false)
end
local function wanted(): boolean
	local ok, n = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me)
	return ok and type(n) == "number" and n > 0
end
local function inside(): boolean
	local ok, n = call("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", me)
	return ok and type(n) == "number" and n > 0
end
-- What you carry in ZoeLife, as last read, and what he has of it.
local DRUGS = { "weed", "lean", "meth", "coke" }
local dirty = 0
local took_dirty = 0
local took_drugs = { 0, 0, 0, 0 }
local function read_dirty()
	Notes.read(function(n: number?)
		dirty = n or 0
	end)
end
local function total(): number
	return taken + took_dirty
end
local function drug_words(): string
	local l = {}
	for p, n in took_drugs do
		if n > 0 then
			table.insert(l, n .. " " .. DRUGS[p])
		end
	end
	return table.concat(l, ", ")
end
local function has_yours(): boolean
	return total() > 0 or #guns > 0 or drug_words() ~= ""
end
local function his_haul(): string
	local l = {}
	if taken > 0 then
		table.insert(l, dollars(taken))
	end
	if took_dirty > 0 then
		table.insert(l, dollars(took_dirty) .. " dirty")
	end
	if drug_words() ~= "" then
		table.insert(l, drug_words())
	end
	if #guns > 0 then
		table.insert(l, "your guns")
	end
	return if #l > 0 then table.concat(l, ", ") else "stuff"
end
-- Given back through ZoeLife; asked again when it does not hear (nothing moved then).
local function give_dirty(n: number, tries: number)
	Notes.add(n, function(got: number?)
		if got == nil and tries < 20 then
			give_dirty(n, tries + 1)
		else
			log("dirty money back: " .. tostring(got))
		end
	end)
end
local function give_drug(p: number, n: number, tries: number)
	Notes.add_drug(p, n, function(got: number?)
		if got == nil and tries < 20 then
			give_drug(p, n, tries + 1)
		end
	end)
end
local function return_street()
	if took_dirty > 0 then
		give_dirty(took_dirty, 0)
	end
	for p, n in took_drugs do
		if n > 0 then
			give_drug(p, n, 0)
		end
	end
	took_dirty, took_drugs = 0, { 0, 0, 0, 0 }
end
-- Each robbery has its own number: an answer that comes when he is gone already still counts as lost.
local haul = 0
local function take_street()
	haul += 1
	local mine = haul
	Notes.take(Notes.ALL, function(n: number?)
		if mine == haul and n ~= nil then
			took_dirty += n
			dirty = 0
			step("took $" .. n .. " of dirty money")
		end
	end)
	for p = 1, 4 do
		Notes.take_drug(p, 0x3FFF, function(n: number?)
			if mine == haul and n ~= nil then
				took_drugs[p] += n
				if n > 0 then
					step("took " .. n .. " " .. DRUGS[p])
				end
			end
		end)
	end
end
let_go_street = function()
	haul += 1
	took_dirty, took_drugs = 0, { 0, 0, 0, 0 }
end
local function can_be_robbed(): boolean
	if in_mission() or in_car() or wanted() or inside() then
		return false
	end
	local cash = wallet(0)
	if cash + dirty < SETTINGS.min_cash then
		return false
	end
	return true
end

local function lackin(): boolean
	if wallet(0) + dirty >= SETTINGS.lackin_cash then
		return true
	end
	local ok, h = call("CLOCK::GET_CLOCK_HOURS", "->i32")
	return ok and type(h) == "number" and (h >= 21 or h < 5)
end
-- One roll of the dice.
local ROLL_S = 30
local function your_turn(): boolean
	if picked or SETTINGS.testing then
		return true
	end
	local last = vise.storage.get("robbed_at")
	if type(last) == "number" then
		local gone = vise.time.now() - last
		if gone >= 0 and gone < SETTINGS.rest_hours * 3600 then
			return false
		end
	end
	local chance = ROLL_S / (SETTINGS.every_hours * 3600) * (if lackin() then 1 else SETTINGS.not_lackin)
	return math.random() < chance
end

local function model_key(v: any): string
	if type(v) == "string" and string.match(v, "^0[xX]%x+$") then
		local hex = string.upper(string.sub(v, 3))
		return "0x" .. string.rep("0", 16 - #hex) .. hex
	end
	return ""
end
-- The ground at a spot, when it is about as high as where you stand; nil: not known.
local zb = buffer.create(16)
local function ground(x: number, y: number): number?
	for _, up in { 1.5, 4 } do
		if yes("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,u64->b", x, y, mz + up, zb, NO_HASH64) then
			return buffer.readf32(zb, 0)
		end
	end
	return nil
end
-- A spot behind the camera. After a few tries anywhere round you, at your own
-- height, as ZoeLife does it: the game puts him on the ground.
local tries = 0
local function pick_spot(): boolean
	tries += 1
	local back = math.random() * math.pi * 2
	if tries <= 8 then
		local okc, _, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
		if okc and type(yaw) == "number" then
			-- Forward is (-sin, cos): the other way round, up to 50 degrees off.
			back = yaw - math.pi / 2 + (math.random() - 0.5) * 1.75
		end
	end
	local r = 16 + math.random() * 7
	local x, y = mx + math.cos(back) * r, my + math.sin(back) * r
	local z = ground(x, y)
	if z == nil or math.abs(z - mz) > 4 then
		if tries <= 12 then
			return false
		end
		z = mz
	end
	px, py, pz = x, y, z :: number
	log(string.format("spot after %d tries, %.1f m up or down from you", tries, pz - mz))
	return true
end
local function start_one()
	local g = GANGS[math.random(#GANGS)]
	gang, model = g[1], g[2]
	tries = 0
	go("load", gang)
	order("STREAMING::REQUEST_MODEL", "u64->", model)
end
local function make_him()
	if not yes("STREAMING::HAS_MODEL_LOADED", "u64->b", model) then
		if now - state_t > 8 then
			let_go("his model did not load", true)
		end
		return
	end
	if not pick_spot() then
		if now - state_t > 12 then
			let_go("no good spot to come from", true)
		end
		return
	end
	step("making him")
	local ok, v = call("VISE::_CREATE_PED", "u64,v3,f32->i32", model, px, py, pz, math.atan2(-(mx - px), my - py))
	if ok and v == 1 then
		other = "nobody"
		go("find", "the game took it")
	else
		let_go("the game did not make him: " .. tostring(v), true)
	end
end
local out = buffer.create(16)
local function find_him()
	if now - looked_t < 0.25 then
		return
	end
	looked_t = now
	if now - state_t > 6 then
		let_go("he did not show up; somebody else there: " .. other, true)
		return
	end
	buffer.fill(out, 0, 0)
	-- Two ways of asking, in turn.
	ask_all = not ask_all
	if not yes("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", px, py, pz, 8.0, true, true, out, false, ask_all, ask_all, ask_all) then
		return
	end
	local h = buffer.readstring(out, 0, 16)
	if h == me or not exists(h) or dead(h) then
		return
	end
	local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
	if not ok or model_key(m) ~= model then
		other = tostring(m)
		return
	end
	order("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", model)
	him = h
	go("walk", string.format("a %s member is there (%s), %.0f m away", gang, model, distance_to_him()))
	order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", him, true, true)
	order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", him, true)
	order("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", him, 255, false)
	order("ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY", "h,b->b", him, false)
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", him, true)
	order("PED::SET_PED_KEEP_TASK", "h,b->", him, true)
	ordered_t, gave_t, gave_n = -100, -100, 0
	floored, gun_gone, rearmed = false, false, 0
	hx, hy, moved_t = px, py, now
	-- Before another mod has a look at him.
	local okh, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", him)
	if SETTINGS.health <= 0 then
		log("his health: " .. tostring(hp))
	elseif okh and type(hp) == "number" and hp < 1000 then
		order("ENTITY::SET_ENTITY_MAX_HEALTH", "h,i32->", him, SETTINGS.health)
		order("PED::SET_PED_MAX_HEALTH", "h,i32->", him, SETTINGS.health)
		order("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", him, SETTINGS.health, string.rep("\0", 16), false, false)
	else
		log("his health is left as it is: " .. tostring(hp))
	end
end

local function give_pistol()
	if now - gave_t < 2 or gave_n >= 3 then
		return
	end
	gave_t = now
	gave_n += 1
	step("giving him the pistol")
	local ok, v = call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", him, PISTOL, 1)
	log("the game answered " .. tostring(ok) .. ", " .. tostring(v))
end
local function has_pistol(): boolean
	return yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", him, PISTOL, 0, false)
		or yes("WEAPON::IS_PED_ARMED", "h,i32->b", him, 4)
end

-- He holds on to his gun until he has been put on the ground: seen to drop it on
-- his way off and come back with his fists.
local function gun_in_hand()
	if floored or yes("WEAPON::IS_PED_ARMED", "h,i32->b", him, 4) then
		gun_gone = false
		return
	end
	local has = yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", him, PISTOL, 0, false)
	if not gun_gone then
		gun_gone = true
		log(string.format("no gun in his hand (%s, %.1f s in), %s", state, now - state_t, if has then "it is put away" else "he dropped it"))
	end
	if state ~= "fight" or rearmed >= 4 or now - gave_t < 0.7 then
		return
	end
	rearmed += 1
	gave_t = now
	if not has then
		order("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", him, PISTOL, 1)
	end
	order("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", him, PISTOL, true, 0, false, false, 0)
end

local function aim_at_me()
	ordered_t = now
	order("TASK::TASK_GO_TO_ENTITY_WHILE_AIMING_AT_ENTITY", "h,h,h,f32,f32,i32,i32,u32->", him, me, me, 1.0, 2.5, 0, 0, 0)
end
local function fight(why: string)
	go("fight", why)
	gave_t = -100
	gun_in_hand()
	ordered_t = now
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", him, false)
	order("PED::SET_PED_FLEE_ATTRIBUTES", "h,i32,b->", him, 0, false)
	order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", him, 46, true)
	order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", him, 5, true)
	order("PED::SET_PED_ACCURACY", "h,i32->", him, SETTINGS.accuracy)
	order("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", him, me, 0, 16, 0, 0)
	order("PED::SET_PED_KEEP_TASK", "h,b->", him, true)
end
local function run_off()
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", him, true)
	order("TASK::TASK_FLEE_PED", "h,h,i32,u64->", him, me, 0, NO_HASH64)
	order("PED::SET_PED_KEEP_TASK", "h,b->", him, true)
end

local function have_gun(g: number): boolean
	return yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", me, g, 0, false)
end
local function names(list: { number }): string
	local t = {}
	for _, g in list do
		table.insert(t, GUNS[g])
	end
	return if #t > 0 then table.concat(t, ", ") else "none"
end
-- The guns themselves: the game drops one from where you carry it (a hand, the
-- waistband, the back: 18 places) and says which object it became. He carries the
-- object out of sight; it lies on the ground by him when you get to him.
local fitted_ok = SETTINGS.keep_fitted
if fitted_ok and vise.storage.get("dropping") == true then
	fitted_ok = false
	log("the game went down while he took the guns themselves: he takes them the plain way from now on")
end
local function plainly()
	-- As Broke Mode does: 2 is handguns, 3 long guns.
	order("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", me, 2, 0)
	order("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", me, 3, 0)
end
local function is_real(g: number): boolean
	for _, o in real do
		if o.gun == g then
			return true
		end
	end
	return false
end
-- What the last object was: the gun you do not have any more.
local function settle()
	if last_obj == nil then
		return
	end
	for _, g in guns do
		if not is_real(g) and not have_gun(g) then
			table.insert(real, { gun = g, obj = last_obj, t = now })
			log("he has the " .. GUNS[g] .. " itself")
			last_obj = nil
			return
		end
	end
	-- Goes away with the rest when it is over.
	log("it is not known which gun that was")
	table.insert(real, { gun = 0, obj = last_obj, t = now })
	last_obj = nil
end
-- One gun a look: goes on from place to place until one gives a gun.
local function drop_tick()
	if place < 0 then
		return
	end
	settle()
	local left = 0
	for _, g in guns do
		if have_gun(g) then
			left += 1
		end
	end
	if left == 0 or place > 17 or him == nil or not exists(him) then
		place = -1
		vise.storage.set("dropping", false)
		if left > 0 then
			log(left .. " guns taken the plain way")
			plainly()
		end
		return
	end
	while place <= 17 do
		local at = place
		place += 1
		local ok, obj = call("WEAPON::MAKE_PED_DROP_WEAPON", "h,b,i32,b,b->h", me, false, at, false, false)
		if not ok then
			log("dropping did not work: " .. tostring(obj))
			place = 18
			return
		end
		if obj ~= nil and exists(obj) then
			log(string.format("place %d gave a gun", at))
			last_obj = obj
			order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", obj, true, true)
			order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", obj, false)
			order("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", obj, him, -1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
				false, false, false, false, 2)
			return
		end
	end
end
local function take_guns()
	guns = {}
	if not SETTINGS.takes_guns then
		return
	end
	for g in GUNS do
		if have_gun(g) then
			table.insert(guns, g)
		end
	end
	step("guns on you: " .. names(guns))
	if #guns > 0 then
		if fitted_ok then
			-- Stays on disk if the game goes down in the middle of it.
			vise.storage.set("dropping", true)
			place, last_obj = 0, nil
		else
			plainly()
		end
	end
end
-- Guns on their way back to you, one at a time: the game gives each a moment later.
local owed: { { gun: number, tries: number } } = {}
local owed_t = 0.0
-- By him: the guns themselves on the ground, the rest given. Otherwise all given.
local function return_guns(by_him: boolean): number
	settle()
	local down = 0
	for _, g in guns do
		local mine: Real? = nil
		for _, o in real do
			if o.gun == g and exists(o.obj) then
				mine = o
			end
		end
		if mine ~= nil and by_him then
			order("ENTITY::DETACH_ENTITY", "h,b,b->", mine.obj, true, true)
			order("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", mine.obj, mx + 0.4 + down * 0.3, my, mz - 0.5, false, false, false, 0.0)
			order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", mine.obj, true)
			table.insert(lying, { gun = g, obj = mine.obj, t = now })
			down += 1
		else
			table.insert(owed, { gun = g, tries = 0 })
		end
	end
	if by_him then
		real = {}
	end
	owed_t = now
	return down
end
-- Picked up, or gone without you having it: then you get it plain.
local function lying_tick()
	for i = #lying, 1, -1 do
		local o = lying[i]
		if have_gun(o.gun) then
			log("you picked up the " .. GUNS[o.gun] .. " itself")
			table.remove(lying, i)
		elseif not exists(o.obj) and now - o.t > 3 then
			log("the " .. GUNS[o.gun] .. " on the ground is gone: given plain")
			table.insert(owed, { gun = o.gun, tries = 0 })
			table.remove(lying, i)
		elseif now - o.t > 180 then
			log("the " .. GUNS[o.gun] .. " was left lying there")
			order("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(o.obj))
			table.remove(lying, i)
		end
	end
end
local function owed_tick()
	if #owed == 0 or now < owed_t then
		return
	end
	owed_t = now + 0.7
	local o = owed[1]
	if have_gun(o.gun) then
		log(GUNS[o.gun] .. (if o.tries > 0 then " is back" else " was never gone"))
		table.remove(owed, 1)
		owed_t = now
	elseif o.tries >= 4 then
		log(GUNS[o.gun] .. " could not be given back")
		table.remove(owed, 1)
	else
		o.tries += 1
		-- First only where there is room, then in place of one you picked up (it drops).
		local ok, v = call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", me, o.gun, 1, if o.tries <= 2 then 0 else 1)
		log(string.format("giving back %s: %s, %s", GUNS[o.gun], tostring(ok), tostring(v)))
	end
end

local function take_cash()
	local have = wallet(0)
	local lost = 0
	if have > 0 then
		wallet(-have)
		local left = wallet(0)
		lost = if left >= 0 and left < have then have - left else 0
	end
	taken = lost
	step(string.format("took $%d of $%d", lost, have))
	take_guns()
	take_street()
	local what = "He got " .. dollars(lost) .. (if dirty > 0 then ", " .. dollars(dirty) .. " dirty" else "") .. (if #guns > 0 then " and your guns" else "")
	if math.random() < SETTINGS.shoots_anyway then
		say("ROBBED", what .. ". And he's shooting anyway!")
		fight("he shoots anyway")
	else
		say("ROBBED", what .. ".")
		go("cover", "he has it, gun still on you")
		aim_at_me()
	end
end

local function aiming(): boolean
	return yes("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", 0) or yes("PED::IS_PED_SHOOTING", "h->b", me)
end

local function give_back()
	local extra = math.random(SETTINGS.extra_min, math.max(SETTINGS.extra_max, SETTINGS.extra_min))
	wallet(taken + extra)
	step(string.format("gave back $%d and $%d of his", taken, extra))
	local got = if has_yours() then his_haul() else nil
	return_street()
	local down = return_guns(true)
	if down > 0 then
		say("GOT IT BACK", (got or dollars(extra)) .. ", plus " .. dollars(extra) .. " of his. Your gun" .. (if down > 1 then "s are" else " is") .. " on the ground by your feet.")
		return let_go("over")
	end
	say("GOT IT BACK", if got ~= nil then "You got it back: " .. got .. ", plus " .. dollars(extra) .. " he had on him."
		else "He had " .. dollars(extra) .. " on him. It's yours now.")
	let_go("over")
end

vise.on_tick(function(dt: number)
	now += dt
	since += dt
	if me ~= nil and vise.native.available() and vise.native.handle_valid(me) then
		Notes.tick(dt, me)
	end
	if since < POLL_S then
		return
	end
	since = 0
	if not vise.native.available() then
		return
	end
	local ok, p = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or p == nil or not vise.native.handle_valid(p) then
		return
	end
	if p ~= me then
		me = p
		owed, lying = {}, {}
		if state ~= "idle" then
			let_go("you are someone else now")
		else
			next_at = math.max(next_at, now + FIRST_S)
		end
	end
	if (#owed > 0 or #lying > 0) and dead(me) then
		log("you died before you had your guns again: they are gone")
		owed, lying = {}, {}
	end
	owed_tick()
	lying_tick()
	drop_tick()
	if state == "idle" and now < next_at then
		return
	end
	if dead(me) then
		if state ~= "idle" then
			let_go("you died")
		else
			wait_for_next()
		end
		return
	end
	local x, y, z = where(me)
	if x == nil then
		return
	end
	mx, my, mz = x, y, z

	if state == "idle" then
		read_dirty()
		if not can_be_robbed() then
			next_at = now + (if picked or SETTINGS.testing then 5 else ROLL_S)
		elseif your_turn() then
			picked = false
			start_one()
		else
			next_at = now + ROLL_S
		end
		return
	elseif state == "load" or state == "find" then
		if in_car() or in_mission() or wanted() or inside() then
			let_go("not now", true)
		elseif state == "load" then
			make_him()
		else
			find_him()
		end
		return
	end

	-- From here on there is a robber.
	if not exists(him) then
		if state == "body" then
			give_back()
		else
			if has_yours() then
				say("HE GOT AWAY", "Gone: " .. his_haul() .. ".")
			end
			let_go(string.format("he is gone (%.1f s in)", now - state_t))
		end
		return
	end
	-- Lying there for a while is out cold too: a push alone is over sooner.
	local limp = false
	if state == "cover" or state == "run" or state == "fight" or state == "body" then
		limp = yes("PED::IS_PED_RAGDOLL", "h->b", him)
		limp_t = if limp then limp_t + POLL_S else 0
	else
		limp_t = 0
	end
	if limp then
		floored = true
	end
	local cold = limp_t >= 4 or ((state == "run" or state == "fight" or state == "body") and out_cold(him))
	if state == "body" and not dead(him) and not cold and limp_t == 0 then
		fight("he got back up")
		say("HE'S BACK UP", "Watch out.", 4)
		return
	elseif (state == "run" or state == "fight") and cold and not dead(him) then
		go("body", "he is out cold")
		say("HE'S OUT COLD", "Run his pockets before he gets up.")
		return
	end
	if state ~= "body" and dead(him) then
		if state == "walk" then
			let_go("he died on the way")
			return
		end
		go("body", "he is dead")
		say("HE'S DOWN", if has_yours() then "Go get your stuff off him." else "Check his pockets.")
		return
	end
	local d = distance_to_him()
	if state == "body" then
		if d < 2.5 and not in_car() then
			give_back()
		elseif now - state_t > 240 or d > 150 then
			let_go("you left the money")
		end
		return
	end
	if in_mission() then
		-- Never in the way of the story; what he took comes back.
		if has_yours() then
			wallet(taken)
			return_street()
			return_guns(false)
		end
		let_go("a mission started")
		return
	end

	if state == "cover" or state == "run" or state == "fight" then
		gun_in_hand()
	end
	if state == "walk" then
		if in_car() or inside() or wanted() or d > 60 or now - state_t > 45 then
			let_go(string.format("never got to you (%.0f m away)", d), true)
			return
		end
		local x1, y1 = where(him)
		if x1 ~= nil and (x1 - hx) ^ 2 + (y1 - hy) ^ 2 > 4 then
			hx, hy, moved_t = x1, y1, now
		elseif d > 5 and now - moved_t > 8 then
			let_go(string.format("stuck %.0f m away", d), true)
			return
		end
		if d < 10 then
			give_pistol()
		end
		if d < 4.5 then
			go("draw", "he is close")
		elseif now - ordered_t > 2 then
			ordered_t = now
			-- He keeps up when you walk off.
			local oks, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", me)
			local walking_off = oks and type(speed) == "number" and speed > 1
			order("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", him, me, -1, if d > 13 or walking_off then 2.0 else 1.2, 2.0)
		end
	elseif state == "draw" then
		if in_car() or d > 15 then
			let_go("you got away before he pulled it")
			return
		end
		if has_pistol() then
			order("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", him, PISTOL, true, 0, false, false, 0)
			go("hold", "gun out")
			read_dirty()
			vise.storage.set("robbed_at", vise.time.now())
			sx, sy, sz = mx, my, mz
			aim_at_me()
			say("RUN YOUR POCKETS", "Stand still and give it up. Run or pull a gun and he shoots.", SETTINGS.time_to_choose)
		else
			give_pistol()
			if now - state_t > 6 then
				let_go("he never got the pistol")
			end
		end
	elseif state == "hold" then
		local t = now - state_t
		if t < 1.2 then
			-- A moment to stop walking.
			sx, sy, sz = mx, my, mz
		end
		local moved = math.sqrt((mx - sx) ^ 2 + (my - sy) ^ 2 + (mz - sz) ^ 2)
		if in_car() or moved > SETTINGS.ran then
			fight(string.format("you ran (%.1f m)", moved))
		elseif t > 0.8 and aiming() then
			fight("you pulled a gun")
		elseif t > SETTINGS.time_to_choose then
			take_cash()
		elseif now - ordered_t > 3 then
			aim_at_me()
		end
	elseif state == "cover" or state == "run" then
		local pushed = (limp and d < 3) or yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", him, me, true, true)
		close_t = if state == "run" and d < SETTINGS.too_close and now - state_t > 2.5 then close_t + POLL_S else 0
		if pushed then
			fight("you put hands on him")
		elseif aiming() and d < 45 then
			fight("you pulled a gun on him")
		elseif close_t > 1 then
			fight(string.format("you followed him too close (%.1f m)", d))
		elseif state == "cover" then
			if now - state_t > SETTINGS.covers_s then
				go("run", "he goes")
				run_off()
			elseif now - ordered_t > 2 then
				aim_at_me()
			end
		elseif d > 130 or now - state_t > 120 then
			say("HE GOT AWAY", "Gone: " .. his_haul() .. ".")
			let_go("got away")
		end
	elseif state == "fight" then
		-- Back on his feet and doing nothing: told again.
		if now - ordered_t > 3 and not limp and not yes("PED::IS_PED_IN_COMBAT", "h,h->b", him, me) then
			ordered_t = now
			order("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", him, me, 0, 16, 0, 0)
		end
		if d > 120 or now - state_t > 120 then
			if has_yours() then
				say("HE GOT AWAY", "Gone: " .. his_haul() .. ".")
			end
			let_go("the fight is over")
		end
	end
end)

vise.on_unload(function()
	Notes.drop()
	if place >= 0 then
		vise.storage.set("dropping", false)
	end
	lose_real()
	if him ~= nil then
		call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(him))
	end
end)

local last = vise.storage.get("last_step")
if type(last) == "string" then
	log("last time it got to: " .. last)
end
log("Robbery 1.2 loaded")
