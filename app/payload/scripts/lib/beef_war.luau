--!nocheck
-- Beef: you and the gangs themselves. Every body counts: from cool to tension to war. In a war
-- they come more often and deeper (two cars, four people), and the ones on the street go for you
-- on sight. It ends when enough of them are gone, or when they got you enough times; then it
-- marinates. Several gangs can be at war with you, but only one of them comes at a time.
local B = require("beef_base")
local K = require("beef_book")
local S = require("beef_scene")
local J = require("beef_jobs")
local call, yes, order, log, say = B.call, B.yes, B.order, B.log, B.say
local W = { on = true, gangs = {}, at = nil, next = 0.0 }
local POLL = 0.15
local ROAD = 0x00100014
local TENSE, WAR = 3, 8 -- how bad it has to be
local NAMES = {}
for g, v in B.GANGS do
	if not v.solo then
		table.insert(NAMES, g)
	end
end
table.sort(NAMES)
W.names = NAMES

local function num(v, other)
	return if type(v) == "number" and v == v then v else other
end
local function fresh()
	-- heat: how mad they are. state: cool, tension, war or done (it marinates). need: bodies till they
	-- are finished. got: this war. lost: how often they dropped you in it. offer: what they pay.
	return { heat = 0.0, state = "cool", got = 0, need = 0, lost = 0, all = 0, till = 0, offer = 0, raised = false, asked = 0, won = nil }
end
for _, g in NAMES do
	W.gangs[g] = fresh()
end
function W.save()
	local ok, err = pcall(vise.storage.set, "gangs", { v = 1, next = W.next, gangs = W.gangs })
	if not ok then
		log("could not save the gangs: " .. tostring(err))
	end
end
local STATES = { cool = true, tension = true, war = true, done = true }
function W.load()
	local kept = vise.storage.get("gangs")
	if type(kept) ~= "table" or type(kept.gangs) ~= "table" then
		return
	end
	W.next = num(kept.next, 0)
	for _, g in NAMES do
		local k = kept.gangs[g]
		if type(k) == "table" then
			local n = W.gangs[g]
			for _, f in { "heat", "got", "need", "lost", "all", "till", "offer", "asked" } do
				n[f] = num(k[f], 0)
			end
			n.state = if STATES[k.state] then k.state else "cool"
			n.raised = k.raised == true
			n.won = if type(k.won) == "boolean" then k.won else nil
		end
	end
end
local function set_state(g, s, why)
	local n = W.gangs[g]
	if n.state ~= s then
		n.state = s
		B.step(string.format("gang %s: %s (%s)", g, s, why))
	end
	W.save()
end
function W.start_war(g, why)
	local n = W.gangs[g]
	if n.state == "war" or not W.on then
		return
	end
	n.got, n.lost, n.need, n.offer, n.raised, n.won = 0, 0, 12 + math.random(0, 8), 0, false, nil
	n.heat = math.max(n.heat, WAR)
	set_state(g, "war", why)
	W.next = math.max(W.next, K.played + 180 + math.random() * 420)
	say("IT'S WAR", g .. " wants you dead.", 6)
end
-- The ones who lost are out of it for a while.
local function finish(g, won)
	local n = W.gangs[g]
	n.won, n.heat, n.offer = won, 0, 0
	n.till = K.played + (2 + math.random() * 2) * 3600
	if won then
		n.all += 1
	end
	for _, o in K.opps do
		if o.gang == g then
			o.rest = math.max(o.rest, n.till)
			K.hist(o, if won then "His gang lost the war" else "His gang won the war")
		end
	end
	K.save()
	set_state(g, "done", if won then "you won" else "they won")
	if won then
		say("YOU WON THE WAR", g .. " is done for now.", 7)
	else
		say("THEY WON THIS ONE", g .. " backs off. For now.", 7)
	end
end
-- One of theirs went down. How bad: an opp counts double.
function W.body(g, n, why)
	local w = W.gangs[g]
	if w == nil or not W.on or n <= 0 then
		return
	end
	if w.state == "war" then
		w.got += n
		log(string.format("war with %s: %d of %d (%s)", g, w.got, w.need, why))
		if w.got >= w.need then
			return finish(g, true)
		end
		return W.save()
	end
	if w.state == "done" then
		-- You start again with somebody who was finished.
		w.heat += n * 0.5
	else
		w.heat += n
	end
	log(string.format("%s: heat %.1f (%s)", g, w.heat, why))
	if w.heat >= WAR then
		return W.start_war(g, "too many bodies")
	elseif w.heat >= TENSE and w.state == "cool" then
		set_state(g, "tension", why)
		say("TENSION", g .. " is tired of you.", 5)
	end
	-- Enough to make them think about money.
	if w.state == "tension" and w.offer == 0 and w.asked <= K.played and w.heat >= TENSE + 2 and math.random() < 0.45 then
		w.offer, w.raised = math.random(8, 24) * 250, false
		say("MONEY TALK", g .. " wants to pay you. Check the app.", 7)
	end
	W.save()
end
-- They dropped you.
function W.you_died(g)
	local w = W.gangs[g]
	if w ~= nil and w.state == "war" then
		w.lost += 1
		log(string.format("%s got you: %d of 3", g, w.lost))
		if w.lost >= 3 then
			finish(g, false)
		else
			W.save()
		end
	end
end
function W.take_offer(g)
	local w = W.gangs[g]
	if w.offer <= 0 then
		return "They took it off the table."
	end
	B.money(B.WALLET, w.offer)
	local got = w.offer
	w.offer, w.heat, w.asked = 0, 0, K.played + 5400
	for _, o in K.opps do
		if o.gang == g then
			o.rest = math.max(o.rest, K.played + 5400)
			K.hist(o, "His gang paid you")
		end
	end
	K.save()
	set_state(g, "cool", "they paid")
	return "They paid " .. B.dollars(got) .. ". It's cool."
end
function W.turn_down(g)
	local w = W.gangs[g]
	if w.offer <= 0 then
		return "They took it off the table."
	end
	if not w.raised then
		local r = math.random()
		if r < 0.45 then
			w.offer, w.raised = math.floor(w.offer * (1.4 + math.random() * 0.6) / 50) * 50, true
			W.save()
			return "They went up to " .. B.dollars(w.offer) .. "."
		elseif r < 0.55 then
			w.offer, w.heat, w.asked = 0, TENSE - 1, K.played + 5400
			set_state(g, "cool", "they let it die down")
			return "They let it die down."
		end
	end
	w.offer = 0
	W.start_war(g, "you turned the money down")
	return "Then it's war."
end
-- You pay for peace.
function W.price(g)
	local w = W.gangs[g]
	return math.floor((if w.state == "war" then 9000 + 600 * w.got else 1500 + 700 * w.heat) / 50) * 50
end
function W.squash(g)
	local w, pay = W.gangs[g], W.price(g)
	if B.money(B.WALLET, 0) + math.max(0, B.money(B.BANK, 0)) < pay then
		return "You ain't got it."
	elseif w.asked > K.played then
		return "They ain't trying to hear it right now."
	elseif math.random() > (if w.state == "war" then 0.4 else 0.65) then
		w.asked = K.played + 2400
		W.save()
		return "They said keep your money."
	end
	local got = B.take(B.WALLET, pay)
	got += B.take(B.BANK, pay - got)
	if got < pay then
		B.money(B.WALLET, got)
		return "You ain't got it."
	end
	w.heat, w.offer, w.asked = 0, 0, K.played + 3600
	set_state(g, "cool", "you paid")
	return "They took it. It's squashed."
end
-- Nobody of a finished gang comes for you.
function W.out_of_it(g)
	local w = W.gangs[g]
	return w ~= nil and w.state == "done"
end

-- ---- They come deep, or you go to them -------
local hit = nil
local function stage(s, why)
	hit.state, hit.t = s, B.now
	B.step("war " .. s .. ": " .. why)
end
local function looks(g)
	local v = B.GANGS[g]
	return if v.guard ~= nil and math.random() < 0.3 then v.guard else v.people[math.random(#v.people)]
end
local function body_of(h)
	local r = math.random()
	local gun = if r < 0.5 then B.PISTOL elseif r < 0.9 then B.SMG else B.RIFLE
	order("PED::SET_PED_ACCURACY", "h,i32->", h, 22 + math.random(0, 14))
	for _, a in { 7, 43, 61, 107 } do
		order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", h, a, true)
	end
	return { h = h, gun = gun, gun_t = -100, gun_n = 0, down = false, told = -100 }
end
function W.ours(h)
	if hit ~= nil then
		for _, u in hit.units do
			if u.m ~= nil and (u.m.car == h or table.find(u.m.people, h) ~= nil) then
				return true
			end
		end
	end
	return false
end
local function drop(why, quiet)
	log("war scene over: " .. why)
	B.unmark(hit.circle)
	if hit.kind == "block" then
		B.waypoint_off()
	end
	for _, u in hit.units do
		if u.m ~= nil then
			for _, h in u.m.people do
				if B.exists(h) and not B.dead(h) then
					order("PED::SET_PED_KEEP_TASK", "h,b->", h, false)
				end
			end
			J.kit.unmake(u.m, true)
		end
	end
	hit = nil
	W.at = nil
	B.forget_dots()
	if not quiet then
		S.quiet = B.now + 200
	end
end
function W.call_off(why)
	if hit ~= nil then
		drop(why)
	end
end
function W.died()
	if hit ~= nil then
		local g, met = hit.gang, hit.met
		drop("you died")
		if met then
			W.you_died(g)
		end
	end
end
local function open(kind, g)
	hit = { kind = kind, gang = g, units = {}, state = "load", t = B.now, began = B.now, met = false, down = 0, tries = 0 }
	W.at = hit
end
-- cars: how many. 0: on foot, four of them.
function W.attack(g, cars)
	open(if cars > 0 then "cars" else "foot", g)
	hit.want = math.max(1, cars)
	stage("load", string.format("%s, %s", g, if cars > 0 then cars .. " cars" else "on foot"))
end
function W.block(g)
	if hit ~= nil or S.at ~= nil or J.at ~= nil then
		return nil, "Not right now."
	end
	open("block", g)
	local l = {}
	for _, s in B.SPOTS[g] do
		table.insert(l, { s = s, d = B.flat(s[2], s[3]) })
	end
	table.sort(l, function(a, b)
		return a.d < b.d
	end)
	local s = l[math.random(math.min(3, #l))].s
	hit.x, hit.y, hit.z, hit.place, hit.want = s[2], s[3], s[4], s[1], 1
	hit.circle = B.circle(hit.x, hit.y, 80.0)
	B.waypoint(hit.x, hit.y, hit.z)
	stage("area", g .. " at " .. s[1])
	return true, "They're at " .. s[1] .. ". Follow your GPS."
end
-- Where a car of theirs starts: on a road, out of your sight.
local function road_spot(k)
	for _ = 1, 4 do
		hit.tries += 1
		local a, r = math.random() * math.pi * 2, 85 + math.random() * 60
		local x, y, z, h = B.road_near(B.x + math.cos(a) * r, B.y + math.sin(a) * r)
		if x ~= nil then
			local d, ok = B.flat(x, y), true
			for _, u in hit.units do
				ok = ok and (x - u.x) ^ 2 + (y - u.y) ^ 2 > 12 ^ 2
			end
			if ok and d > 60 and d < 190 and math.abs(z - B.z) < 18 and (not B.in_view(x, y) or (hit.tries > 24 and d > 110)) then
				return x, y, z, h
			end
		end
	end
	return nil, 0, 0, 0
end
local function load()
	local u = hit.units[#hit.units]
	if u ~= nil and not u.ok then
		local ok = J.kit.making(u.m)
		if ok == nil then
			return
		elseif ok == false then
			J.kit.unmake(u.m, false)
			table.remove(hit.units)
			hit.want -= 1
			if #hit.units == 0 and hit.want <= 0 then
				return drop("they could not be made", true)
			end
		else
			u.ok, u.p = true, {}
			for _, h in u.m.people do
				table.insert(u.p, body_of(h))
			end
			if u.m.car ~= nil then
				order("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", u.m.car, true, true, false)
			end
			u.hx, u.hy, u.moved, u.told, u.state = u.x, u.y, B.now, -100, if u.m.car ~= nil then "ride" else "walk"
			u.hops = math.random() < 0.6
		end
	end
	if #hit.units >= hit.want then
		stage(if hit.kind == "block" then "chill" else "come", #hit.units .. " lots of them")
		return
	end
	if B.now - hit.t > 45 then
		if #hit.units > 0 then
			hit.want = #hit.units
			return
		end
		return drop("no spot for them", true)
	end
	if hit.kind == "cars" then
		local x, y, z, h = road_spot(1)
		if x ~= nil then
			local ride = B.CARS[math.random(#B.CARS)]
			local l = {}
			for seat = -1, 2 do
				table.insert(l, { looks(hit.gang), x + 3 + seat, y, z, h, seat })
			end
			table.insert(hit.units, { x = x, y = y, m = J.kit.maker({ car = { ride[1], x, y, z, h }, people = l }) })
		end
		return
	end
	local x, y, z = nil, 0, 0
	if hit.kind == "block" then
		x, y, z = J.kit.stand(hit.x, hit.y, hit.z, 4, 36)
	else
		local a, r = math.random() * math.pi * 2, 42 + math.random() * 18
		x, y, z = B.walk_near(B.x + math.cos(a) * r, B.y + math.sin(a) * r, B.z)
		if x ~= nil and (B.in_view(x, y) or B.flat(x, y) < 34) then
			x = nil
		end
	end
	if x ~= nil then
		local l = {}
		for i = 0, if hit.kind == "block" then 4 else 3 do
			table.insert(l, { looks(hit.gang), x + (i % 2) * 1.8, y + (i // 2) * 1.8, z, math.random() * 6 })
		end
		table.insert(hit.units, { x = x, y = y, m = J.kit.maker({ people = l }) })
	end
end
local function able(p)
	return B.exists(p.h) and not B.dead(p.h)
end
local function hop(u, why)
	u.state, u.t = "out", B.now
	log("they hop out: " .. why)
	for _, p in u.p do
		if able(p) then
			order("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", p.h, 75, true)
			if B.seated(p.h) then
				order("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", p.h, 0, 0)
			end
			p.told = B.now - 1.5
		end
	end
end
local function chase(u, speed)
	u.told = B.now
	order("TASK::TASK_VEHICLE_MISSION_PED_TARGET", "h,h,h,i32,f32,u32,f32,f32,b->", u.p[1].h, u.m.car, B.me, 4, speed, ROAD, 4.0, 12.0, true)
	order("PED::SET_PED_KEEP_TASK", "h,b->", u.p[1].h, true)
end
local function on_foot(u, start)
	for _, p in u.p do
		if able(p) and not B.cold(p.h) then
			if not p.down and B.limp(p.h) and not B.seated(p.h) then
				p.down = true
			end
			if not p.down then
				S.arm(p, true)
			end
			if B.now - p.told > 3 and not B.seated(p.h) and not B.limp(p.h) and (start or not yes("PED::IS_PED_IN_COMBAT", "h,h->b", p.h, B.me)) then
				S.fight_you(p)
			end
		end
	end
end
local function in_car(u)
	local car, driver = u.m.car, u.p[1]
	if not B.exists(car) or not able(driver) or not B.seated(driver.h) then
		return hop(u, "nobody is driving")
	end
	local x, y = B.where(car)
	local d = B.dist(car)
	if x ~= nil and (x - u.hx) ^ 2 + (y - u.hy) ^ 2 > 9 then
		u.hx, u.hy, u.moved = x, y, B.now
	end
	if d > 400 or (d > 260 and B.now - hit.t > 60) then
		u.state = "lost"
		return
	elseif B.now - u.moved > 7 and d < 60 and (d > 25 or not B.driving) then
		return hop(u, "stuck")
	elseif B.now - u.moved > 25 and d >= 60 then
		u.state = "lost"
		return
	end
	if d < 42 then
		if not hit.met then
			hit.met = true
			log(string.format("they are on you, %.0f m", d))
		end
		u.near_t = (u.near_t or 0) + POLL
		for i, p in u.p do
			if i > 1 and able(p) and B.seated(p.h) then
				S.arm(p, true)
				if B.now - p.told > 5 then
					S.shoot_out(p)
				end
			end
		end
		if not B.driving and ((u.hops and d < 28) or u.near_t > 9) then
			return hop(u, "they want to finish it")
		end
	end
	if B.now - u.told > 3 then
		chase(u, if B.driving then 36.0 elseif d < 45 then 9.0 else 24.0)
	end
end
-- Who went down since the last look, and who is left.
local function tally()
	local up, near = 0, 1e9
	for _, u in hit.units do
		for _, p in u.p or {} do
			if p.gone then
				continue
			elseif not B.exists(p.h) then
				p.gone = true
			elseif B.dead(p.h) or B.cold(p.h) then
				p.gone = true
				hit.down += 1
				W.body(hit.gang, 1, "one of theirs went down")
			elseif u.state ~= "lost" then
				up += 1
				near = math.min(near, B.dist(p.h))
				if not S.dots and hit.met then
					B.no_dot(p.h)
				end
			end
		end
	end
	return up, near
end
local function come()
	local up, near = tally()
	if hit == nil then
		return
	elseif W.gangs[hit.gang].state == "done" and up > 0 and near > 30 then
		return drop("the war is over")
	elseif up == 0 then
		local n = hit.down
		drop("all of them are down or gone")
		if n >= 3 then
			say("YOU HELD IT DOWN", n .. " of theirs dropped.", 5)
		end
		return
	elseif near > 300 or B.now - hit.began > 480 then
		return drop("they are gone")
	end
	for _, u in hit.units do
		if u.state == "ride" then
			in_car(u)
		elseif u.state == "out" then
			on_foot(u, false)
		elseif u.state == "walk" then
			local d = 1e9
			for _, p in u.p do
				if able(p) then
					d = math.min(d, B.dist(p.h))
				end
			end
			if d < 22 or B.now - hit.t > 35 then
				u.state, hit.met = "out", true
				on_foot(u, true)
			elseif B.now - (u.told or -100) > 2.5 then
				u.told = B.now
				for _, p in u.p do
					if able(p) then
						order("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", p.h, B.me, -1, 2.0, if d > 28 then 2.0 else 1.6)
					end
				end
			end
		end
		if hit == nil then
			return
		end
	end
end
local function block()
	if hit.state == "area" then
		if B.now - hit.t > 1800 then
			return drop("you never came", true)
		elseif B.flat(hit.x, hit.y) < 105 then
			stage("load", "you are close")
		end
		return
	end
	local up, near = tally()
	if hit == nil then
		return
	elseif up == 0 then
		local n = hit.down
		drop("the block is clear")
		return say("BLOCK SPUN", n .. " of theirs dropped.", 5)
	elseif near > 230 or B.now - hit.began > 1500 then
		return drop("you left")
	end
	local u = hit.units[1]
	if hit.state == "chill" then
		if hit.told == nil then
			hit.told = true
			for _, p in u.p do
				order("TASK::TASK_WANDER_IN_AREA", "h,v3,f32,f32,f32,b->", p.h, u.x, u.y, hit.z, 9.0, 2.0, 8.0, false)
				order("PED::SET_PED_KEEP_TASK", "h,b->", p.h, true)
			end
		end
		local shot = yes("PED::IS_PED_SHOOTING", "h->b", B.me)
		if hit.down > 0 or near < 13 or (near < 60 and shot) or (near < 30 and S.aiming()) then
			hit.met = true
			stage("fight", "it goes off")
			on_foot(u, true)
		end
		return
	end
	on_foot(u, false)
end

-- ---- On the street, in a war -------
local street_t, hot = 0.0, {}
local function street()
	if B.now < street_t then
		return
	end
	street_t = B.now + 1.6
	local any = false
	for _, g in NAMES do
		any = any or W.gangs[g].state == "war"
	end
	if not any or B.wanted() or B.inside() then
		return
	end
	local n = 0
	for h, t in hot do
		if not B.exists(h) or B.dead(h) or B.now - t.t > 60 then
			hot[h] = nil
		else
			n += 1
			if not t.down then
				S.arm(t.p, true)
			end
		end
	end
	if n >= 3 then
		return
	end
	for _, h in B.nearby() do
		if n < 3 and hot[h] == nil and not S.ours(h) and not J.ours(h) and not W.ours(h) and B.exists(h) and not B.dead(h) and B.dist(h) < 26 then
			local g = B.gang_of(h)
			if g ~= nil and W.gangs[g] ~= nil and W.gangs[g].state == "war" and not yes("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) and not B.seated(h) and not B.cold(h) then
				local ok, clear = call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", h, B.me, true, false)
				if ok and clear == true then
					n += 1
					local p = body_of(h)
					p.gun = B.PISTOL
					hot[h] = { t = B.now, p = p }
					log("one of " .. g .. " on the street knows you")
					S.arm(p, true)
					S.fight_you(p)
				end
			end
		end
	end
end

-- ---- Time -------
local slow = 0.0
-- dt: seconds. free: nothing else is going on.
function W.tick(dt, free)
	if not W.on then
		if hit ~= nil then
			drop("wars are off")
		end
		return
	end
	slow += dt
	if slow > 20 then
		for _, g in NAMES do
			local w = W.gangs[g]
			if w.state == "done" and w.till <= K.played then
				w.heat = if w.won == false then 0 else 1
				set_state(g, "cool", "it has marinated")
			elseif w.state ~= "war" and w.heat > 0 then
				w.heat = math.max(0, w.heat - slow / 900)
				if w.state == "tension" and w.heat < TENSE - 1 then
					w.offer = 0
					set_state(g, "cool", "it died down")
				end
			end
		end
		slow = 0
	end
	street()
	if hit ~= nil then
		if hit.kind ~= "block" and hit.state == "load" and B.inside() then
			return drop("you went inside", true)
		elseif hit.state == "load" then
			load()
		elseif hit.kind == "block" then
			block()
		else
			come()
		end
		return
	end
	if not free or K.played < W.next then
		return
	end
	local at_war = {}
	for _, g in NAMES do
		if W.gangs[g].state == "war" then
			table.insert(at_war, g)
		end
	end
	if #at_war > 0 then
		W.next = K.played + (9 + math.random() * 16) * 60
		W.save()
		local r = math.random()
		W.attack(at_war[math.random(#at_war)], if B.driving then (if r < 0.6 then 2 else 1) elseif r < 0.45 then 2 elseif r < 0.7 then 1 else 0)
	end
end
function W.unload()
	if hit ~= nil then
		drop("unloaded", true)
	end
	W.save()
end

return W
