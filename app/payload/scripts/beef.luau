--!nocheck
-- Opps 1.1: opps.
--
-- Somebody from a set robs you, or you get into it with one, and now he is your opp. He is in
-- the Opps app on your phone: his ID, how hard he is, what he has of yours. Slide on him, pay
-- him off, or wait till he slides on you. Drop him and he goes to the hospital and comes back
-- stronger; drop him at level 5 and he is dead and it is over. Not in missions.
-- Every body counts with his gang too: tension, then war. The app is on your phone's own screen.
-- The rest of it is in lib: the beef_ files. Take this one file away and none of it runs.
-- (The idea of rivals who rank up is from VIper's Leonida Nemesis; none of its code is here.)

local SETTINGS = {
	testing = false, -- true: the Test page in the app, and Ctrl+9 to open it without the phone
	ps_buttons = true, -- X and O in the app; false shows A and B
	max_opps = 4,
	-- The chance one you hurt holds on to it: he lived, or his people when you killed him.
	lived = 0.6,
	killed = 0.35,
	-- One of them robs you: on average once in this many hours on foot (a little more than the
	-- robbery mod), by day with little cash this much of it, and this many real hours of rest.
	rob_hours = 2.6,
	not_lackin = 0.35,
	rob_rest = 17,
	-- Each opp who is out slides on you once in about this many hours you play.
	slide_hours = 3.5,
	-- You run into each of them, out and about, once in about this many hours on foot.
	bump_hours = 3,
	-- Somebody pulls off in a car you left standing: once in about this many hours on foot near
	-- one, with this many real hours of rest after it. The ones you bought too, if that is on in the app.
	thief_hours = 8,
	thief_rest = 40,
	-- Robbed in your car: once in about this many hours you sit still in it (same rest as above).
	jack_hours = 0.6,
	carjacked = 0.7, -- the chance a gang member whose car you take comes for you
	-- You slide: this many seconds near him before he is on your map (nil: never).
	find_after = 60,
	dots = false, -- true: the game's red dots on the ones you fight
	dies = 0.08, -- the chance one you shot dies in the hospital: then it is over
	first_min = 10, -- minutes after loading without any of it
}
local B = require("beef_base")
local K = require("beef_book")
local S = require("beef_scene")
local D = require("beef_drop")
local J = require("beef_jobs")
local W = require("beef_war")
local Z = require("beef_zoe")
local A = require("beef_app")
K.max = SETTINGS.max_opps
K.die = SETTINGS.dies
K.lost = function(o)
	A.home_if(o)
	B.say("HE DIDN'T MAKE IT", o.name .. " died in the hospital.", 8)
end
-- ---- What you can change in the app (kept on disk) -------
local OPT = { map = 2, dots = false, few = false, robs = 2, slides = 2, thief = true, jack = true, wars = true, zoe = true, copied = false, mine = false, ps = SETTINGS.ps_buttons, testing = SETTINGS.testing }
do
	local kept = vise.storage.get("settings")
	for k, v in OPT do
		if type(kept) == "table" and type(kept[k]) == type(v) then
			OPT[k] = kept[k]
		end
	end
end
local OFTEN = { 2.2, 1, 0.55, 0 } -- rare, normal, often, off: times the chance is divided or not at all
local function chance_of(i)
	return if i == 4 then 0 else 1 / OFTEN[math.clamp(i, 1, 3)]
end
local function use()
	OPT.map, OPT.robs, OPT.slides = math.clamp(OPT.map, 1, 3), math.clamp(OPT.robs, 1, 4), math.clamp(OPT.slides, 1, 4)
	S.find_after = if OPT.map == 1 then 0 elseif OPT.map == 2 then SETTINGS.find_after else nil
	S.dots, B.few_cards, W.on, A.ps, A.testing = OPT.dots, OPT.few, OPT.wars, OPT.ps, OPT.testing
	Z.on, J.mine_too = OPT.zoe, OPT.copied and OPT.mine
end
use()
local function turn(k, n)
	return function(d)
		if n == nil then
			OPT[k] = not OPT[k]
		else
			OPT[k] = (OPT[k] - 1 + (d or 1)) % n + 1
		end
		use()
		vise.storage.set("settings", OPT)
	end
end
local function onoff(k)
	return function()
		return if OPT[k] then "On" else "Off"
	end
end
local function word(k, l)
	return function()
		return l[OPT[k]]
	end
end
local FREQ = { "Rare", "Normal", "Often", "Off" }
A.sets = {
	{ "eye", "Show him on the map", word("map", { "Right away", "After 1 min", "Never" }), turn("map", 3) },
	{ "target", "Red dots on them", onoff("dots"), turn("dots") },
	{ "phone", "Fewer pop-ups", onoff("few"), turn("few") },
	{ "cash", "Getting robbed", word("robs", FREQ), turn("robs", 4) },
	{ "car", "Robbed in your car", onoff("jack"), turn("jack") },
	{ "track", "Cars getting stolen", onoff("thief"), turn("thief") },
	{ "gun", "They slide on you", word("slides", FREQ), turn("slides", 4) },
	{ "flag", "Gang wars", onoff("wars"), turn("wars") },
	{ "bag", "ZoeLife drugs in it", onoff("zoe"), turn("zoe") },
	{ "hand", "Buttons", function()
		return if OPT.ps then "PlayStation" else "Xbox"
	end, turn("ps") },
	{ "flask", "Test page", onoff("testing"), turn("testing") },
}
-- Only SETTINGS up top turns the test page on.
OPT.testing, A.testing = SETTINGS.testing, SETTINGS.testing
table.remove(A.sets)
local function busy()
	return W.at ~= nil
end
J.busy, A.busy = busy, busy
-- What came of a copy. The ones you bought stay out of it until taking them is for real.
J.copied = function(n, all, yours, look)
	B.log(string.format("copy test: look %s, %d of %d, %s", tostring(look), n, all, if yours then "one you bought" else "a stolen one"))
end
S.body, J.body = W.body, W.body
S.can_take, S.took_car = J.takeable, J.adopt
W.load()
K.load()
K.fill_mutuals()

local POLL = 0.15
local call, yes, log = B.call, B.yes, B.log
local since, slow = 0.0, 0.0
local next_roll = SETTINGS.first_min * 60
local alive_t = 0.0
local pending = nil -- a test that waits until the phone is away
local names = {}
for g, v in B.GANGS do
	if not v.solo then
		table.insert(names, g)
	end
end
table.sort(names)

-- ---- What you do to them ------------------------------------------------------
local victims, not_them, rolled = {}, {}, {}
local stick = { h = nil, t = 0.0, done = {} } -- you, holding one up
local function look_at(h)
	if h == B.me or S.ours(h) or J.ours(h) or W.ours(h) or not_them[h] ~= nil or victims[h] ~= nil or not B.exists(h) then
		return
	end
	if not yes("ENTITY::IS_ENTITY_A_PED", "h->b", h) then
		return
	end
	local g, m = B.gang_of(h)
	-- People of the story or of another mod are not his own.
	if g == nil or yes("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) then
		not_them[h] = B.now
		return
	end
	victims[h] = { h = h, gang = g, model = m, hurt = false, t = B.now }
end
local pid, pid_t = nil, -100.0
local buf = buffer.create(32)
local function aimed_at()
	if B.now - pid_t > 2 then
		pid_t = B.now
		local ok, id = call("PLAYER::PLAYER_ID", "->u64")
		pid = if ok then id else nil
	end
	if pid == nil then
		return nil
	end
	for _, n in { "PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "PLAYER::GET_PLAYER_TARGET_ENTITY" } do
		buffer.fill(buf, 0, 0)
		local ok, got = call(n, "u64,buf->b", pid, buf)
		if ok and got == true then
			return buffer.readstring(buf, 0, 16)
		end
	end
	return nil
end
J.aimed = aimed_at
S.arrived = J.park
local function start_beef(gang, model, why, level, fit)
	if not K.free() then
		return nil
	end
	local o = K.new(gang, model, why, level)
	if o ~= nil then
		o.fit = fit
		K.save()
		B.say("NEW OPP", o.name .. " got a problem with you.", 7)
	end
	return o
end
local function decide(v, what)
	if B.now - (rolled[v.gang] or -1e9) < 600 then
		return
	end
	rolled[v.gang] = B.now
	log(string.format("a %s member you hurt: %s", v.gang, what))
	if math.random() < (if what == "killed" then SETTINGS.killed else SETTINGS.lived) then
		start_beef(v.gang, if what == "lived" then v.model else nil, if what == "killed" then "You killed his homie" else "You hurt him", 1, if what == "lived" then v.fit else nil)
	else
		log(v.gang .. " lets it go")
	end
end
-- Hold your gun on one of them, close: he gives it up, or he does not.
local function stickup(h)
	local v = if h ~= nil then victims[h] else nil
	if v == nil or v.hurt or stick.done[h] or B.driving or S.at ~= nil or (J.at ~= nil and J.at.kind ~= "follow") or B.dist(h) > 6 or B.dead(h) or not yes("WEAPON::IS_PED_ARMED", "h,i32->b", B.me, 4) then
		stick.h, stick.t = nil, 0
		return
	end
	if stick.h ~= h then
		stick.h, stick.t, stick.up = h, 0, false
	end
	stick.t += POLL
	if not stick.up and stick.t > 1.8 then
		stick.up = true
		if yes("PED::IS_PED_IN_COMBAT", "h,h->b", h, B.me) or math.random() < 0.25 then
			stick.done[h] = true
			log("he ain't having it")
			B.order("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", h, B.me, 0, 16, 0, 0)
			return
		end
		B.order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
		B.order("TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", h, 9000, B.me, -1, 0)
	elseif stick.up and stick.t > 4 then
		stick.done[h] = true
		local got = math.random(6, 45) * 10
		B.money(B.WALLET, got)
		local talk = D.pressed(v.gang)
		if talk ~= nil then
			B.say("HE TALKS", talk, 8)
		else
			B.say("GOT HIS POCKETS", B.dollars(got) .. " off a " .. v.gang .. " member.", 5)
		end
		B.order("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
		B.order("TASK::TASK_FLEE_PED", "h,h,i32,u64->", h, B.me, 0, B.NO64)
		victims[h] = nil
		not_them[h] = B.now
		rolled[v.gang] = B.now
		if math.random() < (if talk ~= nil then 0.35 else 0.85) then
			start_beef(v.gang, v.model, "You robbed him", 1, B.wearing(h))
		end
	end
end
local function watch()
	local h = aimed_at()
	if h ~= nil then
		look_at(h)
	elseif not B.driving and yes("PED::IS_PED_IN_MELEE_COMBAT", "h->b", B.me) then
		buffer.fill(buf, 0, 0)
		if yes("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", B.x, B.y, B.z, 4.0, true, true, buf, false, false, false, false) then
			look_at(buffer.readstring(buf, 0, 16))
		end
	end
	stickup(h)
end
-- You pull one of them out of his car.
local jacked, was_driving = nil, false
local function watch_car()
	if not B.driving then
		local ok, v = call("PED::GET_VEHICLE_PED_IS_ENTERING", "h,b->h", B.me, false)
		if ok and B.exists(v) and not J.ours(v) then
			local ok2, d = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1)
			if ok2 and d ~= B.me and B.exists(d) and (jacked == nil or jacked.h ~= d) then
				local g, m = B.gang_of(d)
				if g ~= nil and not yes("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", d) then
					jacked = { h = d, gang = g, model = m, fit = B.wearing(d), t = B.now }
				end
			end
		end
	elseif not was_driving and jacked ~= nil then
		if B.now - jacked.t < 12 and math.random() < SETTINGS.carjacked then
			start_beef(jacked.gang, jacked.model, "You took his car", 1, jacked.fit)
		end
		jacked = nil
	end
	was_driving = B.driving
end
local function judge()
	for h, v in victims do
		if not B.exists(h) then
			victims[h] = nil
			if v.hurt then
				decide(v, "lived")
			end
		else
			if not v.hurt and yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, B.me, true, true) then
				v.hurt, v.t = true, B.now
				v.fit = B.wearing(h)
			end
			if v.hurt and B.dead(h) then
				victims[h] = nil
				not_them[h] = B.now
				W.body(v.gang, 1, "on the street")
				decide(v, "killed")
			elseif v.hurt and (B.dist(h) > 120 or B.now - v.t > 240) then
				victims[h] = nil
				decide(v, "lived")
			elseif not v.hurt and B.now - v.t > 30 then
				victims[h] = nil
			end
		end
	end
	for h, t in not_them do
		if B.now - t > 60 then
			not_them[h] = nil
			stick.done[h] = nil
		end
	end
end

-- ---- What they do to you -----------------------------------------------------------
-- Another mod's robber, or a fight that is on already: ours waits.
local function something_on()
	for _, h in B.nearby() do
		if B.exists(h) and not B.dead(h) then
			if yes("PED::IS_PED_IN_COMBAT", "h,h->b", h, B.me) then
				return true
			elseif B.GANG_OF[B.model_of(h)] ~= nil and yes("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) and B.dist(h) < 60 then
				return true
			end
		end
	end
	return false
end
local function quiet_enough()
	return not B.story and not B.wanted() and not B.inside() and not A.open
end
local function lackin()
	if B.money(B.WALLET, 0) + Z.dirty + Z.worth() >= 2000 then
		return true
	end
	local ok, h = call("CLOCK::GET_CLOCK_HOURS", "->i32")
	return ok and type(h) == "number" and (h >= 21 or h < 5)
end
local function somebody(level)
	local l = {}
	for _, n in names do
		if not W.out_of_it(n) then
			table.insert(l, n)
		end
	end
	if #l == 0 then
		l = names
	end
	local g = l[math.random(#l)]
	return K.make(g, nil, "He robbed you", level or (if math.random() < 0.7 then 1 else 2))
end
local turned = nil -- a mutual who set you up, till it is over
S.snitch = function(name)
	turned = { name = name, t = B.now + 8 }
end
S.robbed = function()
	vise.storage.set("robbed_at", vise.time.now())
end
local still_t = 0.0 -- how long you have been sitting still in your car
local function roll()
	if S.at ~= nil or J.at ~= nil or W.at ~= nil or B.now < (S.quiet or 0) or not quiet_enough() then
		return
	end
	-- A robbery.
	local last = vise.storage.get("robbed_at")
	local rested = type(last) ~= "number" or vise.time.now() - last >= SETTINGS.rob_rest * 3600 or vise.time.now() < last
	if K.free() and rested and OPT.jack and B.driving and still_t > 3
		and math.random() < 30 / (SETTINGS.jack_hours * 3600) * chance_of(OPT.robs) * (if lackin() then 1 else SETTINGS.not_lackin) then
		if not something_on() then
			S.rob(somebody(), true)
		end
		return
	end
	if K.free() and rested and not B.driving and B.money(B.WALLET, 0) + Z.dirty >= 50
		and math.random() < 30 / (SETTINGS.rob_hours * 3600) * chance_of(OPT.robs) * (if lackin() then 1 else SETTINGS.not_lackin) then
		if not something_on() then
			S.rob(somebody())
		end
		return
	end
	-- Or somebody you know.
	local ready = {}
	for _, o in K.opps do
		if K.can_slide_on_you(o) and K.played - o.at > 1200 then
			table.insert(ready, o)
		end
	end
	if #ready > 0 and math.random() < 30 / (SETTINGS.slide_hours * 3600) * #ready * chance_of(OPT.slides) and not something_on() then
		local o = ready[math.random(#ready)]
		S.spin(o, if B.driving or math.random() < 0.15 + 0.12 * o.level then "car" else "foot")
		return
	end
	-- Or somebody wants your car.
	local took = vise.storage.get("car_at")
	if OPT.thief and not B.driving and (type(took) ~= "number" or vise.time.now() - took >= SETTINGS.thief_rest * 3600)
		and math.random() < 30 / (SETTINGS.thief_hours * 3600) and not something_on() then
		local o = ready[1] or (if K.free() then somebody() else nil)
		if o ~= nil then
			if not K.has(o) then
				o.why, o.hist = "He stole your whip", {}
			end
			if J.thief(o) then
				vise.storage.set("car_at", vise.time.now())
				return
			end
		end
	end
	-- Or you are just both outside.
	local near = {}
	for _, o in K.opps do
		if K.out(o) and K.played - o.seen > 900 then
			table.insert(near, o)
		end
	end
	if not B.driving and #near > 0 and math.random() < 30 / (SETTINGS.bump_hours * 3600) * #near and not something_on() then
		S.bump(near[math.random(#near)])
	end
end

-- ---- The test page ---------------------------------------------------------------------
local function test_opp(level)
	for _, o in K.opps do
		if K.out(o) and o.level == level then
			return o
		end
	end
	if not K.free() then
		return nil
	end
	local g = names[math.random(#names)]
	return K.new(g, nil, "Test", level)
end
local function later(f)
	pending = { f = f, t = B.now + 4 }
	return ""
end
A.tests = {
	{ "Add an opp", function(level)
		if not K.free() then
			return "That's 4 already. Wipe them first.", true
		end
		local g = names[math.random(#names)]
		local o = K.new(g, nil, "Test", level)
		return o.name .. " from " .. g .. " is on your list.", true
	end },
	{ "Rob me", function(level)
		if not K.free() then
			return "That's 4 already. Wipe them first.", true
		end
		return later(function()
			S.rob(somebody(level))
		end)
	end },
	{ "Rob me in my car", function(level)
		if not K.free() then
			return "That's 4 already. Wipe them first.", true
		elseif not B.driving then
			return "Sit in a car first, and stop it.", true
		end
		return later(function()
			S.rob(somebody(level), true)
		end)
	end },
	{ "War: they come deep", function()
		return later(function()
			local g = names[math.random(#names)]
			for _, n in names do
				if W.gangs[n].state == "war" then
					g = n
				end
			end
			W.start_war(g, "a test")
			W.attack(g, 2)
		end)
	end },
	{ "War: they come on foot", function()
		return later(function()
			local g = names[math.random(#names)]
			W.start_war(g, "a test")
			W.attack(g, 0)
		end)
	end },
	{ "Gang offers me money", function()
		local g = names[math.random(#names)]
		local w = W.gangs[g]
		w.state, w.heat, w.offer, w.raised = "tension", 6, 3500, false
		return g .. " wants to pay you. Look in Gangs.", true
	end },
	{ "Reset the gangs", function()
		W.call_off("reset")
		for _, g in names do
			local w = W.gangs[g]
			w.state, w.heat, w.offer, w.got, w.lost, w.till = "cool", 0, 0, 0, 0, 0
		end
		W.save()
		return "Everybody's cool.", true
	end },
	{ "What I got in ZoeLife", function()
		if not Z.together() then
			return if Z.ok == false or Z.silent then "ZoeLife ain't answering." else "Run around for a sec, then try again.", true
		end
		return if Z.worth() > 0 then Z.words(Z.have) else "You ain't holding nothing.", true
	end },
	{ "Copy my car", function()
		local ok, why = J.copy()
		return why, not ok
	end },
	{ "He slides on foot", function(level)
		local o = test_opp(level)
		if o == nil then
			return "That's 4 already. Wipe them first.", true
		end
		return later(function()
			S.spin(o, "foot")
		end)
	end },
	{ "He slides in a car", function(level)
		local o = test_opp(level)
		if o == nil then
			return "That's 4 already. Wipe them first.", true
		end
		return later(function()
			S.spin(o, "car")
		end)
	end },
	{ "Skip the hospital", function()
		local n = 0
		for _, o in K.opps do
			if o.back > K.played then
				o.back = math.max(1, K.played - 1)
				n += 1
			end
		end
		return if n > 0 then "They're out." else "Nobody's in there.", true
	end },
	{ "Bump into him", function(level)
		local o = test_opp(level)
		if o == nil then
			return "That's 4 already. Wipe them first.", true
		end
		return later(function()
			S.bump(o)
		end)
	end },
	{ "Get set up", function(level)
		local o = test_opp(level)
		if o == nil then
			return "That's 4 already. Wipe them first.", true
		end
		o.drop = { spot = S.pick_spot(o), r = 120.0, there = true, setup = K.mutuals[1].name, till = K.played + 1200 }
		if S.at ~= nil then
			S.call_off("a test")
		end
		J.stop("a test")
		local where = S.slide(o, o.drop)
		B.say("SLIDE", "You got " .. o.name .. "'s drop. Follow your GPS.", 7)
		return ""
	end },
	{ "Steal my car", function()
		if not K.free() then
			return "That's 4 already. Wipe them first.", true
		end
		J.stop("a test")
		local o = somebody(1)
		o.why, o.hist = "He stole your whip", {}
		local ok, why = J.thief(o)
		return why, not ok
	end },
	{ "Wipe my opps", function()
		S.call_off("wiped")
		W.call_off("wiped")
		J.stop("wiped")
		K.wipe()
		return "All gone.", true
	end },
}

-- ---- All of it ------------------------------------------------------------------------------
local function pressed(k)
	local ok, v = pcall(vise.input.just_pressed, k)
	return ok and v == true
end
local last_error = nil
local function look(dt)
	local ok, p = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or p == nil or not vise.native.handle_valid(p) then
		return
	end
	B.say_tick()
	B.later_tick()
	if p ~= B.me then
		if B.me ~= nil then
			S.call_off("you are someone else now")
			W.call_off("you are someone else now")
			S.forget_owed()
		end
		Z.drop()
		B.me = p
		victims, not_them, stick.done = {}, {}, {}
	end
	if B.dead(p) then
		if alive_t > 0 then
			alive_t = 0
			B.hush() -- what was still waiting to be said is old by the time you are up
			if S.at ~= nil and S.at.came then
				W.you_died(S.at.opp.gang)
			end
			W.died()
			Z.drop()
			S.you_died()
			J.died()
			S.forget_owed()
			victims, pending = {}, nil
			A.close()
		end
		return
	end
	local x, y, z = B.where(p)
	if x == nil then
		return
	end
	alive_t += dt
	B.x, B.y, B.z = x, y, z
	B.driving = B.seated(p)
	slow += dt
	if slow >= 0.9 then
		slow = 0
		B.story = B.in_mission()
		if B.story then
			victims = {}
			pending = nil
			if S.at ~= nil then
				S.call_off("a mission started")
			end
			J.stop("a mission started")
			W.call_off("a mission started")
		else
			judge()
		end
	end
	Z.notes(dt)
	if B.story then
		return
	end
	local out = K.tick(dt)
	if out ~= nil then
		B.say("HE'S OUT", out.name .. (if out.from_doc then " is back outside. Level " else " is back outside. Level ") .. out.level .. ".", 6)
	end
	S.owed_tick()
	B.unmark_tick()
	D.tick()
	if turned ~= nil and S.at == nil and B.now > turned.t then
		local name = turned.name
		turned = nil
		K.turned(name)
		B.say("NEW OPP", name .. " set you up.", 8)
	end
	watch()
	watch_car()
	if alive_t > 15 then
		Z.tick()
	end
	S.tick()
	J.tick()
	if B.driving then
		local oks, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", p)
		still_t = if oks and type(v) == "number" and v < 1 then still_t + dt else 0
	else
		still_t = 0
	end
	W.tick(dt, S.at == nil and J.at == nil and pending == nil and B.now > (S.quiet or 0) and B.now > SETTINGS.first_min * 60 and quiet_enough())
	if pending ~= nil and B.now > pending.t and not A.open then
		local f = pending.f
		pending = nil
		if S.at ~= nil then
			S.call_off("a test")
		end
		J.stop("a test")
		W.call_off("a test")
		if B.inside() then
			B.say("TEST", "Go outside first.", 4)
		else
			f()
		end
	elseif S.chase ~= nil and B.now > S.chase.at then
		local c = S.chase
		S.chase = nil
		if S.at == nil and J.at == nil and W.at == nil and K.has(c.o) and K.out(c.o) and not B.inside() then
			S.spin(c.o, "car")
		end
	elseif B.now >= next_roll then
		next_roll = B.now + 30
		roll()
	end
end
vise.on_tick(function(dt)
	dt = if type(dt) == "number" then dt else 1 / 30
	B.now += dt
	since += dt
	if not vise.native.available() then
		return
	end
	if OPT.testing then
		local okc, ctrl = pcall(vise.input.is_down, "CTRL")
		if pressed("9") and okc and ctrl == true then
			if A.open then
				A.close()
			else
				A.show()
			end
		end
	end
	A.tick(dt)
	if since < POLL then
		return
	end
	local d = since
	since = 0
	local ok, err = pcall(look, d)
	if not ok and err ~= last_error then
		last_error = err
		log("error: " .. tostring(err))
	end
end)
vise.on_unload(function()
	K.save()
	D.stop_press()
	Z.drop()
	J.unload()
	W.unload()
	S.unload()
	A.unload()
end)

local last = vise.storage.get("last_step")
if type(last) == "string" then
	log("last time it got to: " .. last)
end
for _, o in K.opps do
	log(string.format("opp: %s, %s, level %d, %s", o.name, o.gang, o.level, if K.out(o) then "out" else "in the hospital"))
end
log("Opps 1.1 loaded" .. (if OPT.testing then " (testing: Ctrl+9 opens the app)" else ""))
