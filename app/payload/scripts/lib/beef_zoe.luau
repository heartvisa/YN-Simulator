--!nocheck
-- Beef: what you carry in ZoeLife. The two pass notes through a number the game keeps on you
-- (a "decorator": the game's way to hang a number with a name on somebody): 0x5A asks, ZoeLife answers with
-- 0x5B in the same spot, and then the number is put back. Without the ZoeLife that listens for it
-- nothing here does anything.
local B = require("beef_base")
local Z = { on = true, ok = nil, have = { 0, 0, 0, 0 }, sold = nil }
local call, log = B.call, B.log
Z.NAMES = { "weed", "lean", "meth", "coke" }
local WORTH = { 47, 115, 185, 225 } -- what one goes for on the corner
local ASK, SAID = 0x5A, 0x5B
local OURS = { [0x61] = true, [0x62] = true, [0x63] = true, [0x69] = true, [0x6A] = true, [0x6B] = true }
local waiting = 0.0
local N = require("zoe_notes")
Z.dirty = 0 -- dirty money on you, as last read
local ADD, TAKE, READ = 1, 2, 3
local line, now_, turn, next_read, seen, missed, quiet_t = {}, nil, 1, 0.0, {}, 0, {}

-- Our own name ("beef_zoelife") first; else one of two the game only hangs on cars.
local KEYS = { 0xB2FB8322, 0x8966D371, 0x46AC052A }
local key = nil
local function int(v)
	return if v >= 0x80000000 then v - 0x100000000 else v
end
local function get(k)
	local ok, v = call("DECORATOR::DECOR_GET_INT", "h,i32->i32", B.me, int(k or key))
	return if ok and type(v) == "number" then v % 0x100000000 else nil
end
local function put(v, k)
	return call("DECORATOR::DECOR_SET_INT", "h,i32,i32->b", B.me, int(k or key), int(v))
end
local function pick()
	local said = {}
	call("DECORATOR::DECOR_REGISTER", "i32,i32->", int(KEYS[1]), 3)
	for i, k in KEYS do
		local was = get(k)
		local ok = was ~= nil and put(77, k)
		local back = get(k)
		if ok then
			put(was, k)
		end
		if back == 77 then
			key = k
			log("ZoeLife: the notes go by name " .. i)
			return true
		end
		table.insert(said, tostring(was) .. "/" .. tostring(back))
	end
	log("ZoeLife: no number stays (" .. table.concat(said, " ") .. "), so the two stay apart")
	Z.ok = false
	return false
end
local function ask(op, p, q, done)
	table.insert(line, { op = op, p = p, q = math.clamp(math.floor(q), 0, 0x3FFF), done = done })
end
local function start(r)
	if key == nil and not pick() then
		return
	end
	local was = get()
	if was == nil then
		Z.ok = false
		return log("ZoeLife: that number can not be read, so the two stay apart")
	end
	-- Another script (the safe, the robbery, Broke Mode) is at it: its turn first.
	if OURS[was // 0x1000000] and B.now - waiting < 4 then
		table.insert(line, 1, r)
		return
	end
	waiting = B.now
	r.was = if OURS[was // 0x1000000] or was // 0x1000000 == ASK or was // 0x1000000 == SAID or was >= 0x80000000 then 0 else was
	r.sent = ASK * 0x1000000 + r.op * 0x100000 + (r.p - 1) * 0x40000 + r.q
	r.t = B.now
	if not put(r.sent) then
		Z.ok = false
		return log("ZoeLife: that number can not be set, so the two stay apart")
	end
	local back = get()
	if back ~= r.sent and (back == nil or back // 0x1000000 ~= SAID) then
		put(r.was)
		Z.ok = false
		return log("ZoeLife: the number does not stay (" .. tostring(back) .. "), so the two stay apart")
	end
	now_ = r
end
local function answer(r, v)
	local n, p = v % 0x40000, r.p
	if r.op == READ then
		-- Less than before without us taking it: you sold some.
		local before = seen[p]
		if before ~= nil and n < before and before - n <= 10 and B.now > (quiet_t[p] or 0) and Z.sold ~= nil then
			Z.sold(p, before - n)
		end
		Z.have[p] = n
	elseif r.op == ADD then
		Z.have[p] = n
	else
		Z.have[p] = math.max(0, Z.have[p] - n)
	end
	seen[p] = Z.have[p]
	if r.done ~= nil then
		r.done(n)
	end
end
-- Every look.
function Z.tick()
	if not Z.on or Z.ok == false or B.me == nil then
		return
	end
	if now_ ~= nil then
		local v = get()
		if v ~= nil and v // 0x1000000 == SAID and v // 0x40000 % 0x40 == now_.sent // 0x40000 % 0x40 then
			local r = now_
			now_ = nil
			put(r.was)
			missed = 0
			if Z.ok == nil then
				Z.ok = true
				log("ZoeLife answers: the two are together")
			end
			answer(r, v)
		elseif B.now - now_.t > 3 then
			local r = now_
			now_ = nil
			put(r.was)
			missed += 1
			-- It may have its menu up. Never ask twice for something that changes what you have.
			-- It also says nothing while it thinks the game is paused, which it does from every
			-- start until you have run a few steps. So keep asking, only less often.
			if r.op == READ and Z.ok == nil then
				if missed == 4 then
					log("ZoeLife does not answer yet, still asking")
				elseif missed == 60 then
					Z.silent = true
					log("ZoeLife does not answer (the old one, or it is off)")
				end
				next_read = B.now + (if missed < 20 then 3 elseif missed < 60 then 12 else 60)
			elseif r.op ~= READ then
				log("ZoeLife did not answer: " .. r.op .. " of " .. r.q .. " is left out")
				if r.done ~= nil then
					r.done(0)
				end
			end
		end
	elseif N.busy() then
		return
	elseif #line > 0 then
		start(table.remove(line, 1))
	elseif B.now >= next_read then
		next_read = B.now + 2.5
		ask(READ, turn, 0)
		turn = turn % 4 + 1
		if turn == 1 and Z.ok == true then
			Z.read_dirty()
		end
	end
end
function Z.read_dirty()
	N.read(function(n)
		Z.dirty = n or Z.dirty
	end)
end
-- All of your dirty money; done(how much).
function Z.take_dirty(done)
	N.take(N.ALL, function(n)
		Z.dirty = if n ~= nil then 0 else Z.dirty
		done(n or 0)
	end)
end
function Z.give_dirty(n)
	N.add(n, function(got)
		if got == nil then
			-- Not heard: asked again, it is yours.
			Z.give_dirty(n)
		else
			log("dirty money back: " .. got)
		end
	end)
end
function Z.notes(dt)
	if Z.on and Z.ok == true and B.me ~= nil and now_ == nil then
		N.tick(dt, B.me)
	end
end
-- Before you are gone, or the script is.
function Z.drop()
	N.drop()
	if now_ ~= nil and key ~= nil then
		put(now_.was)
		now_ = nil
	end
	line, seen = {}, {}
end
function Z.together()
	return Z.on and Z.ok == true
end
function Z.worth()
	local n = 0
	if Z.together() then
		for p, w in WORTH do
			n += Z.have[p] * w
		end
	end
	return n
end
function Z.give(p, n, done)
	quiet_t[p] = B.now + 8
	ask(ADD, p, n, done)
end
function Z.take(p, n, done)
	quiet_t[p] = B.now + 8
	ask(TAKE, p, n, done)
end
-- "12 weed, 3 coke"
function Z.words(pack)
	local l = {}
	for p = 1, 4 do
		if (pack[p] or 0) > 0 then
			table.insert(l, pack[p] .. " " .. Z.NAMES[p])
		end
	end
	return table.concat(l, ", ")
end
function Z.empty(pack)
	return pack == nil or (pack[1] or 0) + (pack[2] or 0) + (pack[3] or 0) + (pack[4] or 0) <= 0
end
-- What one of them has on him, by how big he is. Mostly weed; the hard stuff is a big one's.
function Z.his(level)
	local pack = { 0, 0, 0, 0 }
	if math.random() < 0.35 + 0.08 * level then
		pack[1] = math.random(2, 4 + 2 * level)
		if level >= 3 and math.random() < 0.5 then
			pack[2] = math.random(1, 3)
		end
		if level >= 4 and math.random() < 0.45 then
			pack[3] = math.random(1, 4)
		end
		if level >= 5 and math.random() < 0.5 then
			pack[4] = math.random(1, 4)
		end
	end
	return pack
end
return Z
