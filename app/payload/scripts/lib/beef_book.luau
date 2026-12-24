--!nocheck
-- Beef: who your opps are, what they have of yours, and how it goes on. Time is the time you play.
local B = require("beef_base")
local R = require("beef_ride")
local K = { opps = {}, played = 0.0, max = 4, die = 0.08, lost = nil, mutuals = {} }
local dirty, save_in = false, 0.0

local function hist(o, what)
	table.insert(o.hist, 1, { t = math.floor(K.played), w = what })
	while #o.hist > 6 do
		table.remove(o.hist)
	end
end
K.hist = hist
function K.save()
	dirty = false
	save_in = 60
	local list = {}
	for _, o in K.opps do
		table.insert(list, { gang = o.gang, model = o.model, name = o.name, level = o.level, car = o.car, why = o.why, at = o.at,
			spot = o.spot, back = o.back, rest = o.rest, seen = o.seen, cash = o.cash, guns = o.guns, price = o.price, no = o.no,
			drops = o.drops, losses = o.losses, hist = o.hist, fit = o.fit, shot = o.shot,
			doc = o.doc, ig = o.ig, ride = o.ride, drop = o.drop, whip = o.whip, whip_spot = o.whip_spot, tracker = o.tracker, whip_t = o.whip_t, build = o.build, own = o.own, pack = o.pack, dirty = o.dirty })
	end
	local ok, err = pcall(vise.storage.set, "book", { v = 2, played = math.floor(K.played), opps = list, mutuals = K.mutuals })
	if not ok then
		B.log("could not save: " .. tostring(err))
	end
end
local function num(v, other)
	return if type(v) == "number" and v == v then v else other
end
-- People you both know. How far to trust one is his business.
local MUTUALS = { "Dre", "Mello", "Tay", "Fatz", "Rico", "Jojo", "Lil Man", "Pops", "Cash", "Murph", "Skeet", "Bando" }
local function fill_mutuals()
	while #K.mutuals < 3 do
		local n = MUTUALS[math.random(#MUTUALS)]
		local taken = false
		for _, m in K.mutuals do
			taken = taken or m.name == n
		end
		for _, o in K.opps do
			taken = taken or o.name == n
		end
		if not taken then
			table.insert(K.mutuals, { name = n, trust = 0.2 + math.random(0, 80) / 100, next = 0 })
		end
	end
end
K.fill_mutuals = fill_mutuals
-- He set you up: no mutual of yours any more, and your opp if the list has room.
function K.turned(name)
	for i, m in K.mutuals do
		if m.name == name then
			table.remove(K.mutuals, i)
			break
		end
	end
	local o = nil
	if K.free() then
		o = K.make("No set", nil, "He set you up", 2)
		o.name = name
		K.add(o)
	end
	fill_mutuals()
	K.save()
	return o
end
local function clean_pack(p)
	if type(p) ~= "table" then
		return nil
	end
	local t, n = { 0, 0, 0, 0 }, 0
	for i = 1, 4 do
		t[i] = math.clamp(math.floor(num(p[i], 0)), 0, 10000)
		n += t[i]
	end
	return if n > 0 then t else nil
end
function K.load()
	local kept = vise.storage.get("book")
	if type(kept) ~= "table" then
		-- Beef 0.1 kept them its own way.
		local old = vise.storage.get("opps")
		if type(old) == "table" then
			for _, o in old do
				if type(o) == "table" and B.GANGS[o.gang] ~= nil then
					K.new(o.gang, o.model, "from before", math.clamp(num(o.rank, 1), 1, 4))
				end
			end
		end
		return
	end
	K.played = num(kept.played, 0)
	for _, m in if type(kept.mutuals) == "table" then kept.mutuals else {} do
		if type(m) == "table" and type(m.name) == "string" and #K.mutuals < 3 then
			table.insert(K.mutuals, { name = m.name, trust = num(m.trust, 0.5), next = num(m.next, 0) })
		end
	end
	for _, o in if type(kept.opps) == "table" then kept.opps else {} do
		if type(o) == "table" and B.GANGS[o.gang] ~= nil and #K.opps < K.max then
			local guns, h = {}, {}
			for _, g in if type(o.guns) == "table" then o.guns else {} do
				if B.GUNS[g] ~= nil then
					table.insert(guns, g)
				end
			end
			for _, e in if type(o.hist) == "table" then o.hist else {} do
				if type(e) == "table" and type(e.w) == "string" then
					table.insert(h, { t = num(e.t, 0), w = e.w })
				end
			end
			local ws = if type(o.whip_spot) == "number" and B.SPOTS[o.gang][o.whip_spot] ~= nil then o.whip_spot else 1
			table.insert(K.opps, {
				gang = o.gang, model = if B.GANG_OF[o.model] ~= nil or table.find(B.GANGS[o.gang].people, o.model) then o.model else B.GANGS[o.gang].people[1],
				name = if type(o.name) == "string" then o.name else "Somebody", level = math.clamp(math.floor(num(o.level, 1)), 1, 5),
				car = math.clamp(math.floor(num(o.car, 1)), 1, #B.CARS), why = if type(o.why) == "string" then o.why else "", at = num(o.at, 0),
				spot = math.clamp(math.floor(num(o.spot, 1)), 1, #B.SPOTS[o.gang]), back = num(o.back, 0), rest = num(o.rest, 0),
				seen = num(o.seen, 0), cash = math.max(0, math.floor(num(o.cash, 0))), guns = guns, price = num(o.price, 0), no = num(o.no, 0),
				drops = num(o.drops, 0), losses = num(o.losses, 0), hist = h,
				fit = if type(o.fit) == "string" then string.sub(o.fit, 1, 160) else nil, whip = if type(o.whip) == "string" and string.match(o.whip, "^0x%x+$") then o.whip else nil, whip_spot = ws, tracker = o.tracker == true, whip_t = num(o.whip_t, 0), build = R.clean(o.build), own = o.own == true, pack = clean_pack(o.pack), dirty = math.max(0, math.floor(num(o.dirty, 0))),
				shot = o.shot == true, doc = o.doc == true, ig = num(o.ig, 0), ride = num(o.ride, 0),
				drop = if type(o.drop) == "table" and type(o.drop.till) == "number" and type(o.drop.r) == "number" and B.SPOTS[o.gang][o.drop.spot] ~= nil then o.drop else nil,
			})
		end
	end
end
function K.free()
	return #K.opps < K.max
end
function K.has(o)
	return table.find(K.opps, o) ~= nil
end
local function new_name(gang)
	local list = B.NAMES[gang] or B.NAMES.any
	for _ = 1, 20 do
		local n = list[math.random(#list)]
		local taken = false
		for _, o in K.opps do
			taken = taken or o.name == n
		end
		if not taken then
			return n
		end
	end
	return "Nobody"
end
-- A face nobody else on the list has, if the gang has one left.
function K.face(gang)
	local left = {}
	for _, m in B.GANGS[gang].people do
		local taken = false
		for _, o in K.opps do
			taken = taken or o.model == m
		end
		if not taken then
			table.insert(left, m)
		end
	end
	local all = B.GANGS[gang].people
	return if #left > 0 then left[math.random(#left)] else all[math.random(#all)]
end
-- Somebody, not on the list yet.
function K.make(gang, model, why, level)
	local o = { gang = gang, model = if B.GANG_OF[model] == gang then model else K.face(gang), name = new_name(gang),
		level = math.clamp(level or 1, 1, 5), car = math.random(#B.CARS), why = why, at = math.floor(K.played), spot = math.random(#B.SPOTS[gang]),
		back = 0, rest = 0, seen = K.played, cash = 0, guns = {}, price = 0, no = 0, drops = 0, losses = 0, ig = 0, ride = 0, hist = {} }
	hist(o, why)
	return o
end
function K.add(o)
	table.insert(K.opps, o)
	K.save()
	B.log(string.format("new opp: %s, %s, level %d (%s), %d in all", o.name, o.gang, o.level, o.why, #K.opps))
	return o
end
function K.new(gang, model, why, level)
	if not K.free() or B.GANGS[gang] == nil then
		return nil
	end
	return K.add(K.make(gang, model, why, level))
end
function K.over(o, why)
	local i = table.find(K.opps, o)
	if i ~= nil then
		table.remove(K.opps, i)
		K.save()
		B.log(o.name .. ": over, " .. why)
	end
end
function K.wipe()
	K.opps = {}
	K.save()
end
function K.level(o)
	return B.LEVELS[o.level]
end
function K.out(o)
	return o.back <= K.played
end
function K.can_slide_on_you(o)
	return K.out(o) and o.rest <= K.played
end
-- Who he brings: from level 4 some of the gang's own guards.
function K.crew_look(o)
	local g = B.GANGS[o.gang]
	if o.level >= 4 and g.guard ~= nil and math.random() < 0.6 then
		return g.guard
	end
	return g.people[math.random(#g.people)]
end
function K.gun(o)
	return K.level(o).gun
end
-- You dropped him. dead: he is really dead, not only out cold. crew: how many of his went with him.
-- bad: he is so hurt that only the hospital will do. True: it is over for good. And where he went:
-- "hospital", "doc" (his people's own) or "away" (he got up and lays low).
function K.dropped(o, dead, crew, bad)
	o.drops += 1
	o.seen, o.no, o.drop = K.played, 0, nil
	if dead and o.level >= 5 then
		K.over(o, "dead for good")
		return true
	end
	if not dead and not bad then
		local r = math.random()
		if r < 0.3 then
			K.doctor(o, 12 + 5 * math.min(crew, 3), "You left him laid out")
			return false, "doc"
		elseif r < 0.55 then
			o.rest = K.played + (20 + math.random() * 25) * 60
			hist(o, "You left him laid out" .. (if crew > 0 then " + " .. crew .. " of his" else ""))
			K.save()
			B.log(o.name .. " got up and lays low")
			return false, "away"
		end
	end
	local minutes = (if dead then 60 else 20) + 10 * math.min(crew, 3)
	o.back = K.played + minutes * 60
	o.rest = 0
	o.shot = dead
	hist(o, (if dead then "You dropped him" else "You left him laid out") .. (if crew > 0 then " + " .. crew .. " of his" else ""))
	K.save()
	B.log(string.format("%s is in the hospital for %d minutes", o.name, minutes))
	return false, "hospital"
end
-- His gang has somebody for that: not as long as the hospital.
function K.doctor(o, minutes, what)
	o.back, o.doc, o.shot, o.rest, o.drop = K.played + minutes * 60, true, false, 0, nil
	hist(o, what)
	K.save()
	B.log(string.format("%s is with his gang's doctor for %d minutes", o.name, minutes))
end
function K.got_you(o)
	o.losses += 1
	o.drop = nil
	o.seen = K.played
	o.level = math.min(5, o.level + 1)
	hist(o, "He dropped you")
	if math.random() < 0.35 then
		o.rest = K.played + (2 + math.random() * 3) * 3600
		B.log(o.name .. " lets it rest for now")
	end
	K.save()
	B.log(string.format("%s got you: level %d now", o.name, o.level))
end
function K.missed(o, what)
	o.seen = K.played
	hist(o, what)
	K.save()
end
function K.hold(o, cash, guns)
	o.cash += cash
	for _, g in guns do
		table.insert(o.guns, g)
	end
	K.save()
end
function K.unhold(o)
	local cash, guns = o.cash, o.guns
	o.cash, o.guns = 0, {}
	K.save()
	return cash, guns
end
-- ---- Paying him off -------
function K.ask(o)
	if o.price <= 0 then
		o.price = math.floor((1200 + 1300 * (o.level - 1) ^ 1.6 + 600 * o.drops) / 50) * 50
		K.save()
	end
	return o.price
end
-- What he says to it: "yes", "more" (the price went up) or "no" (do not ask for a while).
function K.offer(o)
	local r = math.random()
	local pay = K.ask(o)
	if B.money(B.WALLET, 0) + math.max(0, B.money(B.BANK, 0)) < pay then
		return "broke"
	end
	if r < 0.45 then
		local got = B.take(B.WALLET, pay)
		got += B.take(B.BANK, pay - got)
		if got < pay then
			B.money(B.WALLET, got)
			return "broke"
		end
		K.over(o, string.format("paid $%d", pay))
		return "yes"
	elseif r < 0.75 then
		o.price = math.floor(pay * (1.3 + math.random() * 0.5) / 50) * 50
		hist(o, "He raised the price")
		K.save()
		return "more"
	end
	o.no = K.played + 3600
	hist(o, "He turned your money down")
	K.save()
	return "no"
end
-- Time goes by. Returns the one who just got out, if one did.
function K.tick(dt)
	K.played += dt
	save_in -= dt
	local who = nil
	for i = #K.opps, 1, -1 do
		local o = K.opps[i]
		if o.back > 0 and o.back <= K.played and o.shot and o.cash <= 0 and #o.guns == 0 and math.random() < K.die then
			-- Not if he still has your stuff.
			K.over(o, "died in the hospital")
			if K.lost ~= nil then
				K.lost(o)
			end
		elseif o.back > 0 and o.back <= K.played then
			o.back, o.shot = 0, false
			-- From a doctor he does not always come back harder.
			if not o.doc or math.random() < 0.5 then
				o.level = math.min(5, o.level + 1)
			end
			o.seen = K.played
			hist(o, if o.doc then "Patched up, back outside" else "Out the hospital")
			o.from_doc, o.doc = o.doc, false
			dirty = true
			who = o
			B.log(string.format("%s is out of the hospital, level %d", o.name, o.level))
		elseif o.back <= 0 and K.played - o.seen > 4 * 3600 then
			-- You have been ducking each other: he gets his weight up.
			o.seen = K.played
			if o.level < 5 then
				o.level += 1
				hist(o, "Got his weight up")
				dirty = true
				B.log(string.format("%s got stronger: level %d", o.name, o.level))
			end
		end
	end
	if dirty or save_in <= 0 then
		if #K.opps > 0 or dirty then
			K.save()
		else
			save_in = 60
		end
	end
	return who
end

return K
