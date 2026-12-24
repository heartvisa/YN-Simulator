--!nocheck
-- Beef: what happens out in the world. One thing at a time: they come for you (on foot or
-- in a car), you slide on one, or one robs you.
local B = require("beef_base")
local K = require("beef_book")
local Z = require("beef_zoe")
local call, yes, order, log, say = B.call, B.yes, B.order, B.log, B.say
local S = { at = nil, chase = nil, seen = 0.0, robbed = nil, find_after = 60, dots = false, snitch = nil, arrived = nil, body = nil, can_take = nil, took_car = nil }
local hit = nil
local UNARMED = 0xA2719263
local POLL = 0.15
local DRIVEBY = 0xD31265F2 -- the firing pattern the game's own scripts use for it
local ROAD = 0x00100014 -- the driving style the game's own scripts use to go after someone
-- eCombatAttributes of this game.
local ALWAYS_FIGHT, NO_FLEE, DRIVEBYS, LEAVE_CAR, CLIPS = 7, 43, 61, 75, 107

local function stage(s, why)
	hit.state, hit.t = s, B.now
	B.step(hit.kind .. " " .. s .. ": " .. why)
end
-- You looking for him or running into him: he does not know you are there yet.
local function calm()
	return hit.kind == "slide" or hit.kind == "bump"
end
local function boss()
	for _, p in hit.people do
		if p.him then
			return p
		end
	end
	return nil
end
local function able(p)
	return p.h ~= nil and B.exists(p.h) and not B.dead(p.h)
end
function S.ours(h)
	if hit ~= nil then
		for _, p in hit.people do
			if p.h == h then
				return true
			end
		end
	end
	return false
end
local function clear_map()
	B.unmark(hit.circle)
	B.unmark(hit.mark)
	hit.circle, hit.mark = nil, nil
	if hit.kind == "slide" then
		B.waypoint_off()
	end
end

-- ---- Over -------------------------------------------------------------------
local function release(gone)
	clear_map()
	B.forget_dots()
	S.seen = 0
	for _, p in hit.people do
		if p.h ~= nil and B.exists(p.h) then
			local up, d = not B.dead(p.h), B.dist(p.h)
			if up then
				order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, false)
				order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", p.h, false)
			end
			if (gone and d > 50) or (up and d > 100) then
				B.remove(p.h)
			else
				if up and not B.seated(p.h) then
					order("TASK::TASK_FLEE_PED", "h,h,i32,u64->", p.h, B.me, 0, B.NO64)
				end
				B.let_be(p.h)
			end
		end
	end
	if hit.car ~= nil and B.exists(hit.car) then
		if B.dist(hit.car) > 100 then
			B.remove(hit.car)
		else
			B.let_be(hit.car)
		end
	end
	if hit.asked_models then
		for m in hit.models do
			order("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", m)
		end
	end
end
function S.call_off(why)
	if hit ~= nil then
		log("called off: " .. why)
		release(true)
		hit = nil
		S.at, S.seen = nil, 0
	end
end
local call_off = S.call_off
local function hit_him(did)
	return did[1] == "you wounded him"
end
local function close(why)
	local o, kind = hit.opp, hit.kind
	local alive = hit.down == nil
	log(string.format("over (%s): he is %s, %d shots seen out of the car", why, hit.down or "up", hit.fired))
	release(false)
	local came, t = hit.came, hit.noticed
	-- How it went, for his history and for you.
	local p, crew, winged = boss(), hit.crew_down, hit.crew_hurt
	local laid_out = p ~= nil and alive and hit.cold_at ~= nil and B.now - hit.cold_at < 4
	local did = {}
	if hit.touched then
		table.insert(did, "you wounded him")
	end
	if crew > 0 then
		table.insert(did, "you dropped " .. crew .. " of his")
	elseif winged then
		table.insert(did, "you hit one of his")
	end
	local how = table.concat(did, ", ")
	local bad = hit.frac ~= nil and hit.frac < 0.3
	local first = string.upper(string.sub(how, 1, 1)) .. string.sub(how, 2)
	hit = nil
	S.at, S.seen = nil, 0
	S.quiet = B.now + 240
	if not K.has(o) or not alive then
		return
	end
	if laid_out and (came or t) then
		-- You blew him down and left him there.
		local _, where = K.dropped(o, false, crew, bad)
		say("YOU LEFT HIM LAID OUT", o.name .. (if where == "hospital" then " is going to the hospital." elseif where == "doc" then "'s people scooped him up."
			else " got up. He's laying low."), 7)
		return
	end
	if kind == "bump" and not t then
		return
	end
	if t then
		o.drop = nil -- he knows you know
	end
	if hit_him(did) and (bad or math.random() < 0.25) then
		-- He got away, but not in one piece.
		if bad and math.random() < 0.5 then
			K.dropped(o, false, crew, true)
			say("HE GOT AWAY", o.name .. " had to go to the hospital.", 7)
		else
			K.doctor(o, 12, first)
			say("HE GOT AWAY", o.name .. " got away, but " .. how .. ".", 7)
		end
		return
	end
	if kind == "slide" or kind == "bump" then
		K.missed(o, if not t then "You backed out" elseif how ~= "" then first else "He got away untouched")
		if t then
			say("HE GOT AWAY", o.name .. (if how ~= "" then " got away, but " .. how .. "." else " got away. You ain't touch him."), 7)
		end
		if t and o.level >= 3 and math.random() < 0.4 then
			S.chase = { o = o, at = B.now + 8 + math.random() * 15 }
			log("he is coming after you")
		end
	elseif came then
		K.missed(o, (if kind == "rob" then "He got away" else "He slid on you") .. (if hit_him(did) then ". Wounded him" elseif crew > 0 then ". Dropped " .. crew else ""))
		if kind ~= "rob" then
			say(string.upper(o.name), "He'll be back.", 7)
		end
	end
end
-- You went down.
function S.you_died()
	S.chase = nil
	if hit == nil then
		return
	end
	local o = hit.opp
	if hit.came and hit.down == nil and K.has(o) then
		K.got_you(o)
		log(o.name .. " got you")
		release(false)
	else
		release(true)
	end
	hit = nil
	S.at, S.seen = nil, 0
	S.quiet = B.now + 600
end

-- ---- Start ------------------------------------------------------------------
local function person(model, him, seat, o)
	local L = K.level(o)
	return { h = nil, model = model, him = him, seat = seat, asked = 0, tries = 0, gun = if him then L.gun elseif o.level >= 4 then B.SMG else B.PISTOL,
		gun_t = -100, gun_n = 0, down = false, told = -100 }
end
local function begin(kind, o, n, test)
	local people, models = {}, {}
	for i = 1, n do
		-- In a car he sits next to the driver: he is the one who shoots.
		local him = if kind == "car" then i == 2 else i == 1
		local m = if him then o.model else K.crew_look(o)
		models[m] = true
		table.insert(people, person(m, him, if kind == "car" then i - 2 else nil, o))
	end
	local car = B.CARS[o.car][1]
	if kind == "car" then
		models[car] = true
	end
	hit = { opp = o, kind = kind, test = test, people = people, models = models, car_model = car, car = nil, state = "", t = B.now, x = 0, y = 0, z = 0, hd = 0,
		tries = 0, turned = 0, i = 1, look = 0, plan_b = false, moved_t = B.now, hx = 0, hy = 0, told = -100, began = B.now, pass_s = 8 + math.random() * 5,
		stays = math.random() < 0.15 + 0.15 * o.level, fired = 0, down = nil, looted = false, cold_t = 0, crew_down = 0, crew_hurt = false, touched = false, cold_at = nil, near_t = 0.0, came = false, noticed = false }
	S.at = hit
end
local function ask_models()
	hit.asked_models = true
	for m in hit.models do
		order("STREAMING::REQUEST_MODEL", "u64->", m)
	end
end
function S.spin(o, kind)
	local L = K.level(o)
	begin(kind, o, if kind == "car" then L.car else L.foot)
	ask_models()
	stage("load", string.format("%s (%s), level %d, %d of them", o.name, o.gang, o.level, #hit.people))
end
local function speed_of(h)
	local ok, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", h)
	return if ok and type(v) == "number" then v else 0
end
local function your_car()
	local ok, v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", B.me, false)
	return if ok and B.exists(v) then v else nil
end
-- jack: you sit in your car, he comes to the window.
function S.rob(o, jack)
	begin("rob", o, 1)
	hit.jack = jack == true
	ask_models()
	stage("load", string.format("%s (%s)", o.name, o.gang))
end
-- You go looking for him, with what you know (none: for sure, as the tests have it).
function S.pick_spot(o)
	local spots = B.SPOTS[o.gang]
	local order_ = {}
	for i, s in spots do
		table.insert(order_, { i = i, d = B.flat(s[2], s[3]) })
	end
	table.sort(order_, function(a, b)
		return a.d < b.d
	end)
	-- One of the three nearest, not where he was last time if there is a choice.
	local pick = {}
	for k = 1, math.min(3, #order_) do
		if order_[k].i ~= o.spot or #order_ == 1 then
			table.insert(pick, order_[k].i)
		end
	end
	return pick[math.random(#pick)]
end
function S.slide(o, drop)
	drop = drop or { spot = S.pick_spot(o), r = 120.0, there = true }
	o.spot = drop.spot
	local s = B.SPOTS[o.gang][o.spot]
	begin("slide", o, 1 + K.level(o).with + (if drop.setup then 2 else 0))
	hit.drop, hit.setup = drop, drop.setup
	local a, r = math.random() * math.pi * 2, 25 + math.random() * 45
	hit.tx, hit.ty, hit.tz = s[2] + math.cos(a) * r, s[3] + math.sin(a) * r, s[4]
	-- The circle is not centred on him.
	a, r = math.random() * math.pi * 2, math.random() * drop.r * 0.45
	hit.cx, hit.cy, hit.place = hit.tx + math.cos(a) * r, hit.ty + math.sin(a) * r, s[1]
	hit.circle = B.circle(hit.cx, hit.cy, drop.r)
	hit.circle_t = B.now
	B.waypoint(hit.cx, hit.cy, hit.tz)
	stage("area", string.format("%s at %s, %.0f m away", o.name, s[1], B.flat(hit.tx, hit.ty)))
	K.save()
	return s[1]
end
-- You run into one of them: he is out there, living his life.
function S.bump(o)
	begin("bump", o, 1 + math.min(K.level(o).with, math.random(0, 2)))
	local a, r = math.random() * math.pi * 2, 44 + math.random() * 16
	hit.tx, hit.ty, hit.tz = B.x + math.cos(a) * r, B.y + math.sin(a) * r, B.z
	ask_models()
	stage("load", string.format("%s (%s), level %d, is around", o.name, o.gang, o.level))
end
function S.sliding_on(o)
	return hit ~= nil and hit.kind == "slide" and hit.opp == o
end

-- ---- Making them -------------------------------------------------------------
local buf = buffer.create(32)
local function find_ped(p, x, y, z)
	buffer.fill(buf, 0, 0)
	hit.look += 1
	local all = hit.look % 2 == 0
	if not yes("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", x, y, z, 5.0, true, true, buf, false, all, all, all) then
		return nil
	end
	local h = buffer.readstring(buf, 0, 16)
	if h == B.me or not B.exists(h) or B.dead(h) or S.ours(h) or B.seated(h) or B.model_of(h) ~= p.model then
		return nil
	end
	return h
end
local function arm(p, out)
	if p.down or p.h == nil then
		return
	end
	if yes("WEAPON::IS_PED_ARMED", "h,i32->b", p.h, 4) then
		return
	end
	local has = yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", p.h, p.gun, 0, false)
	if has and not out then
		return
	end
	if B.now - p.gun_t < 1 or p.gun_n >= 7 then
		return
	end
	p.gun_t = B.now
	p.gun_n += 1
	if p.gun_n == 4 then
		p.gun = B.PISTOL
		has = false
	end
	if not has then
		order("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", p.h, p.gun, 1)
	end
	if out then
		order("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", p.h, p.gun, true, 0, false, false, 0)
	end
end
local function dress(p)
	local h, L = p.h, K.level(hit.opp)
	order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
	order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
	order("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, 255, false)
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
	order("PED::SET_PED_FLEE_ATTRIBUTES", "h,i32,b->", h, 0, false)
	for _, a in { ALWAYS_FIGHT, NO_FLEE, DRIVEBYS, CLIPS } do
		order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", h, a, true)
	end
	order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", h, LEAVE_CAR, hit.kind ~= "car")
	order("PED::SET_PED_ACCURACY", "h,i32->", h, math.floor(L.aim * (if p.him then 1 else 0.75) * (if hit.kind == "car" then 0.65 else 1)))
	-- What makes a big one big. Not while he is robbing you: he is your size then.
	local health = if p.him then L.health elseif hit.opp.level >= 4 then 230 else 200
	local ok, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", h)
	if health > 200 and ok and type(hp) == "number" and hp < 1000 then
		order("ENTITY::SET_ENTITY_MAX_HEALTH", "h,i32->", h, health)
		order("PED::SET_PED_MAX_HEALTH", "h,i32->", h, health)
		order("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", h, health, B.NO_H, false, false)
	end
	if p.him and L.vest > 0 then
		for zone = 0, 5 do
			order("PED::_FORCE_SET_PED_ARMOUR_ON_BODY_PART", "h,f32,i32,b->", h, L.vest, zone, false)
		end
	end
	if p.him and L.hits > 1 then
		order("PED::SET_PED_TO_PLAYER_WEAPON_DAMAGE_MODIFIER", "h,f32->", h, L.hits)
	end
	if hit.kind ~= "rob" then
		arm(p, not calm() or hit.opp.level >= 4 or hit.setup ~= nil)
	end
end
local function facing(x, y)
	return math.atan2(-(B.x - x), B.y - y)
end
local function make_spot()
	for _ = 1, 3 do
		hit.tries += 1
		local a = math.random() * math.pi * 2
		if hit.kind == "car" then
			local r = 75 + math.random() * 50
			local x, y, z, h = B.road_near(B.x + math.cos(a) * r, B.y + math.sin(a) * r)
			if x ~= nil then
				local d = B.flat(x, y)
				if d > 55 and d < 160 and math.abs(z - B.z) < 15 and (not B.in_view(x, y) or (hit.tries > 25 and d > 100)) then
					hit.x, hit.y, hit.z, hit.hd = x, y, z + 0.5, h
					return true
				end
			end
		elseif calm() then
			-- Somewhere you can stand, near where he should be.
			local spread = math.min(4 + hit.tries * 2, 45)
			local gx, gy = hit.tx + math.cos(a) * spread, hit.ty + math.sin(a) * spread
			local gz = if hit.tries % 2 == 0 then B.z else hit.tz
			local x, y, z = B.walk_near(gx, gy, gz)
			if x == nil and hit.tries > 8 then
				local nx, ny, nz, h = B.road_near(gx, gy, gz)
				if nx ~= nil then
					x, y = nx + math.cos(h) * 6, ny + math.sin(h) * 6
					z = B.ground(x, y, nz) or nz
				end
			end
			if x ~= nil then
				local d = B.flat(x, y)
				if d > 32 and d < (if hit.kind == "bump" then 70 else 125) and math.abs(z - B.z) < 18 and (d > 60 or not B.in_view(x, y)) and (x - hit.tx) ^ 2 + (y - hit.ty) ^ 2 < 70 ^ 2 then
					hit.x, hit.y, hit.z, hit.hd = x, y, z, math.random() * math.pi * 2
					return true
				end
			end
		else
			local near = hit.kind == "rob"
			-- Far enough that you do not see him appear.
			local r = if near then 30 + math.random() * 14 else 36 + math.random() * 16
			local x, y = B.x + math.cos(a) * r, B.y + math.sin(a) * r
			local z = B.ground(x, y)
			local flat = z ~= nil and math.abs(z - B.z) < 5
			if not B.in_view(x, y) and (flat or hit.tries > 24) then
				hit.x, hit.y, hit.z, hit.hd = x, y, if flat then z else B.z, facing(x, y)
				return true
			end
		end
	end
	return false
end
local CAR_LOOKS = { 0, 0x2, 0x40, 0x42 }
local function make()
	if hit.state == "load" then
		for m in hit.models do
			if not yes("STREAMING::HAS_MODEL_LOADED", "u64->b", m) then
				if B.now - hit.t > 12 then
					call_off("the models did not load: " .. m)
				end
				return
			end
		end
		if make_spot() then
			log(string.format("a spot %.0f m away after %d tries", B.flat(hit.x, hit.y), hit.tries))
			stage(if hit.kind == "car" then "car" else "people", "everything is loaded")
		elseif B.now - hit.t > 25 then
			if hit.kind == "slide" and B.flat(hit.tx, hit.ty) < 25 then
				-- Nowhere near there to stand: he is out on the road instead.
				local a = math.random() * math.pi * 2
				hit.tx, hit.ty = B.x + math.cos(a) * 60, B.y + math.sin(a) * 60
			end
			if hit.kind == "slide" and hit.t2 == nil then
				hit.t2, hit.t, hit.tries = true, B.now, 9
				return
			end
			if hit.kind == "slide" then
				say("HE DIPPED", hit.opp.name .. " ain't here. Try again.", 6)
			end
			call_off("no spot to put him")
		end
	elseif hit.state == "car" then
		if not hit.asked then
			local ok, r = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", hit.car_model, hit.x, hit.y, hit.z, hit.hd)
			if ok and r == 1 then
				hit.asked = true
				hit.t = B.now
			elseif not ok or r ~= 0 or B.now - hit.t > 8 then
				call_off("the game did not make the car: " .. tostring(r))
			end
			return
		end
		hit.look += 1
		local ok, v = call("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", hit.x, hit.y, hit.z, 12.0, hit.car_model, CAR_LOOKS[hit.look % 4 + 1])
		if ok and B.exists(v) and B.model_of(v) == hit.car_model then
			local x, y = B.where(v)
			if x ~= nil and (x - hit.x) ^ 2 + (y - hit.y) ^ 2 < 64 then
				hit.car = v
				order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
				order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", v, true)
				order("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", v, 255, false)
				order("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, false, 0, false)
				order("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", v, true, true, false)
				stage("people", "the car is there")
				return
			end
		end
		if B.now - hit.t > 8 then
			call_off("the car did not show up")
		end
	else
		local p = hit.people[hit.i]
		local side = if hit.kind == "car" then 3.5 else (hit.i - 1) * 2.2
		local x, y = hit.x + math.cos(hit.hd) * side, hit.y + math.sin(hit.hd) * side
		if p.asked == 0 then
			if (hit.kind == "rob" or hit.kind == "foot") and hit.i == 1 and p.tries == 0 and hit.turned < 12 and B.in_view(hit.x, hit.y) then
				-- You turned that way since: somewhere else.
				hit.turned += 1
				if not make_spot() then
					hit.turned -= 1
				end
				if B.now - hit.t > 15 then
					hit.turned = 99
				end
				return
			end
			local ok, r = call("VISE::_CREATE_PED", "u64,v3,f32->i32", p.model, x, y, hit.z, hit.hd)
			if ok and r == 1 then
				p.asked = B.now
			else
				p.tries += 1
				if not ok or p.tries > 20 then
					call_off("the game did not make him: " .. tostring(r))
				end
			end
			return
		end
		if p.h == nil then
			p.h = find_ped(p, x, y, hit.z)
			if p.h ~= nil then
				p.asked = B.now
				dress(p)
				if p.seat == nil then
					order("ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY", "h,b->b", p.h, false)
				end
			end
		end
		local ready = p.h ~= nil
		if p.h ~= nil and p.seat ~= nil then
			ready = B.seated(p.h)
			if not ready then
				order("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", p.h, hit.car, p.seat)
				ready = B.seated(p.h)
			end
		end
		if ready then
			hit.i += 1
		elseif B.now - p.asked > 5 then
			if p.him or p.seat == -1 then
				call_off(if p.h == nil then "he did not show up" else "he would not get in the car")
				return
			end
			-- The others come without him.
			log("one fewer: " .. (if p.h == nil then "not there" else "no seat"))
			if p.h ~= nil then
				B.remove(p.h)
			end
			table.remove(hit.people, hit.i)
		end
		if hit ~= nil and hit.i > #hit.people then
			stage(if calm() then "chill" elseif hit.kind == "rob" then "walk" else "come",
				string.format("%d of them, %.0f m away", #hit.people, B.dist(boss().h)))
			hit.moved_t = B.now
			if hit.kind == "slide" and S.arrived ~= nil then
				S.arrived(hit.opp, hit.tx, hit.ty, hit.z)
			end
		end
	end
end

-- ---- Orders --------------------------------------------------------------------
local function fight(p)
	p.told = B.now
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", p.h, false)
	order("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", p.h, B.me, 0, 16, 0, 0)
	order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
end
local function all_fight(why)
	hit.came, hit.noticed = true, true
	S.seen = 0
	stage("fight", why)
	for _, p in hit.people do
		if able(p) then
			arm(p, true)
			fight(p)
		end
	end
end
-- With nothing in his hand: one who runs with it out drops it.
local function put_away(p)
	p.gun_n = math.min(p.gun_n, 3)
	order("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", p.h, UNARMED, true, 0, false, false, 0)
end
local function run_off(p)
	put_away(p)
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", p.h, true)
	order("TASK::TASK_FLEE_PED", "h,h,i32,u64->", p.h, B.me, 0, B.NO64)
	order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
end
local function drive_at_you(speed)
	hit.told = B.now
	local d = hit.people[1].h
	order("TASK::TASK_VEHICLE_MISSION_PED_TARGET", "h,h,h,i32,f32,u32,f32,f32,b->", d, hit.car, B.me, 4, speed, ROAD, 4.0, 12.0, true)
	order("PED::SET_PED_KEEP_TASK", "h,b->", d, true)
end
local function shoot_out(p)
	p.told = B.now
	order("TASK::TASK_DRIVE_BY", "h,h,h,v3,f32,i32,b,u32->", p.h, B.me, B.NO_H, 0.0, 0.0, 0.0, 70.0, 20, true, DRIVEBY)
	order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
end
local function hop_out(why)
	stage("out", why)
	hit.came = true
	for _, p in hit.people do
		if able(p) then
			order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", p.h, LEAVE_CAR, true)
			if B.seated(p.h) then
				order("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", p.h, 0, 0)
			end
			p.told = B.now - 1.5
		end
	end
end
S.arm, S.fight_you, S.shoot_out = arm, fight, shoot_out
function S.aiming()
	return yes("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", 0) or yes("PED::IS_PED_SHOOTING", "h->b", B.me)
end
local function hurt(p)
	return p.h ~= nil and B.exists(p.h) and yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", p.h, B.me, true, true)
end

-- ---- Your stuff back ---------------------------------------------------------------
-- One gun at a time: the game gives each a moment later.
local owed, owed_t = {}, 0.0
local function have_gun(g)
	return yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", B.me, g, 0, false)
end
S.have_gun = have_gun
function S.owed_tick()
	if #owed == 0 or B.now < owed_t then
		return
	end
	owed_t = B.now + 0.7
	local e = owed[1]
	if have_gun(e.gun) then
		log(B.GUNS[e.gun] .. (if e.tries > 0 then " is back" else ": you have one already"))
		table.remove(owed, 1)
		owed_t = B.now
	elseif e.tries >= 4 then
		log(B.GUNS[e.gun] .. " could not be given back")
		table.remove(owed, 1)
	else
		e.tries += 1
		order("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", B.me, e.gun, 1, if e.tries <= 2 then 0 else 1)
	end
end
function S.forget_owed()
	owed = {}
end
local function loot()
	hit.looted, hit.looted_t = true, B.now
	local o = hit.opp
	local cash, guns = K.unhold(o)
	local his = math.random(60, 200) * o.level
	B.money(B.WALLET, cash + his)
	for _, g in guns do
		table.insert(owed, { gun = g, tries = 0 })
	end
	owed_t = B.now
	B.step(string.format("gave back $%d, %d guns and $%d of his", cash, #guns, his))
	if Z.together() then
		-- What he took, and now and then a pack of his own.
		local yours, pack = o.pack, Z.his(o.level)
		o.pack = nil
		K.save()
		for p = 1, 4 do
			pack[p] += if yours ~= nil then yours[p] else 0
			if pack[p] > 0 then
				Z.give(p, pack[p])
			end
		end
		if (o.dirty or 0) > 0 then
			local n = o.dirty
			o.dirty = nil
			K.save()
			Z.give_dirty(n)
			B.later_say("DIRTY MONEY TOO", "You got your " .. B.dollars(n) .. " of dirty money back.", 5)
		end
		if not Z.empty(pack) then
			log("his pack: " .. Z.words(pack))
			B.later_say("HIS PACK TOO", "You got " .. Z.words(pack) .. ".", 5)
		end
	end
	if cash > 0 or #guns > 0 then
		say("GOT IT BACK", (if cash > 0 then B.dollars(cash) else "Your guns") .. (if cash > 0 and #guns > 0 then " and your guns" else "")
			.. ", plus " .. B.dollars(his) .. " of his.")
	else
		say("RAN HIS POCKETS", B.dollars(his) .. ". It's yours now.", 5)
	end
end
-- He goes down, dead or out cold. Once.
local function boss_watch()
	local p, o = boss(), hit.opp
	if p == nil or p.h == nil or not B.exists(p.h) then
		return
	end
	local okh, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", p.h)
	if okh and type(hp) == "number" then
		hit.frac = hp / K.level(o).health
	end
	if B.dead(p.h) then
		if hit.down ~= "dead" then
			local was = hit.down
			hit.down, hit.down_t = "dead", B.now
			p.down = true
			if was == nil then
				local held = o.cash > 0 or #o.guns > 0
				hit.final = K.dropped(o, true, hit.crew_down)
				if S.body ~= nil then
					S.body(o.gang, 2, "you dropped " .. o.name)
				end
				local go = if held then " Go get your stuff." else ""
				if hit.final then
					say("HE'S GONE", o.name .. " is dead." .. (if go ~= "" then go else " That beef is over."), 8)
				else
					say("HE'S DOWN", if go ~= "" then "Get your stuff off " .. o.name .. "." else o.name .. " is going to the hospital.", 7)
				end
			elseif o.level >= 5 then
				hit.final = true
				K.over(o, "dead for good")
				say("HE'S GONE", o.name .. " is dead. That beef is over.", 7)
			elseif K.has(o) then
				o.back, o.doc, o.rest = math.max(o.back, K.played + 3600), false, 0
				K.save()
			end
			B.unmark(hit.mark)
			hit.mark = nil
		end
	elseif hit.down == nil and B.cold(p.h) then
		hit.cold_t += POLL
		hit.cold_at = B.now
		if hit.cold_t > 20 or (hit.cold_t > 5 and B.dist(p.h) < 2.5) then
			hit.down, hit.down_t = "out cold", B.now
			p.down = true
			K.dropped(o, false, hit.crew_down, hit.frac ~= nil and hit.frac < 0.3)
			if S.body ~= nil then
				S.body(o.gang, 1, "you laid out " .. o.name)
			end
			say("HE'S OUT COLD", "Run his pockets before his people come.", 6)
		end
	elseif hit.down == nil then
		hit.cold_t = 0
	end
	if hit.down ~= nil and not hit.looted and not B.driving and B.dist(p.h) < 2.5 then
		loot()
	end
end
-- He is done: when to leave it.
local function wrap_up(up, near)
	if hit.down == nil then
		return false
	end
	local p = boss()
	local far = p == nil or not B.exists(p.h) or B.dist(p.h) > 90
	if (hit.looted or far or B.now - hit.down_t > 150) and (up == 0 or near > 70 or B.now - hit.down_t > 60) then
		close("he is done")
		return true
	end
	return false
end

-- ---- They come, or it went off ----------------------------------------------------------
local function count()
	local up, near = 0, 1e9
	for _, p in hit.people do
		if not p.hurt and hurt(p) then
			p.hurt = true
			if p.him then
				hit.touched = true
			else
				hit.crew_hurt = true
			end
		end
		if not S.dots and able(p) and hit.came then
			B.no_dot(p.h, hit.mark)
		end
		if able(p) and not (p.him and hit.down ~= nil) then
			up += 1
			near = math.min(near, B.dist(p.h))
			if not p.down and not B.seated(p.h) and B.limp(p.h) then
				p.down = true -- on the ground once: he does not get a new gun
			end
			if hit.came and B.seated(p.h) and yes("PED::IS_PED_SHOOTING", "h->b", p.h) then
				hit.fired += 1
			end
		elseif p.h ~= nil and not p.him and not p.counted then
			p.counted, p.down = true, true
			hit.crew_down += 1
			if S.body ~= nil and (hit.came or calm()) then
				S.body(hit.opp.gang, 1, "one of his")
			end
		end
	end
	return up, near
end
local function keep_fighting()
	for _, p in hit.people do
		if able(p) and not (p.him and hit.down ~= nil) then
			if not p.down then
				arm(p, true)
			end
			if B.now - p.told > 3 and not B.seated(p.h) and not B.limp(p.h) and not yes("PED::IS_PED_IN_COMBAT", "h,h->b", p.h, B.me) then
				fight(p)
			end
		end
	end
end
local function come()
	boss_watch()
	local up, near = count()
	if wrap_up(up, near) then
		return
	elseif up == 0 and hit.down == nil then
		return close("nobody left")
	elseif up > 0 and hit.state ~= "come" and near > 170 then
		return close("they are far away")
	elseif B.now - hit.began > 420 and not calm() then
		return close("long enough")
	elseif hit.state == "come" and near > 260 then
		return call_off("you are too far away")
	end
	if hit.kind ~= "car" or hit.state == "out" then
		if hit.state == "come" then
			if B.now - hit.told > 2 then
				hit.told = B.now
				for _, p in hit.people do
					if able(p) then
						order("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", p.h, B.me, -1, 2.0, if near > 20 then 2.0 else 1.5)
					end
				end
			end
			if B.driving and near > 40 then
				return call_off("you drove off")
			elseif near < 15 or B.now - hit.t > 30 then
				local him = boss()
				if him ~= nil and able(him) then
					hit.opp.fit = B.wearing(him.h) or hit.opp.fit
				end
				all_fight(string.format("they start, %.0f m", near))
			end
			return
		end
		if hit.flees then
			if near > 130 then
				close("he ran")
			end
			return
		end
		return keep_fighting()
	end

	-- In the car.
	local driver = hit.people[1]
	if not B.exists(hit.car) then
		return hop_out("the car is gone")
	elseif not able(driver) or not B.seated(driver.h) then
		return hop_out("nobody is driving")
	end
	local x, y = B.where(hit.car)
	if x ~= nil and (x - hit.hx) ^ 2 + (y - hit.hy) ^ 2 > 9 then
		hit.hx, hit.hy, hit.moved_t = x, y, B.now
	end
	local d = B.dist(hit.car)
	if hit.state == "leave" then
		if B.now - hit.moved_t > 8 and B.now - hit.t > 8 and d < 60 then
			return hop_out("they can not drive off")
		elseif d > 170 or B.now - hit.t > 45 then
			close("they drove off")
		elseif B.now - hit.told > 12 then
			hit.told = B.now
			order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", driver.h, hit.car, 28.0, ROAD, false)
		end
		return
	end
	-- Standing next to you to shoot is not stuck.
	if B.now - hit.moved_t > 6 and (hit.state == "come" or d > 25) then
		if d < 60 then
			return hop_out(string.format("the car is stuck %.0f m away", d))
		elseif B.now - hit.moved_t > 20 then
			return call_off("the car never got to you")
		end
	end
	if hit.state == "come" then
		if B.now - hit.told > 3 then
			drive_at_you(if B.driving then 32.0 else 20.0)
		end
		if d < 38 then
			hit.came = true
			stage("shoot", string.format("they pull up, %.0f m", d))
			for i, p in hit.people do
				if i > 1 and able(p) then
					arm(p, true)
					shoot_out(p)
				end
			end
			drive_at_you(if B.driving then 32.0 else 8.0)
		end
		return
	end
	local t = B.now - hit.t
	local guns_up = 0
	for i, p in hit.people do
		if i > 1 and able(p) and B.seated(p.h) then
			guns_up += 1
			arm(p, true)
			if B.now - p.told > 5 and d < 60 and not hit.plan_b then
				shoot_out(p)
			end
		end
	end
	if guns_up == 0 then
		return hop_out("only the driver is left")
	end
	if t > 4 and hit.fired == 0 and not hit.plan_b then
		hit.plan_b = true
		log("no shots with the drive-by order: told to fight from their seats")
		for i, p in hit.people do
			if i > 1 and able(p) then
				fight(p)
			end
		end
	elseif t > 9 and hit.fired == 0 and d < 45 then
		return hop_out("no shots out of the car")
	end
	if B.now - hit.told > 3 then
		drive_at_you(if B.driving then 32.0 else 8.0)
	end
	if t > hit.pass_s and not B.driving or t > 40 then
		if hit.stays and d < 45 then
			hop_out("they get out")
		else
			stage("leave", string.format("%d shots seen", hit.fired))
			hit.told = B.now
			order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", driver.h, hit.car, 28.0, ROAD, false)
		end
	end
end

-- ---- You slide --------------------------------------------------------------------------
local function area()
	if B.now - hit.t > 1800 then
		say("HE DIPPED", hit.opp.name .. " ain't at " .. hit.place .. " no more.", 6)
		return call_off("you took too long")
	end
	local d = B.flat(hit.tx, hit.ty)
	if not hit.drop.there then
		if d < 90 then
			hit.near_t += POLL
			if hit.near_t > 45 then
				local o = hit.opp
				o.drop = nil
				K.hist(o, "He wasn't there")
				K.save()
				say("HE AIN'T HERE", o.name .. " ain't around here no more.", 6)
				call_off("bad information")
			end
		end
		return
	end
	if d < 100 then
		ask_models()
		stage("load", string.format("you are %.0f m from there", d))
	end
end
local function sees_you(p)
	local x, y = B.where(p.h)
	if x == nil then
		return false, 1e9
	end
	local d = B.dist(p.h)
	local range = K.level(hit.opp).sees * (if p.him then 1 else 0.8)
	if d > range then
		return false, d
	end
	if d > 3.5 then
		local ok, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", p.h)
		if ok and type(fx) == "number" and type(fy) == "number" and ((B.x - x) * fx + (B.y - y) * fy) / math.max(d, 0.1) < 0.1 then
			return false, d
		end
		local ok2, clear = call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", p.h, B.me, true, false)
		if ok2 and clear ~= true then
			return false, d
		end
	end
	return true, d
end
local function chill()
	local o, L = hit.opp, K.level(hit.opp)
	boss_watch()
	if hit == nil then
		return
	end
	local up, near = count()
	local p = boss()
	if hit.down ~= nil or hit.crew_down > 0 then
		if up > 0 then
			return all_fight("somebody of theirs went down")
		end
		hit.came, hit.noticed = true, true
		S.seen = 0
		stage("fight", "he went down")
		return
	end
	if p == nil or not B.exists(p.h) then
		say("HE DIPPED", o.name .. " got out of there.", 5)
		return close("he is gone")
	end
	local d = B.dist(p.h)
	if near > 230 then
		return close("you left")
	elseif hit.kind == "bump" and B.now - hit.t > 240 then
		return close("he went his way")
	elseif B.now - hit.t > 900 then
		say("HE DIPPED", o.name .. " got out of there.", 5)
		return close("long enough")
	end
	-- What they do with their time.
	for i, q in hit.people do
		if hit.kind == "bump" and B.now - hit.t < 100 then
			-- On his way somewhere, and that is past you.
			if able(q) and B.now - q.told > 14 then
				q.told = B.now
				local a, r = math.random() * math.pi * 2, 9 + math.random() * 10
				local x, y, z = B.walk_near(B.x + math.cos(a) * r, B.y + math.sin(a) * r, B.z)
				if x == nil then
					x, y, z = B.x + math.cos(a) * r, B.y + math.sin(a) * r, B.z
				end
				order("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,u64,u32,f32->", q.h, x, y, z, 1.0, B.NO_H, B.NO64, 0, -1.0)
				order("PED::SET_PED_KEEP_TASK", "h,b->", q.h, true)
			end
		elseif able(q) and B.now - q.told > (if i == 1 then 24 else 17) + i * 3 then
			q.told = B.now
			if (o.level <= 2 and i == 1) or hit.kind == "bump" or math.random() < 0.4 then
				order("TASK::TASK_WANDER_IN_AREA", "h,v3,f32,f32,f32,b->", q.h, hit.x, hit.y, hit.z, if hit.kind == "bump" then 45.0 else 12.0, if hit.kind == "bump" then 12.0 else 2.0, 6.0, false)
			else
				order("TASK::TASK_STAND_STILL", "h,i32->", q.h, 30000)
			end
			order("PED::SET_PED_KEEP_TASK", "h,b->", q.h, true)
		end
	end
	-- What he has on today: his clothes are new each time, so it is read off him.
	if hit.fit == nil and B.now - hit.t > 1 then
		local fit, other = B.wearing(p.h)
		if fit ~= nil then
			hit.fit, o.fit = fit, fit
			K.save()
			log(string.format("he has on: %s (%d pieces more)", fit, other or 0))
			if hit.kind == "slide" then
				say("WORD IS", B.few(o.name .. " got on", fit), 7)
			end
		elseif B.now - hit.t > 12 then
			hit.fit = ""
			log("could not tell what he has on, " .. tostring(other) .. " pieces")
		end
	end
	-- You look for him yourself first. After a while somebody tells you where he is.
	if near < 160 then
		hit.near_t += POLL
	end
	if hit.kind == "slide" and not hit.spotted and S.find_after ~= nil and hit.near_t >= S.find_after then
		hit.spotted = true
		say("SOMEBODY SEEN HIM", "He's on your map. " .. (if o.level <= 2 then "He's lackin." elseif o.level >= 4 then "He's ready." else "He ain't alone."), 5)
	end
	if hit.spotted then
		local x, y, z = B.where(p.h)
		if x ~= nil then
			if hit.mark == nil and not hit.no_mark then
				hit.mark = B.mark(x, y, z)
				hit.no_mark = hit.mark == nil
			elseif hit.mark ~= nil then
				order("MAP::SET_BLIP_COORDS", "i32,v3->", hit.mark, x, y, z)
			end
		end
	end
	-- Has he seen you?
	local any, closest = false, 1e9
	for _, q in hit.people do
		if able(q) then
			if hurt(q) then
				return all_fight("you hit one of them")
			end
			local s, qd = sees_you(q)
			if s then
				any = true
				closest = math.min(closest, qd)
			end
		end
	end
	local gun_out = S.aiming()
	if yes("PED::IS_PED_SHOOTING", "h->b", B.me) and near < 60 then
		return all_fight("you let off a shot")
	end
	if any then
		local rate = POLL / L.quick * (1.6 - math.min(1, closest / L.sees)) * (if gun_out then 2.5 else 1)
		S.seen = math.min(1, S.seen + rate)
	else
		S.seen = math.max(0, S.seen - POLL / 5)
	end
	if hit.setup ~= nil and (d < 34 or (near < 95 and B.now - hit.t > 22)) then
		if S.snitch ~= nil then
			S.snitch(hit.setup)
		end
		B.say_now("IT'S A SETUP", hit.setup .. " put them on you!", 6)
		return all_fight("a setup")
	end
	if d < 30 and hit.dice == nil and hit.kind == "slide" then
		hit.dice = math.random()
		if hit.dice < L.ambush then
			B.say_now("IT'S A SETUP", "They was waiting on you!", 4)
			return all_fight("they were waiting")
		end
	end
	if S.seen >= 1 and hit.kind == "bump" and o.rest > K.played and math.random() < 0.6 then
		-- He lets it be today.
		K.hist(o, "Y'all seen each other")
		say(string.upper(o.name), "Y'all locked eyes. He kept moving.", 6)
		return close("he lets it be")
	end
	if S.seen >= 1 then
		if math.random() < L.runs then
			hit.came, hit.noticed, hit.flees = true, true, true
			S.seen = 0
			stage("fight", "he sees you and runs")
			run_off(p)
		else
			all_fight("he sees you")
		end
	end
end

-- ---- He robs you -------------------------------------------------------------------------
local function aim_at_you(p)
	hit.told = B.now
	order("TASK::TASK_GO_TO_ENTITY_WHILE_AIMING_AT_ENTITY", "h,h,h,f32,f32,i32,i32,u32->", p.h, B.me, B.me, 1.0, 2.5, 0, 0, 0)
end
local function take_it(p)
	local o = hit.opp
	local cash = B.take(B.WALLET, B.money(B.WALLET, 0))
	local guns = {}
	for g in B.GUNS do
		if have_gun(g) then
			table.insert(guns, g)
		end
	end
	if #guns > 0 then
		-- As Broke Mode does: 2 is handguns, 3 long guns.
		order("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", B.me, 2, 0)
		order("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", B.me, 3, 0)
	end
	K.hold(o, cash, guns)
	K.hist(o, "He robbed you")
	B.step(string.format("took $%d and %d guns", cash, #guns))
	-- And all of what you carry.
	local pack = Z.together() and Z.worth() > 0
	local dirty = if Z.together() then Z.dirty else 0
	if Z.together() then
		Z.take_dirty(function(got)
			if got > 0 then
				o.dirty = (o.dirty or 0) + got
				K.save()
				log("he took " .. got .. " of dirty money")
			end
		end)
	end
	if pack then
		o.pack = o.pack or { 0, 0, 0, 0 }
		for p = 1, 4 do
			local n = Z.have[p]
			if n > 0 then
				Z.take(p, n, function(got)
					o.pack[p] += got
					K.save()
					log("he took " .. got .. " " .. Z.NAMES[p])
				end)
			end
		end
	end
	local l = { B.dollars(cash) }
	if dirty > 0 then
		table.insert(l, B.dollars(dirty) .. " dirty")
	end
	if #guns > 0 then
		table.insert(l, "guns")
	end
	if pack then
		table.insert(l, "your pack")
	end
	say("ROBBED", o.name .. " got " .. table.concat(l, ", ") .. ".", 8)
	if math.random() < 0.08 then
		return all_fight("he shoots anyway")
	end
	stage("cover", "he has it, gun still on you")
	aim_at_you(p)
end
-- He never takes his eyes off you. First backwards with the gun on you, then off at a run
-- with it in his hand (not as the game's scared people run: those drop what they hold).
local function away_from_you(p, far)
	local x, y, z = B.where(p.h)
	local a = math.atan2(y - B.y, x - B.x) + (math.random() - 0.5) * 0.9
	local tx, ty = x + math.cos(a) * far, y + math.sin(a) * far
	local wx, wy, wz = B.walk_near(tx, ty, z)
	if wx ~= nil and (wx - B.x) ^ 2 + (wy - B.y) ^ 2 > (x - B.x) ^ 2 + (y - B.y) ^ 2 then
		return wx, wy, wz
	end
	return tx, ty, B.ground(tx, ty, z) or z
end
local function back_off(p)
	hit.told = B.now
	local x, y, z = away_from_you(p, 14)
	order("TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_ENTITY", "h,v3,h,f32,f32,i32,i32,u32,h->", p.h, x, y, z, B.me, 1.5, 1.0, 0, 0, 0, B.NO_H)
	order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
end
local function get_away(p)
	hit.told = B.now
	local x, y, z = away_from_you(p, 70)
	order("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,u64,u32,f32->", p.h, x, y, z, 3.0, B.NO_H, B.NO64, 0, -1.0)
	order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
end
-- He has the ups on you: go for it now and it goes bad.
local function the_ups(p)
	local L = K.level(hit.opp)
	order("PED::SET_PED_ACCURACY", "h,i32->", p.h, math.min(72, L.aim + 26))
	order("PED::SET_PED_TO_PLAYER_WEAPON_DAMAGE_MODIFIER", "h,f32->", p.h, math.max(1.25, L.hits))
end
-- You going for your gun: the weapon wheel, a gun in your hand that was not there, or aiming. He
-- needs a moment to see it and pull the trigger, so be fast: less of it the harder he is.
local WHEEL = 0xAC4BD4F1 -- INPUT_OPEN_WHEEL_MENU (L1)
local function reaching()
	local aim = S.aiming()
	local ok, l1 = pcall(vise.input.is_key_down, 0xC8) -- from ZoeLife's helper
	local wheel = (ok and l1 == true) or yes("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, WHEEL)
	local armed = yes("WEAPON::IS_PED_ARMED", "h,i32->b", B.me, 4)
	if hit.armed == nil then
		hit.armed = armed
	end
	-- With nothing left to reach for the wheel is only the wheel.
	if wheel and not armed and (hit.state == "cover" or hit.state == "back") then
		if hit.any_gun == nil then
			hit.any_gun = false
			for g in B.GUNS do
				hit.any_gun = hit.any_gun or have_gun(g)
			end
		end
		wheel = hit.any_gun == true
	end
	if hit.reach_t == nil and (aim or wheel or (armed and not hit.armed)) then
		local slow = 1.05 - 0.11 * hit.opp.level + math.random() * 0.35
		hit.reach_t = B.now + (if aim then slow * 0.55 else slow)
		log(string.format("you reach (%s): he shoots in %.2f s", if wheel then "the wheel" elseif aim then "aiming" else "gun in hand", hit.reach_t - B.now))
	elseif not armed then
		hit.armed = false
	end
	-- Shooting first is shooting first.
	return (hit.reach_t ~= nil and B.now >= hit.reach_t) or yes("PED::IS_PED_SHOOTING", "h->b", B.me)
end
local function rob()
	local p = boss()
	local o = hit.opp
	if p == nil or not B.exists(p.h) then
		return close("he is gone")
	end
	local early = hit.state == "walk" or hit.state == "draw"
	if early and B.dead(p.h) then
		return call_off("he died on the way")
	end
	if not early then
		boss_watch()
		if hit.down ~= nil and hit.state ~= "fight" then
			stage("fight", "he went down")
		end
	end
	if hit.state == "fight" then
		return come()
	end
	local d = B.dist(p.h)
	local t = B.now - hit.t
	if hit.state == "walk" then
		if hit.jack and not B.driving then
			hit.jack = false -- you got out: he robs you the plain way
		end
		if (B.driving and (not hit.jack or speed_of(B.me) > 6)) or d > 90 or t > 60 or B.wanted() then
			return call_off(string.format("never got to you (%.0f m away)", d))
		end
		if d < 10 then
			arm(p, false)
		end
		if d < (if hit.jack then 5.2 else 4.5) then
			stage("draw", "he is close")
		elseif B.now - hit.told > 2 then
			hit.told = B.now
			local oks, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", B.me)
			local off = oks and type(speed) == "number" and speed > 1
			order("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", p.h, B.me, -1, if d > 13 or off then 2.0 else 1.2, 2.0)
		end
	elseif hit.state == "draw" then
		if (B.driving and (not hit.jack or speed_of(B.me) > 5)) or d > 15 then
			return call_off("you got away before he pulled it")
		end
		arm(p, true)
		if yes("WEAPON::IS_PED_ARMED", "h,i32->b", p.h, 4) then
			-- From here on he is somebody you know.
			o.fit = B.wearing(p.h) or o.fit
			if not K.has(o) then
				if not K.free() then
					return call_off("too many opps")
				end
				K.add(o)
			end
			hit.came = true
			if S.robbed ~= nil then
				S.robbed()
			end
			stage("hold", "gun out")
			hit.sx, hit.sy = B.x, B.y
			the_ups(p)
			aim_at_you(p)
			if hit.jack then
				hit.car_of_yours = your_car()
				hit.wants = S.can_take ~= nil and S.can_take(hit.car_of_yours)
			end
			if hit.wants then
				B.say_now("GET OUT THE CAR", "Don't reach and don't pull off.", 5)
			else
				B.say_now("RUN YOUR POCKETS", if hit.jack then "Don't reach and don't pull off." else "Don't reach and don't run.", 5)
			end
		elseif t > 7 then
			call_off("he never got a gun")
		end
	elseif hit.state == "hold" then
		if t < 1.2 then
			hit.sx, hit.sy = B.x, B.y
		end
		if hit.jack then
			-- You in your car, his gun in the window.
			if B.driving and (speed_of(B.me) > 4 or B.flat(hit.sx, hit.sy) > 6) then
				all_fight("you pulled off")
			elseif t > 0.8 and reaching() then
				all_fight("you went for your gun")
			elseif hit.wants and B.exists(hit.car_of_yours) and (not B.driving or t > 6) then
				-- You got out, or he gets you out.
				order("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", p.h, hit.car_of_yours, 15000, -1, 2.0, if B.driving then 8 else 1)
				stage("wheel", if B.driving then "he pulls you out" else "you got out, he gets in")
			elseif not hit.wants and not B.driving then
				hit.jack, hit.sx, hit.sy = false, B.x, B.y
			elseif t > 6 then
				take_it(p)
			elseif B.now - hit.told > 3 then
				aim_at_you(p)
			end
		elseif B.driving or B.flat(hit.sx, hit.sy) > 4.5 then
			all_fight("you ran")
		elseif t > 0.8 and reaching() then
			all_fight("you went for your gun")
		elseif t > 5 then
			take_it(p)
		elseif B.now - hit.told > 3 then
			aim_at_you(p)
		end
	elseif hit.state == "wheel" then
		local car = hit.car_of_yours
		if not B.exists(car) then
			return all_fight("the car is gone")
		elseif B.seated(p.h) and not B.driving then
			-- It is his now: jobs goes on with it.
			local h = p.h
			log("he is in your car")
			K.hist(o, "He took your car")
			hit.people = {}
			release(false)
			hit = nil
			S.at, S.seen = nil, 0
			S.quiet = B.now + 240
			B.say_now("HE TOOK YOUR CAR", o.name .. " pulled off in it.", 6)
			if S.took_car ~= nil then
				S.took_car(o, car, h)
			end
		elseif (B.driving and speed_of(B.me) > 4) or reaching() or hurt(p) then
			all_fight("you went for it")
		elseif t > 14 then
			if B.driving then
				take_it(p)
			else
				all_fight("he can not get in")
			end
		end
	elseif hit.state == "cover" then
		if reaching() or (B.limp(p.h) and d < 3) or hurt(p) then
			all_fight("you went for it")
		elseif t > 2.5 then
			stage("back", "he backs off, gun on you")
			local left = 0
			for _, g in o.guns do
				if have_gun(g) then
					left += 1
				end
			end
			log(string.format("after the robbery you still have %d of the %d guns he took", left, #o.guns))
			hit.sx, hit.sy = B.x, B.y
			back_off(p)
		elseif B.now - hit.told > 2 then
			aim_at_you(p)
		end
	elseif hit.state == "back" then
		arm(p, true)
		if reaching() or hurt(p) then
			all_fight("you went for it")
		elseif B.flat(hit.sx, hit.sy) > 3.5 and d < 16 then
			all_fight("you came after him")
		elseif d > 17 or t > 8 then
			stage("run", "he goes, gun in his hand")
			get_away(p)
		elseif B.now - hit.told > 3 then
			back_off(p)
		end
	else
		arm(p, true)
		if B.now - hit.told > 5 then
			get_away(p)
		end
		if hurt(p) or (S.aiming() and d < 70) then
			all_fight("you went after him")
		elseif d < 11 and t > 1 then
			all_fight("you caught up with him")
		elseif d > 130 or t > 120 then
			say("HE GOT AWAY", o.name .. " still got your stuff.", 7)
			close("he got away with it")
		end
	end
end

-- ---- Every look -----------------------------------------------------------------------------
function S.tick()
	if hit == nil then
		return
	end
	if hit.circle ~= nil and hit.state ~= "area" and hit.state ~= "load" and hit.state ~= "people" and hit.state ~= "chill" then
		B.unmark(hit.circle)
		hit.circle = nil
	end
	if hit.state == "area" then
		area()
	elseif hit.state == "load" or hit.state == "car" or hit.state == "people" then
		if hit.kind ~= "slide" and B.inside() then -- (a spot of his may be indoors)
			call_off("you went inside")
		else
			make()
		end
	elseif hit.state == "chill" then
		chill()
	elseif hit.kind == "rob" then
		rob()
	else
		come()
	end
end
function S.unload()
	if hit ~= nil then
		release(true)
		hit = nil
	end
end

return S
