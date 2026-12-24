--!strict
-- I'm Bleeding 0.6: getting shot stays with you.
--
-- Your health does not come back by itself. A bad gunshot leaves you bleeding,
-- and you have about three minutes before it kills you. Zombix stops it, but it
-- and food only bring you back to 65% of your own full health: the rest takes a
-- sleep in a safehouse bed. Adrenaline
-- does not: it only buys you time. Punches make you bleed a little: it stops
-- by itself and never kills you. Falls and car crashes don't. Off in missions.
-- No buttons, nothing on the screen but a message when something changes.
--
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	-- Health that comes back for free (0 = none, 1 = the game's own).
	free_healing = 0.0,
	-- A bad hit: gunshots took this part of your full health within 4 seconds...
	bad_hit = 0.25,
	-- ... or a gunshot left you with less than this part of it.
	bad_below = 0.35,
	-- Seconds from a bad hit until you bleed out.
	bleed_out_s = 180,
	-- Healing this part of your full health at once stops the bleeding.
	heal_stops = 0.10,
	-- Healing brings you back to this part of your full health until you sleep.
	heal_to = 0.65,
	-- Punches: this part of what one took bleeds out after it (0 = none), never
	-- more than punch_most of your full health, and never below punch_floor.
	punch_bleed = 0.5,
	punch_most = 0.12,
	punch_floor = 0.15,
}

local TAG = "hurt: "
local POLL_S = 0.1
local SLEPT_MIN = 20 -- in-game minutes the clock jumps at once when you sleep
local ZERO = string.rep("\0", 16)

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
local function say(title: string, body: string)
	local shown = pcall(vise.gameui.notice :: any, "card", title, body, nil, 6)
	log(title .. ": " .. body .. (if shown then "" else " (could not be shown)"))
end

local me: any = nil
local now = 0.0
local since = 0.0
local hp, max = -1, 0 -- as last seen; -1 = not seen yet
local max_moved = -100.0 -- when your full health last changed (adrenaline)
local shots: { { t: number, lost: number } } = {}
local gain, gain_t = 0, 0.0
local bleeding = false
local punch, punch_owed = 0.0, 0.0 -- health a beating still takes
local fists = false -- what hurt you last was a fist
local rate, owed = 0.0, 0.0 -- health a second, and what has not been taken yet
local warned = false
local held = 0 -- lost, but not taken yet: your phone is out
local mine, mine_t = 0, 0.0 -- health the bleeding took that has not shown up yet
local bullets = 0
-- A boost (adrenaline): what you had before it, your full health then, and when.
local boost: { from: number, base: number, t: number }? = nil
local clock, clock_t = -1, -100.0 -- the game's clock in minutes
local jumped_t = -100.0 -- when it last jumped
local rested = true -- nothing left that only sleep can fix
local told_t = -1000.0
local held_log_t, heal_log_t = -100.0, -100.0 -- at most one such line in the log every few seconds
local recharge_t, mission_t = -100.0, -100.0
local off, given_back = false, false -- in a mission, and healing given back for it

local function full(): number
	return math.max(max, 1)
end
local function stop(why: string, tell: boolean)
	if bleeding then
		bleeding = false
		log("bleeding stopped: " .. why)
		if tell then
			told_t = now
			say("BLEEDING STOPPED", "You're patched up for now. Sleep to heal all the way.")
		end
	end
	owed, warned = 0, false
	punch, punch_owed = 0, 0
	held = 0
end
local function forget()
	hp, bullets = -1, 0
	table.clear(shots)
	gain = 0
	owed, mine = 0, 0
	punch, punch_owed = 0, 0
	boost, clock, jumped_t, rested = nil, -1, -100, true
end

local function free_healing(amount: number)
	local ok, why = call("PED::_SET_HEALTH_RECHARGE_MULTIPLIER", "h,f32->", me, amount)
	if not ok then
		log("free healing could not be changed: " .. tostring(why))
	end
end

-- What just hurt you. Each check is in the log, so it can be tuned.
local function was_gunshot(lost: number): boolean
	local by_ped = yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_PED", "h->b", me)
	local by_car = yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ANY_VEHICLE", "h->b", me)
	local fist = yes("PED::IS_PED_IN_MELEE_COMBAT", "h->b", me)
	local count = number_of("MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY", "h,b,b->i32", me, false, false)
	local bullet = count > bullets
	bullets = count
	call("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", me)
	local gun = bullet or (by_ped and not by_car and not fist)
	fists = not gun and by_ped and fist and not by_car
	-- For the self-defense script: somebody hit you.
	if by_ped and not by_car then
		pcall(vise.events.emit :: any, "hurt_hit", { gun = gun, fist = fists, lost = lost })
	end
	log(string.format("lost %d, now %d of %d: %s (person %s, car %s, fist fight %s, bullets %d)",
		lost, hp, max, if gun then "gunshot" else "not a gunshot", tostring(by_ped), tostring(by_car), tostring(fist), count))
	return gun
end

local function shot(lost: number)
	table.insert(shots, { t = now, lost = lost })
	local total = 0
	for i = #shots, 1, -1 do
		if now - shots[i].t > 4 then
			table.remove(shots, i)
		else
			total += shots[i].lost
		end
	end
	if total < full() * SETTINGS.bad_hit and hp >= full() * SETTINGS.bad_below then
		return
	end
	local want = hp / math.max(SETTINGS.bleed_out_s, 1)
	if not bleeding then
		bleeding, warned, owed, rate = true, false, 0, want
		log(string.format("bleeding: %d left, %.2f a second", hp, rate))
		say("YOU'RE BLEEDING", "Take a Zombix before you bleed out.")
	else
		rate = math.max(rate, want)
	end
end

-- Losing health makes the game put your phone away. While it is out the bleeding
-- adds up, and you lose it when the phone goes away, or when it would kill you.
local function phone_out(): boolean
	local g = vise.gameui :: any
	if type(g) ~= "table" or type(g.phone) ~= "table" or type(g.phone.is_open) ~= "function" then
		return false
	end
	local ok, v = pcall(g.phone.is_open)
	return ok and v == true
end
local function lose(now_lost: number)
	held += now_lost
	if held <= 0 or (held < hp and phone_out()) then
		return
	end
	local take = held
	held = 0
	local left = math.max(hp - take, 0)
	if left == 0 then
		log("bled out")
	end
	local ok, why = call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", me, left, ZERO, false, false)
	if not ok then
		log("bleeding switched off: " .. tostring(why))
		bleeding = false
		punch = 0
		return
	end
	-- It may show up a moment later: not to be taken for another hit.
	mine += take
	mine_t = now
	if bleeding and not warned and left > 0 and left < full() * 0.15 then
		warned = true
		say("BLEEDING OUT", "You don't have long.")
	end
end

local function bleed(step: number)
	owed += rate * step
	local take = math.floor(owed)
	if take >= 1 then
		owed -= take
		lose(take)
	end
end

-- About 3% of your full health every 10 seconds, until it is all out.
local function punch_bleed(step: number)
	local part = math.min(full() * 0.003 * step, punch)
	punch -= part
	punch_owed += part
	if punch <= 0 then
		punch = 0
	end
	if punch_owed >= 1 then
		punch_owed -= 1
		if hp - held - 1 >= full() * SETTINGS.punch_floor then
			lose(1)
		else
			punch, punch_owed = 0, 0
		end
	end
end

-- ---- Healing only goes so far until you sleep ----
local function set_health(to: number): boolean
	local ok, why = call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", me, to, ZERO, false, false)
	if not ok then
		log("health could not be set: " .. tostring(why))
	end
	return ok
end
-- Back to what healing may reach, never under what you had before it.
local function hold_back(had: number)
	local most = math.max(math.floor(full() * SETTINGS.heal_to), had)
	if hp > most and set_health(most) then
		mine += hp - most
		mine_t = now
		if now - held_log_t > 3 then
			log(string.format("healing held at %d of %d (the game gave %d)", most, max, hp))
		end
		held_log_t = now
		hp = most
		rested = false
	end
end
local function sleep()
	log(string.format("slept: from %d to %d", hp, max))
	stop("slept", false)
	boost = nil
	if hp < max and set_health(max) then
		hp = max
	end
	if not rested then
		say("RESTED", "You slept it off. You're all healed up.")
	end
	rested = true
end
-- Sleeping is the clock jumping while you are indoors and on foot.
local function look_at_clock()
	local okh, h = call("CLOCK::GET_CLOCK_HOURS", "->i32")
	local okm, m = call("CLOCK::GET_CLOCK_MINUTES", "->i32")
	if not okh or not okm or type(h) ~= "number" or type(m) ~= "number" then
		return
	end
	local at = h * 60 + m
	local by = if clock >= 0 then (at - clock) % 1440 else 0
	clock = at
	-- Nearly a whole day on is the clock going back a little.
	if by < SLEPT_MIN or by > 1430 then
		return
	end
	local indoors = number_of("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", me) > 0
	local driving = yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false)
	log(string.format("the clock jumped %d minutes (indoors %s, in a car %s)", by, tostring(indoors), tostring(driving)))
	if indoors and not driving then
		sleep()
	elseif not driving then
		jumped_t = now
	end
end

vise.on_tick(function(dt: number)
	now += dt
	since += dt
	if since < POLL_S then
		return
	end
	local step = math.min(since, 1)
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
		forget()
		stop("you are someone else now", false)
		recharge_t = -100
		call("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", me)
	end
	if yes("ENTITY::IS_ENTITY_DEAD", "h->b", me) then
		stop("you died", false)
		forget()
		recharge_t = -100
		return
	end
	if now - mission_t >= 1 then
		mission_t = now
		local m = yes("VISE::_IS_MISSION_ACTIVE", "->b")
		if m ~= off then
			off = m
			log(if m then "in a mission: off" else "not in a mission: on")
			recharge_t = -100
			if m then
				stop("a mission started", false)
			end
			forget()
		end
	end
	-- Set again now and then: the game puts its own back.
	if now - recharge_t >= 2 and not (off and given_back) then
		recharge_t = now
		given_back = off
		if off then
			call("PED::_RESET_HEALTH_RECHARGE_FOR_PED", "h->", me)
		else
			free_healing(SETTINGS.free_healing)
		end
	end
	if off then
		return
	end

	local okh, h = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", me)
	local okm, m = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h,b->i32", me, false)
	if not okh or not okm or type(h) ~= "number" or type(m) ~= "number" or h <= 0 or m <= 0 then
		return
	end
	if hp < 0 then
		hp, max = h, m
		bullets = number_of("MISC::_GET_NUMBER_OF_BULLETS_IMPACTED_ENTITY", "h,b,b->i32", me, false, false)
		log(string.format("you have %d of %d health", hp, max))
		return
	end
	if m ~= max then
		log(string.format("full health went from %d to %d, health from %d to %d", max, m, hp, h))
		if m > max and boost == nil then
			boost = { from = hp, base = max, t = now }
		end
		max_moved, max = now, m
	end
	local before = hp
	hp = h
	if now - mine_t > 1.5 then
		mine = 0
	end
	if h < before then
		rested = false
		local own = math.min(before - h, mine)
		mine -= own
		local lost = before - h - own
		-- A boost running out takes health away too.
		if lost >= 2 and now - max_moved > 0.5 then
			if was_gunshot(lost) then
				shot(lost)
			elseif fists then
				punch = math.min(punch + lost * SETTINGS.punch_bleed, full() * SETTINGS.punch_most)
			end
		end
	elseif h > before then
		-- Only a quick rise counts, not a slow trickle.
		if now - gain_t > 3 then
			gain, gain_t = 0, now
		end
		gain += h - before
		if gain >= full() * SETTINGS.heal_stops then
			local boosted = now - max_moved < 2 or h > max
			if now - heal_log_t > 3 then
				log(string.format("healed %d, now %d of %d%s", gain, h, max, if boosted then " (a boost)" else ""))
			end
			heal_log_t = now
			gain = 0
			if boosted then
				if boost == nil then
					boost = { from = before, base = max, t = now }
				end
			elseif now - jumped_t < 10 and h >= max * 0.9 then
				-- The clock jumped just before this: it was sleep.
				jumped_t = -100
				sleep()
				return
			else
				punch, punch_owed = 0, 0
				stop("healed", true)
				if h > full() * SETTINGS.heal_to and now - told_t > 60 then
					told_t = now
					say("PATCHED UP", "That's the best you'll feel until you sleep.")
				end
			end
		end
		if boost == nil and h <= max then
			hold_back(before)
		elseif boost ~= nil and h <= max then
			-- Food can stretch your full health and fill all of it: the bigger bar is yours, the
			-- healing is held like any other. Adrenaline only adds what it stretches: left alone.
			if now - max_moved < 2 then
				if hp > boost.from + (max - boost.base) + 2 then
					hold_back(boost.from)
				end
			elseif h - before > 2 then
				hold_back(before)
			end
		end
	end
	if boost ~= nil and now - boost.t > 2 then
		if max <= boost.base and hp <= max then
			local from = boost.from
			boost = nil
			log("the boost is over")
			hold_back(from)
		elseif now - boost.t > 240 then
			boost = nil -- not a boost: you simply have more health now
		end
	end
	-- After what this look saw: sleep undoes what was held back.
	if now - clock_t >= 1 then
		clock_t = now
		look_at_clock()
	end
	if held > 0 then
		lose(0)
	end
	if bleeding then
		bleed(step)
	elseif punch > 0 then
		punch_bleed(step)
	end
end)

vise.on_unload(function()
	if me ~= nil then
		call("PED::_RESET_HEALTH_RECHARGE_FOR_PED", "h->", me)
	end
end)

log("I'm Bleeding 0.6 loaded")
