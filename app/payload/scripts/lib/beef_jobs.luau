--!nocheck
-- Beef: what you get into besides sliding. Jobs from Boobie (hit a lick, get a whip), following
-- one of an opp's people to him, somebody pulling off in your car, and cars parked at an opp's
-- spot. One of these at a time, and never together with a scene of beef_scene.
-- A car they took is gone till you take it back. It has a tracker: where it is, till they find
-- the tracker or scrap the car. What is really yours is only touched if J.mine_too says so.
local B = require("beef_base")
local K = require("beef_book")
local S = require("beef_scene")
local D = require("beef_drop")
local R = require("beef_ride")
local call, yes, order, log, say = B.call, B.yes, B.order, B.log, B.say
local J = { at = nil, next = 0.0, aimed = nil, mine_too = false, body = nil, busy = nil, copied = nil }
local POLL = 0.15
local BOOBIE = { -677.0, 1232.0, 6.0 } -- Jack of Hearts, where ZoeLife has him too
local ROAD = 0x00100014
local CALM_ROAD = 786603 -- keeps to the lanes and the lights
local LOOKS = { 0, 0x2, 0x40, 0x42 }
local job, side = nil, nil
local names = {}
for g, v in B.GANGS do
	if not v.solo then
		table.insert(names, g)
	end
end
table.sort(names)

local function step(s, why)
	job.state, job.t = s, B.now
	B.step("job " .. job.kind .. " " .. s .. ": " .. why)
end
local function speed(h)
	local ok, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", h)
	return if ok and type(v) == "number" then v else 0
end
local function my_car()
	local ok, v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", B.me, false)
	return if ok and B.exists(v) then v else nil
end
local function hurt(h)
	return yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, B.me, true, true)
end
local function able(h)
	return h ~= nil and B.exists(h) and not B.dead(h) and not B.cold(h)
end

-- ---- Making a car and its people: one thing a look -------
-- want: { car = { model, x, y, z, hd }, people = { { model, x, y, z, hd, seat } } }
local pb = buffer.create(32)
local function maker(want)
	local m = { want = want, t = B.now, i = 1, look = 0, car = nil, people = {}, ok = nil, models = {} }
	if want.car ~= nil then
		m.models[want.car[1]] = true
	end
	for _, p in want.people do
		m.models[p[1]] = true
	end
	for k in m.models do
		order("STREAMING::REQUEST_MODEL", "u64->", k)
	end
	return m
end
local function unmake(m, far_only)
	for _, h in m.people do
		if B.exists(h) then
			if not far_only or B.dist(h) > 60 then
				B.remove(h)
			else
				B.let_be(h)
			end
		end
	end
	if m.car ~= nil and B.exists(m.car) then
		if my_car() ~= m.car and (not far_only or B.dist(m.car) > 60) then
			B.remove(m.car)
		else
			B.let_be(m.car)
		end
	end
	for k in m.models do
		order("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", k)
	end
end
-- True: all there. False: it did not work. nil: still at it.
local function making(m)
	if m.ok ~= nil then
		return m.ok
	end
	local function no(why)
		log("could not make it: " .. why)
		m.ok = false
		return false
	end
	if not m.loaded then
		for k in m.models do
			if not yes("STREAMING::HAS_MODEL_LOADED", "u64->b", k) then
				return if B.now - m.t > 12 then no("models") else nil
			end
		end
		m.loaded, m.t = true, B.now
	end
	local c = m.want.car
	if c ~= nil and m.car == nil then
		if not m.asked then
			local ok, r = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", c[1], c[2], c[3], c[4] + 0.5, c[5])
			if ok and r == 1 then
				m.asked, m.t = true, B.now
			elseif not ok or B.now - m.t > 8 then
				return no("the car")
			end
			return nil
		end
		m.look += 1
		local ok, v = call("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", c[2], c[3], c[4], 9.0, c[1], LOOKS[m.look % 4 + 1])
		if ok and B.exists(v) and B.model_of(v) == c[1] and v ~= my_car() then
			m.car = v
			order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
			order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", v, true)
			order("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", v, 255, false)
			order("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, false, 0, false)
			m.t = B.now
		elseif B.now - m.t > 8 then
			return no("the car did not show up")
		end
		return nil
	end
	local p = m.want.people[m.i]
	if p == nil then
		m.ok = true
		return true
	end
	if m.p_asked == nil then
		local ok, r = call("VISE::_CREATE_PED", "u64,v3,f32->i32", p[1], p[2], p[3], p[4], p[5])
		if ok and r == 1 then
			m.p_asked = B.now
		elseif not ok or B.now - m.t > 8 then
			return no("him")
		end
		return nil
	end
	if m.h == nil then
		buffer.fill(pb, 0, 0)
		m.look += 1
		local all = m.look % 2 == 0
		if yes("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", p[2], p[3], p[4], 5.0, true, true, pb, false, all, all, all) then
			local h = buffer.readstring(pb, 0, 16)
			if h ~= B.me and B.exists(h) and not B.dead(h) and not B.seated(h) and table.find(m.people, h) == nil and B.model_of(h) == p[1] then
				m.h = h
				order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
				order("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
				order("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, 255, false)
				order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
				order("PED::SET_PED_FLEE_ATTRIBUTES", "h,i32,b->", h, 0, false)
				order("PED::SET_PED_ACCURACY", "h,i32->", h, 26)
				if p[6] == nil then
					order("ENTITY::PLACE_ENTITY_ON_GROUND_PROPERLY", "h,b->b", h, false)
				end
			end
		end
	end
	local ready = m.h ~= nil
	if ready and p[6] ~= nil then
		ready = B.seated(m.h)
		if not ready then
			order("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", m.h, m.car, p[6])
			ready = B.seated(m.h)
		end
	end
	if ready then
		table.insert(m.people, m.h)
		m.h, m.p_asked, m.i, m.t = nil, nil, m.i + 1, B.now
	elseif B.now - m.p_asked > 6 then
		if m.h ~= nil then
			table.insert(m.people, m.h)
		end
		return no("he did not show up")
	end
	return nil
end
local function fight(h)
	if not yes("WEAPON::IS_PED_ARMED", "h,i32->b", h, 4) then
		if not yes("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", h, B.PISTOL, 0, false) then
			order("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", h, B.PISTOL, 1)
		end
		order("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", h, B.PISTOL, true, 0, false, false, 0)
	end
	order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
	if not yes("PED::IS_PED_IN_COMBAT", "h,h->b", h, B.me) then
		order("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", h, B.me, 0, 16, 0, 0)
		order("PED::SET_PED_KEEP_TASK", "h,b->", h, true)
	end
end

-- ---- Places -------
-- Beside the road near a spot, not on it, where you do not see it appear.
local function curb(x, y, z, near_ok)
	for _ = 1, 4 do
		local a, r = math.random() * math.pi * 2, math.random() * 35
		local nx, ny, nz, h = B.road_near(x + math.cos(a) * r, y + math.sin(a) * r, z)
		if nx ~= nil then
			local cx, cy = nx + math.cos(h) * 4.6, ny + math.sin(h) * 4.6
			local d = B.flat(cx, cy)
			if near_ok or (d > 30 and (d > 75 or not B.in_view(cx, cy))) then
				return cx, cy, B.ground(cx, cy, nz) or nz, h
			end
		end
	end
	return nil, 0, 0, 0
end
local function stand(x, y, z, r0, r1)
	for _ = 1, 4 do
		local a, r = math.random() * math.pi * 2, r0 + math.random() * (r1 - r0)
		local px, py, pz = B.walk_near(x + math.cos(a) * r, y + math.sin(a) * r, z)
		if px ~= nil then
			local d = B.flat(px, py)
			if d > 28 and (d > 60 or not B.in_view(px, py)) and (px - x) ^ 2 + (py - y) ^ 2 < (r1 + 15) ^ 2 then
				return px, py, pz
			end
		end
	end
	return nil, 0, 0
end
local function some_spot(gang)
	local l = {}
	for _, s in B.SPOTS[gang] do
		table.insert(l, { s = s, d = B.flat(s[2], s[3]) })
	end
	table.sort(l, function(a, b)
		return a.d < b.d
	end)
	return l[math.random(math.min(3, #l))].s
end

J.kit = { maker = maker, making = making, unmake = unmake, curb = curb, stand = stand }

-- ---- The end of one -------
local function finish(why, keep_next)
	log("job over: " .. why)
	B.unmark(job.circle)
	B.unmark(job.mark)
	B.waypoint_off()
	if job.m ~= nil then
		unmake(job.m, true)
	end
	if job.kind == "follow" then
		S.seen = 0
	end
	job, J.at = nil, nil
	if not keep_next then
		J.next = K.played + 480
	end
end
function J.stop(why)
	if job ~= nil then
		finish(why, true)
	end
end
function J.died()
	if job ~= nil then
		if job.kind == "lick" or job.kind == "whip" then
			say("BOOBIE", "You got hit? Forget it.", 6)
		end
		finish("you died", true)
	end
end
function J.ours(h)
	for _, m in { job and job.m, side and side.m } do
		if m ~= nil and (m.car == h or table.find(m.people, h) ~= nil) then
			return true
		end
	end
	return false
end
local function start(kind)
	job = { kind = kind, state = "area", t = B.now, began = B.now, tries = 0, aim_t = 0.0, spook = 0.0, far_t = 0.0 }
	J.at = job
	return job
end
local function beef_from(gang, model, why, fit, quiet)
	if not K.free() then
		return nil
	end
	local o = K.new(gang, model, why, 1)
	if o ~= nil then
		o.fit = fit
		K.save()
		if not quiet then
			say("NEW OPP", o.name .. " know it was you.", 5)
		end
	end
	return o
end

-- ---- Boobie -------
function J.can()
	if job ~= nil then
		return false, "You already on something."
	elseif S.at ~= nil or (J.busy ~= nil and J.busy()) then
		return false, "Not right now. Look around!"
	elseif J.next > K.played then
		return false, "Nothing yet. Hit me in " .. D.wait(J.next) .. "."
	end
	return true
end
function J.lick()
	local ok, why = J.can()
	if not ok then
		return nil, why
	end
	start("lick")
	job.gang = names[math.random(#names)]
	local s = some_spot(job.gang)
	job.x, job.y, job.z, job.place = s[2], s[3], s[4], s[1]
	job.model = B.GANGS[job.gang].people[math.random(#B.GANGS[job.gang].people)]
	job.circle = B.circle(job.x, job.y, 90.0)
	B.waypoint(job.x, job.y, job.z)
	log(string.format("a lick: %s at %s, %.0f m away", job.gang, job.place, B.flat(job.x, job.y)))
	return true, "Some " .. job.gang .. " dude by " .. job.place .. " is holding a bag. Go get it."
end
function J.whip()
	local ok, why = J.can()
	if not ok then
		return nil, why
	end
	start("whip")
	job.gang = names[math.random(#names)]
	local s = some_spot(job.gang)
	job.x, job.y, job.z, job.place = s[2], s[3], s[4], s[1]
	job.model = B.GANGS[job.gang].people[math.random(#B.GANGS[job.gang].people)]
	job.ride = B.CARS[math.random(#B.CARS)]
	job.circle = B.circle(job.x, job.y, 90.0)
	B.waypoint(job.x, job.y, job.z)
	log(string.format("a whip: %s of %s at %s, %.0f m away", job.ride[2], job.gang, job.place, B.flat(job.x, job.y)))
	return true, "Somebody from " .. job.gang .. " got a " .. job.ride[2] .. " by " .. job.place .. ". Bring it to me."
end
-- One of his people drives to where he is: stay on him, not too close.
function J.follow(o)
	if job ~= nil or S.at ~= nil then
		return nil, "Not right now."
	end
	local from = some_spot(o.gang)
	local to, best = nil, 0
	for i, s in B.SPOTS[o.gang] do
		local d = math.sqrt((s[2] - from[2]) ^ 2 + (s[3] - from[3]) ^ 2)
		-- The nearest of the others that is a real drive.
		if s ~= from and (to == nil or (d > 250 and (d < best or best <= 250))) then
			to, best = i, d
		end
	end
	if to == nil then
		return nil, "Don't nobody know his people."
	end
	start("follow")
	job.opp, job.gang, job.to = o, o.gang, to
	job.x, job.y, job.z, job.place = from[2], from[3], from[4], from[1]
	job.model = B.GANGS[o.gang].people[math.random(#B.GANGS[o.gang].people)]
	job.ride = B.CARS[math.random(#B.CARS)]
	job.circle = B.circle(job.x, job.y, 100.0)
	B.waypoint(job.x, job.y, job.z)
	log(string.format("following: from %s to %s", job.place, B.SPOTS[o.gang][to][1]))
	return true, "His homie in a " .. job.ride[2] .. " by " .. job.place .. ". Bring a car and stay back."
end
-- Somebody takes the car you left standing. Returns why not, for the test page.
local function left_car()
	local ok, v = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
	if not ok or not B.exists(v) or B.driving then
		return nil, "Get in a car, then get out."
	end
	local ok2, d = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1)
	if ok2 and B.exists(d) then
		return nil, "Somebody's in it."
	elseif not J.mine_too and not yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", v) then
		return nil, "That one's really yours. They only take stolen ones."
	elseif B.dist(v) < 14 or B.dist(v) > 80 then
		return nil, "Stand about 20 to 80 meters from your car."
	end
	return v
end
function J.thief(o)
	if job ~= nil or S.at ~= nil then
		return nil, "Not right now."
	end
	local v, why = left_car()
	if v == nil then
		return nil, why
	end
	if not J.takeable(v) then
		return nil, "I can't read how that car is built."
	end
	local x, y, z = B.where(v)
	local px, py, pz = nil, 0, 0
	for _ = 1, 6 do
		local a, r = math.random() * math.pi * 2, 14 + math.random() * 14
		local ax, ay, az = B.walk_near(x + math.cos(a) * r, y + math.sin(a) * r, z)
		if ax ~= nil and B.flat(ax, ay) > 16 and not B.in_view(ax, ay) then
			px, py, pz = ax, ay, az
			break
		end
	end
	if px == nil then
		return nil, "No good spot for him. Move around."
	end
	start("thief")
	job.opp, job.car, job.ride, job.build = o, v, B.model_of(v), R.read(v)
	job.own = not yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", v)
	order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
	job.m = maker({ people = { { o.model, px, py, pz, 0.0 } } })
	step("load", o.name .. " wants your car")
	return true, ""
end

-- He took it with you in it: from here on it goes as with one left standing.
function J.takeable(v)
	if v == nil or not B.exists(v) then
		return false
	end
	-- One you bought only when it can be put back together.
	return yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", v) or (J.mine_too and R.read(v) ~= nil)
end
function J.adopt(o, car, him)
	if job ~= nil then
		finish("somebody took your car", true)
	end
	start("thief")
	job.opp, job.car, job.ride, job.build, job.took = o, car, B.model_of(car), R.read(car), true
	job.own = not yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", car)
	job.m = { people = { him }, models = {}, ok = true }
	order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", car, true, true)
	order("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", car, true, true, false)
	order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", him, car, 28.0, ROAD, false)
	job.rec = R.keep(car)
	step("drive", "he took it from you")
end
-- A test: one just like the car you were in last, next to you. Says in the log what took.
function J.copy()
	if job ~= nil or S.at ~= nil then
		return nil, "Not right now."
	end
	local ok, v = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
	if not ok or not B.exists(v) or B.dist(v) > 60 then
		return nil, "Get in your car first, then get out."
	end
	local list = R.read(v) or {}
	local nx, ny, nz, h = B.road_near(B.x + 8, B.y + 8, B.z)
	if nx == nil then
		return nil, "No road here. Go by a road."
	end
	start("copy")
	job.rec = R.keep(v)
	if job.rec == nil then
		finish("not kept", true)
		return nil, "The game won't save that car's look."
	end
	job.build, job.yours = list, yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", v) == false
	job.m = maker({ car = { B.model_of(v), nx, ny, nz, h }, people = {} })
	step("load", #list .. " parts read, " .. (if job.yours then "yours" else "stolen"))
	local s = {}
	for _, p in list do
		table.insert(s, string.format("%08X", p))
	end
	log("parts: " .. table.concat(s, " "))
	return true, ""
end

-- Where your car is, by its tracker: go and take it. His people may be around it.
function J.track(o)
	if job ~= nil or S.at ~= nil then
		return nil, "Not right now."
	elseif o.whip == nil or not o.tracker then
		return nil, "No signal."
	end
	start("track")
	job.opp, job.gang = o, o.gang
	local s = B.SPOTS[o.gang][o.whip_spot]
	job.x, job.y, job.z, job.place = s[2], s[3], s[4], s[1]
	job.circle = B.circle(job.x, job.y, 60.0)
	B.waypoint(job.x, job.y, job.z)
	log("the tracker: " .. job.place)
	return true, "Tracker says " .. job.place .. ". Follow your GPS."
end
-- The game should know it as yours, not as one you stole.
local function mark_own(car, own)
	if own then
		order("VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER", "h,b->", car, true)
		order("VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", car, false)
	end
end
-- The game may have put one you bought back by itself (at your garage, say): then it is not his.
local sat = nil
local function came_back()
	local car = if B.driving then my_car() else nil
	if car == sat then
		return
	end
	sat = car
	if car == nil or J.ours(car) or yes("VEHICLE::IS_VEHICLE_STOLEN", "h->b", car) then
		return
	end
	for _, o in K.opps do
		if o.whip ~= nil and o.own and o.build ~= nil and B.model_of(car) == o.whip and R.same(car, o.build) >= #o.build * 0.9 then
			log("the game gave you that car back")
			o.whip, o.tracker, o.own, o.build = nil, false, nil, nil
			K.hist(o, "Your car made it home")
			K.save()
			say("YOUR CAR'S BACK", "Somebody brought it home.", 6)
			if job ~= nil and job.kind == "track" and job.opp == o then
				finish("it is back already", true)
			end
			return
		end
	end
end
-- Now and then they find the tracker, move the car, or take it apart.
local whips_at = 0.0
local function whips()
	if B.now < whips_at then
		return
	end
	whips_at = B.now + 5
	local used = {}
	if job ~= nil and job.rec ~= nil then
		used[job.rec] = true
	end
	for _, o in K.opps do
		if o.whip ~= nil and o.rec ~= nil then
			used[o.rec] = true
		end
	end
	R.sweep(used)
	for _, o in K.opps do
		if o.whip ~= nil and K.played >= (o.whip_t or 0) and not (job ~= nil and job.opp == o) and side == nil then
			o.whip_t = K.played + 1200 + math.random() * 1200
			local r = math.random()
			if r < 0.1 then
				o.whip, o.tracker = nil, false
				K.hist(o, "He scrapped your whip")
				say("YOUR WHIP IS GONE", o.name .. " had it scrapped.", 8)
			elseif r < 0.28 and o.tracker then
				o.tracker = false
				K.hist(o, "He found your tracker")
				say("TRACKER'S DEAD", "Find " .. o.name .. " to get your whip.", 7)
			elseif r < 0.55 then
				o.whip_spot = S.pick_spot(o)
			end
			K.save()
		end
	end
end

-- ---- Cars at his spot while you slide -------
-- Yours if he has it; his own sometimes.
function J.park(o, x, y, z)
	if side ~= nil then
		return
	end
	if o.whip == nil and math.random() > 0.5 then
		return
	end
	local cx, cy, cz, h = curb(x, y, z, false)
	if cx == nil then
		return log("no place for a car there")
	end
	side = { opp = o, yours = o.whip ~= nil, build = o.whip ~= nil and o.build or nil, rec = o.whip ~= nil and o.rec or nil, m = maker({ car = { o.whip or B.CARS[o.car][1], cx, cy, cz, h }, people = {} }), t = B.now }
end
local function side_tick()
	local o = side.opp
	local ok = making(side.m)
	if ok == false or (S.at == nil and (side.m.car == nil or B.dist(side.m.car) > 150)) or not K.has(o) and side.m.car == nil then
		unmake(side.m, true)
		side = nil
		return
	elseif ok == nil then
		return
	end
	if not side.told then
		side.told = true
		R.dress(side.m.car, side.rec, side.build)
		mark_own(side.m.car, side.yours and side.opp.own)
		log((if side.yours then "your car is there" else "his car is there") .. string.format(", %.0f m away", B.dist(side.m.car)))
		if side.yours then
			side.mark = B.mark(B.where(side.m.car))
			say("YOUR WHIP", "It's parked right there. Go get it.", 6)
		end
	end
	if not B.exists(side.m.car) then
		B.unmark(side.mark)
		side = nil
		return
	end
	if B.driving and my_car() == side.m.car then
		B.unmark(side.mark)
		B.let_be(side.m.car)
		if side.yours then
			o.whip, o.tracker = nil, false
			K.hist(o, "You took your whip back")
			say("GOT YOUR WHIP BACK", "Now get out of there.", 6)
		else
			K.hist(o, "You took his whip")
			say("YOU TOOK HIS WHIP", "Boobie would pay for that.", 6)
			J.sell = { car = side.m.car, opp = o, name = B.CARS[o.car][2] }
		end
		K.save()
		log("you took the car")
		side = nil
	end
end
-- His car, to Boobie.
function J.can_sell()
	local c = J.sell
	return job == nil and c ~= nil and B.exists(c.car) and B.driving and my_car() == c.car
end
function J.sell_it()
	local c = J.sell
	J.sell = nil
	start("whip")
	job.gang, job.ride, job.sold = c.opp.gang, { "", c.name }, true
	job.m = { car = c.car, people = {}, models = {}, ok = true }
	order("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", c.car, true, true)
	B.waypoint(BOOBIE[1], BOOBIE[2], BOOBIE[3])
	step("drive", "his car, to Boobie")
	return true, "Yeah I want that. Bring it to Jack of Hearts."
end

-- ---- Every look -------
local function read_fit(h)
	if job.fit == nil and B.now - job.t > 1 then
		local fit = B.wearing(h)
		if fit ~= nil or B.now - job.t > 10 then
			job.fit = fit or ""
			return fit
		end
	end
	return nil
end
local function idle(h, x, y, z)
	order("TASK::TASK_WANDER_IN_AREA", "h,v3,f32,f32,f32,b->", h, x, y, z, 7.0, 1.0, 9.0, false)
	order("PED::SET_PED_KEEP_TASK", "h,b->", h, true)
end
local function to_boobie(why)
	B.unmark(job.circle)
	B.unmark(job.mark)
	job.circle, job.mark = nil, nil
	B.waypoint(BOOBIE[1], BOOBIE[2], BOOBIE[3])
	step("drive", why)
end
local function pay(n, words)
	B.money(B.WALLET, n)
	say("BOOBIE", words .. " " .. B.dollars(n) .. ".", 7)
	log("paid $" .. n)
end
local function lick()
	if job.state == "area" then
		if B.flat(job.x, job.y) < 100 then
			local px, py, pz = stand(job.x, job.y, job.z, 5, 40)
			job.tries += 1
			if px == nil then
				if job.tries > 150 then
					say("BOOBIE", "He moved. I'll hit you back.", 6)
					finish("no spot")
				end
				return
			end
			local l = { { job.model, px, py, pz, 0.0 } }
			if math.random() < 0.4 then
				table.insert(l, { job.model, px + 1.8, py, pz, 1.0 })
			end
			job.px, job.py, job.pz = px, py, pz
			job.m = maker({ people = l })
			step("load", #l .. " of them")
		end
		return
	elseif job.state == "load" then
		local ok = making(job.m)
		if ok == false then
			say("BOOBIE", "He moved. I'll hit you back.", 6)
			finish("not made")
		elseif ok then
			for _, h in job.m.people do
				idle(h, job.px, job.py, job.pz)
			end
			step("chill", string.format("he is there, %.0f m away", B.dist(job.m.people[1])))
		end
		return
	end
	local him = job.m.people[1]
	if job.state == "drive" then
		if B.flat(BOOBIE[1], BOOBIE[2]) < 40 then
			pay(math.random(12, 36) * 50, "That's it right there. Here's")
			finish("paid")
		elseif B.now - job.t > 1800 then
			say("BOOBIE", "You taking too long. Keep it.", 6)
			finish("too slow")
		end
		return
	end
	if not B.exists(him) then
		say("BOOBIE", "He got away? Come on man.", 6)
		return finish("he is gone")
	end
	local d = B.dist(him)
	local down = B.dead(him) or B.cold(him)
	-- The bag: his hands are up long enough, or he is down and you are over him.
	local function take(how)
		local gang, model, fit, dead = job.gang, job.model, B.wearing(him), B.dead(him)
		for _, h in job.m.people do
			if able(h) and not job.fighting then
				order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
				order("TASK::TASK_FLEE_PED", "h,h,i32,u64->", h, B.me, 0, B.NO64)
			end
		end
		to_boobie(how)
		if dead and J.body ~= nil then
			J.body(gang, 1, "a lick")
		end
		local o = nil
		if math.random() < (if dead then 0.5 else 0.85) then
			o = beef_from(gang, if dead then nil else model, if dead then "You killed his homie on a lick" else "You hit him for his bag", if dead then nil else fit, true)
		end
		say("GOT THE BAG", if o ~= nil then "Take it to Boobie. " .. o.name .. " know it was you." else "Take it to Boobie at Jack of Hearts.", 6)
	end
	if down then
		if d < 2.6 and not B.driving then
			return take("off his body")
		end
	elseif job.state == "up" then
		if B.now - job.t > 4 then
			return take("he gave it up")
		end
		return
	end
	local fit = read_fit(him)
	if fit ~= nil then
		say("BOOBIE", B.few("He got on", fit), 6)
	end
	if job.mark == nil and B.now - job.t > 45 and job.state == "chill" then
		job.mark = B.mark(B.where(him))
	elseif job.mark ~= nil then
		order("MAP::SET_BLIP_COORDS", "i32,v3->", job.mark, B.where(him))
	end
	if not job.fighting then
		for _, h in job.m.people do
			if hurt(h) or B.dead(h) then
				job.fighting = true
			end
		end
		-- Your gun on him, or near enough: the game does not always say who is under the dot.
		local h = if J.aimed ~= nil then J.aimed() else nil
		local on_him = h == him and d < 14
		if not on_him and d < 9 and S.aiming() and (h == nil or table.find(job.m.people, h) ~= nil) then
			local hx, hy = B.where(him)
			on_him = hx ~= nil and B.in_view(hx, hy, 0.94)
		end
		on_him = on_him and not B.driving and not down and yes("WEAPON::IS_PED_ARMED", "h,i32->b", B.me, 4)
		if on_him and job.aim_t == 0 then
			log(string.format("your gun is on him, %.0f m", d))
			-- He sees it and turns to you.
			order("TASK::CLEAR_PED_TASKS", "h,b,b->", him, true, false)
			order("TASK::TASK_TURN_PED_TO_FACE_ENTITY", "h,h,i32,f32,f32,f32->", him, B.me, 3000, 0, 0, 0)
		end
		if not down and d < 60 and not job.fighting and yes("PED::IS_PED_SHOOTING", "h->b", B.me) then
			-- Shots: he is not standing there for it.
			job.fighting = true
			log("you shoot: he goes for his gun")
		elseif on_him then
			job.aim_t += POLL
			if job.aim_t > 1.0 then
				if math.random() < 0.68 and #job.m.people == 1 or math.random() < 0.4 then
					step("up", "hands up")
					order("TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", him, 9000, B.me, -1, 0)
					return
				end
				job.fighting = true
				say("HE AIN'T HAVING IT", "He's going for his gun!", 4)
			end
		else
			job.aim_t = math.max(0, job.aim_t - POLL / 2)
		end
	end
	if job.fighting then
		local up = 0
		for _, h in job.m.people do
			if able(h) then
				up += 1
				if B.now - (job.told or -100) > 3 then
					fight(h)
				end
			end
		end
		if B.now - (job.told or -100) > 3 then
			job.told = B.now
		end
		if up > 0 and d > 190 then
			say("BOOBIE", "He got away? Come on man.", 6)
			return finish("too far")
		end
	end
	if d > 300 or B.now - job.t > 900 then
		say("BOOBIE", "Forget it, he left.", 6)
		finish("too long")
	end
end
local function whip()
	if job.state == "area" then
		if B.flat(job.x, job.y) < 110 then
			job.tries += 1
			local cx, cy, cz, h = curb(job.x, job.y, job.z, false)
			local px, py, pz = nil, 0, 0
			if cx ~= nil then
				px, py, pz = stand(cx, cy, cz, 7, 16)
			end
			if px == nil then
				if job.tries > 150 then
					say("BOOBIE", "Car's gone. I'll hit you back.", 6)
					finish("no spot")
				end
				return
			end
			job.px, job.py, job.pz = px, py, pz
			job.m = maker({ car = { job.ride[1], cx, cy, cz, h }, people = { { job.model, px, py, pz, 0.0 } } })
			step("load", "the car and him")
		end
		return
	elseif job.state == "load" then
		local ok = making(job.m)
		if ok == false then
			say("BOOBIE", "Car's gone. I'll hit you back.", 6)
			finish("not made")
		elseif ok then
			idle(job.m.people[1], job.px, job.py, job.pz)
			job.mark = B.mark(B.where(job.m.car))
			step("chill", string.format("the car is there, %.0f m away", B.dist(job.m.car)))
		end
		return
	end
	local car, him = job.m.car, job.m.people[1]
	if not B.exists(car) or not yes("VEHICLE::IS_VEHICLE_DRIVEABLE", "h,b,b->b", car, false, false) then
		say("BOOBIE", "You wrecked it? Man...", 6)
		return finish("the car is gone")
	end
	local mine = B.driving and my_car() == car
	if him ~= nil and able(him) and (job.fighting or hurt(him) or (mine and B.dist(him) < 45)) then
		if not job.fighting then
			job.fighting = true
			if mine then
				say("HE SEEN YOU", "Go go go!", 4)
			end
		end
		if B.now - (job.told or -100) > 3 and B.dist(him) < 150 then
			job.told = B.now
			fight(him)
		end
	end
	if job.state == "chill" then
		if mine then
			local fit = if him ~= nil and B.exists(him) then B.wearing(him) else nil
			job.owner = { model = job.model, fit = fit, dead = him ~= nil and B.dead(him) }
			to_boobie("you are in it")
			say("GOT THE WHIP", "Take it to Boobie. Don't wreck it.", 7)
		elseif B.flat(job.x, job.y) > 350 or B.now - job.t > 900 then
			say("BOOBIE", "Forget it, he moved the car.", 6)
			finish("too long")
		end
		return
	end
	-- On the way.
	local there = B.flat(BOOBIE[1], BOOBIE[2])
	if mine and there < 45 and speed(car) < 4 and not job.said then
		job.said = true
		say("BOOBIE", "That's her. Hop out and leave it.", 6)
	end
	if not mine and not B.driving and there < 60 and B.dist(car) < 40 then
		local ok, hp = call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", car)
		local f = if ok and type(hp) == "number" then math.clamp(hp / 1000, 0.35, 1) else 1
		order("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", car, 2)
		pay(math.floor(math.random(18, 50) * 50 * f / 10) * 10, if f > 0.85 then "Clean. Here's" else "You banged it up. Here's")
		local w = job.owner
		local gang = job.gang
		finish("paid")
		if w ~= nil and math.random() < (if w.dead then 0.5 else 0.85) then
			beef_from(gang, if w.dead then nil else w.model, if w.dead then "You killed his homie for a car" else "You stole his whip", if w.dead then nil else w.fit)
		end
		return
	end
	if not mine and B.dist(car) > 150 then
		job.far_t += POLL
		if job.far_t > 30 then
			say("BOOBIE", "You left the car? Forget it.", 6)
			return finish("left the car")
		end
	else
		job.far_t = 0
	end
	if B.now - job.t > 1800 then
		say("BOOBIE", "You taking too long. Forget it.", 6)
		finish("too slow")
	end
end
local function follow()
	local o = job.opp
	if not K.has(o) then
		return finish("no opp no more", true)
	end
	if job.state == "area" then
		if B.flat(job.x, job.y) < 150 then
			job.tries += 1
			local cx, cy, cz, h = curb(job.x, job.y, job.z, false)
			if cx == nil then
				if job.tries > 150 then
					say("HE'S GONE", "His homie already pulled off.", 5)
					finish("no spot", true)
				end
				return
			end
			job.m = maker({ car = { job.ride[1], cx, cy, cz, h }, people = { { job.model, cx + 3, cy, cz, h, -1 } } })
			step("load", "his homie and the car")
		end
		return
	elseif job.state == "load" then
		local ok = making(job.m)
		if ok == false then
			say("HE'S GONE", "His homie already pulled off.", 5)
			finish("not made", true)
		elseif ok then
			job.mark = B.mark(B.where(job.m.car))
			job.hx, job.hy = B.where(job.m.car)
			step("wait", string.format("he is there, %.0f m away", B.dist(job.m.car)))
		end
		return
	end
	local car, him = job.m.car, job.m.people[1]
	local c = B.SPOTS[o.gang][job.to]
	if not B.exists(car) or not able(him) or not B.seated(him) then
		say("THAT'S DEAD", "He ain't going nowhere now.", 5)
		return finish("he is out of the car", true)
	end
	local d = B.dist(car)
	local x, y, z = B.where(car)
	if job.mark ~= nil then
		order("MAP::SET_BLIP_COORDS", "i32,v3->", job.mark, x, y, z)
	end
	if job.state == "wait" then
		if d < 100 and B.now - job.t > 5 then
			B.unmark(job.circle)
			job.circle = nil
			B.waypoint_off()
			order("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", car, true, true, false)
			step("tail", "he pulls off")
			job.told, job.moved_t = -100, B.now
			say("HE'S MOVING", "Stay on him, not too close.", 6)
		elseif B.now - job.t > 600 then
			finish("you never came", true)
		end
		return
	end
	if B.now - job.told > 12 then
		job.told = B.now
		order("TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->", him, car, c[2], c[3], c[4], 15.0, 0, B.NO64, CALM_ROAD, 12.0, -1.0)
		order("PED::SET_PED_KEEP_TASK", "h,b->", him, true)
	end
	if job.mark ~= nil and B.now - job.t > 20 then
		B.unmark(job.mark)
		job.mark = nil
	end
	if (x - job.hx) ^ 2 + (y - job.hy) ^ 2 > 25 then
		job.hx, job.hy, job.moved_t = x, y, B.now
	end
	local left = math.sqrt((x - c[2]) ^ 2 + (y - c[3]) ^ 2)
	if left < 60 or (left < 200 and B.now - job.moved_t > 12) then
		o.drop = { spot = job.to, r = 70.0, there = true, till = K.played + 1200 }
		K.hist(o, "You followed his homie")
		K.save()
		say("THAT'S THE SPOT", "Slide on " .. o.name .. " from his ID.", 8)
		return finish("he led you there", true)
	end
	-- Does he see you behind him?
	if hurt(car) or hurt(him) or (S.aiming() and d < 60) then
		job.spook = 1
	elseif d < 14 then
		job.spook = math.min(1, job.spook + POLL / 8)
	elseif d < 24 then
		job.spook = math.min(1, job.spook + POLL / 30)
	else
		job.spook = math.max(0, job.spook - POLL / 10)
	end
	S.seen = job.spook
	if job.spook >= 1 then
		order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", him, car, 32.0, ROAD, false)
		say("HE PEEPED YOU", "He's gonna tell " .. o.name .. ".", 6)
		K.hist(o, "You got caught following")
		K.save()
		if math.random() < 0.4 and K.can_slide_on_you(o) then
			S.chase = { o = o, at = B.now + 25 + math.random() * 30 }
		end
		return finish("he saw you", true)
	end
	job.far_t = if d > 230 then job.far_t + POLL else 0
	if job.far_t > 8 or B.now - job.moved_t > 45 then
		say("YOU LOST HIM", "Try something else.", 5)
		finish("lost", true)
	end
end
local function thief()
	local o, car = job.opp, job.car
	local function gone(why)
		if K.has(o) then
			K.save()
		end
		B.let_be(car)
		finish(why, true)
	end
	local function got_away()
		o.whip, o.whip_spot, o.tracker, o.whip_t = job.ride, S.pick_spot(o), true, K.played + 1500
		o.build, o.own, o.rec = job.build, job.own, job.rec
		if job.own then
			-- Kept apart too, whatever happens to him or to the car.
			local l = vise.storage.get("my_cars")
			l = if type(l) == "table" then l else {}
			table.insert(l, 1, { model = job.ride, build = job.build, at = vise.time.now() })
			while #l > 12 do
				table.remove(l)
			end
			pcall(vise.storage.set, "my_cars", l)
			log("one you bought: " .. #(job.build or {}) .. " parts kept")
		end
		K.hist(o, if job.hit then "He stole your whip. Wounded him" else "He stole your whip")
		K.save()
		say("HE'S GONE", "Tracker's on. Check " .. o.name .. "'s ID.", 7)
		job.m.car = car -- goes with him
		finish("he got away with it", true)
	end
	if not B.exists(car) then
		return if job.took and K.has(o) then got_away() else finish("the car is gone", true)
	end
	if job.state == "load" then
		local ok = making(job.m)
		if ok == false or B.driving then
			return gone("not made")
		elseif ok then
			job.rec = R.keep(car)
			order("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", job.m.people[1], car, 20000, -1, 2.0, 1)
			step("walk", "he goes for it")
		end
		return
	end
	local him = job.m.people[1]
	-- Hit is not stopped: while he sits in it alive, or it still rolls, he is getting away.
	local there = B.exists(him)
	local rolling = there and B.seated(him) and (speed(car) > 2 or not B.dead(him))
	if job.took and not there and B.dist(car) > 60 then
		return got_away()
	elseif not able(him) and job.took and there and B.now - job.t < 420 and (rolling or (job.still or 0) < 1.5) then
		if not job.hit then
			job.hit = true
			log(string.format("he is hit in the car: dead %s, cold %s, %.0f m/s", tostring(B.dead(him)), tostring(B.cold(him)), speed(car)))
		end
		job.still = if rolling then 0 else (job.still or 0) + POLL
		if not rolling or B.dead(him) then
			return
		end
	elseif not able(him) then
		if K.has(o) and job.took then
			K.dropped(o, B.dead(him), 0, true)
			if J.body ~= nil then
				J.body(o.gang, if B.dead(him) then 2 else 1, "the thief")
			end
		end
		if job.took then
			say("GOT HIM", "Go get your car.", 5)
		end
		return gone("he is down")
	end
	if job.state == "walk" then
		if B.seated(him) then
			job.took = true
			if not K.has(o) then
				if not K.free() then
					return gone("no room")
				end
				K.add(o)
			end
			o.fit = B.wearing(him) or o.fit
			order("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", car, true, true, false)
			order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", him, car, 26.0, ROAD, false)
			step("drive", "he is in it")
			B.say_now("YO, YOUR CAR!", o.name .. " just pulled off in it!", 6)
		elseif hurt(him) then
			job.took = true
			if not K.has(o) and K.free() then
				K.add(o)
			end
			fight(him)
			B.say_now("CAR THIEF", o.name .. " was going for your car!", 5)
			return gone("you stopped him")
		elseif B.driving or B.now - job.t > 40 then
			return gone("he never got in")
		end
		return
	end
	local d = B.dist(car)
	if not B.seated(him) then
		say("GOT IT BACK", "He's out of your car.", 5)
		fight(him)
		return gone("he is out of it")
	elseif B.now - (job.told or job.t) > 12 then
		job.told = B.now
		order("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", him, car, 30.0, ROAD, false)
	end
	if d > 230 then
		got_away()
	elseif B.now - job.t > 420 then
		gone("long enough")
	end
end
local function track()
	local o = job.opp
	if job.state == "area" then
		if B.flat(job.x, job.y) < 110 then
			job.tries += 1
			local cx, cy, cz, h = curb(job.x, job.y, job.z, false)
			if cx == nil then
				if job.tries > 150 then
					finish("no spot", true)
				end
				return
			end
			local l = {}
			for _ = 1, math.random(0, math.min(2, 1 + o.level // 2)) do
				local px, py, pz = stand(cx, cy, cz, 6, 14)
				if px ~= nil then
					table.insert(l, { K.crew_look(o), px, py, pz, 0.0 })
				end
			end
			job.px, job.py, job.pz = cx, cy, cz
			job.m = maker({ car = { o.whip, cx, cy, cz, h }, people = l })
			step("load", "your car, " .. #l .. " with it")
		end
		return
	elseif job.state == "load" then
		local ok = making(job.m)
		if ok == false then
			finish("not made", true)
		elseif ok then
			for _, h in job.m.people do
				idle(h, job.px, job.py, job.pz)
			end
			log(if R.dress(job.m.car, o.rec, o.build) then "it looks as it did" else "it has the parts I know of")
			mark_own(job.m.car, o.own)
			job.mark = B.mark(B.where(job.m.car))
			step("chill", string.format("it is there, %.0f m away", B.dist(job.m.car)))
			say("THERE IT GO", if #job.m.people > 0 then "They watching it. Be careful." else "Nobody's with it. Grab it.", 5)
		end
		return
	end
	local car = job.m.car
	if not B.exists(car) or not yes("VEHICLE::IS_VEHICLE_DRIVEABLE", "h,b,b->b", car, false, false) then
		o.whip, o.tracker = nil, false
		K.hist(o, "Your whip got wrecked")
		K.save()
		say("YOUR WHIP IS GONE", "It's wrecked. That's that.", 6)
		return finish("wrecked", true)
	end
	local mine = B.driving and my_car() == car
	for _, h in job.m.people do
		if able(h) and (job.fighting or hurt(h) or B.dist(h) < 5 or (mine and B.dist(h) < 40)) then
			job.fighting = true
			if B.now - (job.told or -100) > 3 then
				fight(h)
			end
		elseif B.exists(h) and B.dead(h) then
			job.fighting = true
		end
	end
	if B.now - (job.told or -100) > 3 then
		job.told = B.now
	end
	if mine and B.flat(job.px, job.py) > 70 then
		o.whip, o.tracker = nil, false
		K.hist(o, "You took your whip back")
		K.save()
		say("GOT YOUR WHIP BACK", "Don't leave it lying around.", 6)
		return finish("you have it", true)
	elseif not mine and (B.dist(car) > 300 or B.now - job.t > 900) then
		finish("you left it", true)
	end
end
local function copy()
	if job.state == "load" then
		local ok = making(job.m)
		if ok == false then
			say("TEST", "The copy didn't show up.", 5)
			return finish("not made", true)
		elseif ok and job.ready == nil then
			job.ready = B.now
		elseif ok and B.now - job.ready > 0.6 then
			job.look = R.look(job.m.car, job.rec)
			step("look", if job.look then "the look is on" else "the look did not go on")
		end
	elseif B.now - job.t > 2 then
		local n = R.same(job.m.car, job.build)
		say("COPY OF YOUR CAR", if job.look then "It's made. Is it the same?" else "It didn't take.", 6)
		if J.copied ~= nil then
			J.copied(n, #job.build, job.yours, job.look)
		end
		B.let_be(job.m.car)
		job.m = nil
		finish(string.format("copy: look %s, %d of %d", tostring(job.look), n, #job.build), true)
	end
end
local STEPS = { copy = copy, lick = lick, whip = whip, follow = follow, thief = thief, track = track }
function J.tick()
	whips()
	came_back()
	if side ~= nil then
		side_tick()
	end
	if job ~= nil then
		STEPS[job.kind]()
	end
end
function J.unload()
	if job ~= nil then
		finish("unloaded", true)
	end
	if side ~= nil then
		B.unmark(side.mark)
		unmake(side.m, false)
		side = nil
	end
end

return J
