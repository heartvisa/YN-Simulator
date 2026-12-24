--!strict
-- Self Defense 0.2: hitting back is not a crime.
--
-- Somebody hits you first: for a while the fist fight is not reported, and stars you
-- get for it are taken off again. Needs hurt.luau, which says who hit you.
-- Only a fist fight. Raise or fire a gun, or kill him, and the police are the game's
-- own again: nothing is added, nothing held back. Nor are you covered when you
-- started it, when you are wanted already or when you fight the police. Off in
-- missions and cars.

local SETTINGS = {
	covered_s = 30, -- seconds you are covered after each hit you take
	most_stars = 2, -- stars it can take off
}
local TAG = "self_defense: "
local POLL_S = 0.1
-- What Sorry Officer uses during a traffic stop: nobody reports what you do.
local LAW_BITS = { "LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "LAW::_SUPPRESS_WITNESSES_FOR_PED",
	"LAW::_SUPPRESS_WITNESS_REPORTS_FOR_PED" }

local function log(m: string)
	vise.log(string.sub(TAG .. m, 1, 250))
end
local function call(name: string, sig: string, ...: any): (boolean, any)
	return pcall(vise.native.call :: any, name, sig, ...)
end
local function yes(name: string, sig: string, ...: any): boolean
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
local function number_of(name: string, sig: string, ...: any): number
	local ok, v = call(name, sig, ...)
	return if ok and type(v) == "number" then v else 0
end

local now, since = 0.0, 0.0
local me: any = nil
local until_t = -1.0 -- covered until then
local foe: any = nil -- who you are fighting
local held: any = nil -- who the law bits are set on
local shot_t = -100.0 -- you last fired
local said_no_t = -100.0
local hits: { { gun: boolean } } = {}

local function quiet(on: boolean)
	local who = if on then me else held
	if who == nil then
		return
	end
	for _, name in LAW_BITS do
		call(name, "h,b->", who, on)
	end
	held = if on then who else nil
end
local function stars(): number
	return number_of("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me)
end
local function finish(why: string)
	if until_t >= 0 then
		until_t, foe = -1, nil
		quiet(false)
		log("over: " .. why)
	end
end
local out = buffer.create(16)
-- The person right next to you.
local function next_to_you(): any
	local ok, x, y, z = (pcall :: any)(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
	if not ok or type(x) ~= "number" then
		return nil
	end
	buffer.fill(out, 0, 0)
	if not yes("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", x, y, z, 3.0, true, true, out, false, true, true, true) then
		return nil
	end
	local h = buffer.readstring(out, 0, 16)
	return if h ~= me and vise.native.handle_valid(h) then h else nil
end
local function cop(h: any): boolean
	return h ~= nil and yes("PED::_IS_PED_A_COP", "h->b", h)
end
local function hit_by_you(h: any): boolean
	return h ~= nil and yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, me, true, true)
end
local function no(why: string)
	if now - said_no_t > 10 then
		said_no_t = now
		log("not covered: " .. why)
	end
end

local function was_hit(gun: boolean)
	local covered = until_t >= 0
	if not covered then
		if stars() > 0 then
			return no("you are wanted")
		elseif now - shot_t < 10 then
			return no("you fired a gun")
		end
	end
	local h = next_to_you()
	if cop(h) then
		finish("the police")
		return no("it's the police")
	elseif not covered and hit_by_you(h) then
		return no("you hit him first")
	end
	if not covered then
		log(if gun then "they shot first: you are covered" else "they swung first: you are covered")
	end
	if h ~= nil then
		foe = h
	end
	until_t = now + SETTINGS.covered_s
	quiet(true)
end

vise.events.on("hurt_hit", function(t: any)
	if type(t) == "table" then
		table.insert(hits, { gun = t.gun == true })
	end
end)

vise.on_tick(function(dt: number)
	now += dt
	since += dt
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
		finish("you are someone else now")
		me = p
		table.clear(hits)
	end
	local firing = yes("PED::IS_PED_SHOOTING", "h->b", me)
	if #hits == 0 and until_t < 0 then
		if firing then
			shot_t = now
		end
		return
	end
	if yes("VISE::_IS_MISSION_ACTIVE", "->b") or yes("ENTITY::IS_ENTITY_DEAD", "h->b", me)
		or yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false) then
		table.clear(hits)
		return finish("a mission, a car, or you died")
	end
	for _, h in hits do
		was_hit(h.gun)
	end
	table.clear(hits)
	if firing then
		shot_t = now
	end
	if until_t < 0 then
		return
	end
	if firing then
		return finish("you fired a gun")
	elseif yes("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", 0) and yes("WEAPON::IS_PED_ARMED", "h,i32->b", me, 4) then
		return finish("you raised a gun")
	elseif foe ~= nil and vise.native.handle_valid(foe) and yes("ENTITY::IS_ENTITY_DEAD", "h->b", foe) then
		return finish("he is dead")
	elseif now > until_t then
		return finish("nobody hit you for a while")
	end
	local n = stars()
	if n > 0 then
		local h = next_to_you()
		if n > SETTINGS.most_stars or (cop(h) and hit_by_you(h)) then
			return finish(string.format("%d stars, and not for defending yourself", n))
		end
		call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
		log(string.format("took off %d stars: you were defending yourself", n))
	end
end)

vise.on_unload(function()
	quiet(false)
end)
log("Self Defense 0.2 loaded")
