--!nocheck
-- What you carry in ZoeLife: dirty money, and the four drugs. A script and ZoeLife pass notes through a
-- number the game keeps on you (a "decorator"): the script writes what it wants, ZoeLife writes back
-- what moved, and the number is put back. Needs the ZoeLife that listens for it; without it every
-- answer is nil and nothing changes. More than one script may use it: each waits for its turn.
local N = { ok = nil, ALL = 0xFFFFFF }
local KEYS = { 0xB2FB8322, 0x8966D371, 0x46AC052A }
local TAGS = { [0x5A] = true, [0x5B] = true, [0x61] = true, [0x62] = true, [0x63] = true, [0x69] = true, [0x6A] = true, [0x6B] = true }
local WAIT_S, LOST_S = 3, 4
local line, cur, key, me, now, busy_s, clock = {}, nil, nil, nil, 0.0, 0.0, 0.0

local function int(v)
	return if v >= 0x80000000 then v - 0x100000000 else v
end
local function get(k)
	local ok, v = pcall(vise.native.call, "DECORATOR::DECOR_GET_INT", "h,i32->i32", me, int(k))
	return if ok and type(v) == "number" then v % 0x100000000 else nil
end
local function put(v, k)
	return pcall(vise.native.call, "DECORATOR::DECOR_SET_INT", "h,i32,i32->b", me, int(k), int(v))
end
local function is_note(v)
	return TAGS[v // 0x1000000] == true
end
-- The name whose number stays. Never over a note that is under way.
local function pick()
	for _, k in KEYS do
		local was = get(k)
		if was ~= nil and is_note(was) then
			return false
		end
		if was ~= nil and put(77, k) then
			local back = get(k)
			put(was, k)
			if back == 77 then
				key = k
				return true
			end
		end
	end
	return false
end
local function finish(r, n)
	if r.done ~= nil then
		r.done(n)
	end
end
-- done(n): how much really moved, or nil when ZoeLife did not answer (then nothing moved).
function N.read(done)
	table.insert(line, { ask = 0x61000000, say = 0x69, done = done })
end
function N.take(n, done)
	table.insert(line, { ask = 0x62000000 + math.clamp(math.floor(n), 0, N.ALL), say = 0x6A, done = done })
end
function N.add(n, done)
	table.insert(line, { ask = 0x63000000 + math.clamp(math.floor(n), 0, N.ALL), say = 0x6B, done = done })
end
-- p: 1 weed, 2 lean, 3 meth, 4 coke.
function N.take_drug(p, n, done)
	table.insert(line, { ask = 0x5A200000 + (p - 1) * 0x40000 + math.clamp(math.floor(n), 0, 0x3FFF), say = 0x5B, drug = true, done = done })
end
function N.add_drug(p, n, done)
	table.insert(line, { ask = 0x5A100000 + (p - 1) * 0x40000 + math.clamp(math.floor(n), 0, 0x3FFF), say = 0x5B, drug = true, done = done })
end
function N.busy()
	return cur ~= nil or #line > 0
end
-- Every tick, with the player.
function N.tick(dt, player)
	now += dt
	if player ~= me then
		-- Another body: what was asked of the old one is not coming.
		local r = cur
		me, cur = player, nil
		if r ~= nil then
			N.ok = false
			finish(r, nil)
		end
	end
	if me == nil then
		return
	end
	if cur ~= nil then
		local r, v = cur, get(key)
		if v ~= nil and v // 0x1000000 == r.say and (not r.drug or v // 0x40000 % 0x40 == r.ask // 0x40000 % 0x40) then
			cur = nil
			put(r.was, key)
			N.ok = true
			finish(r, if r.drug then v % 0x40000 else v % 0x1000000)
		elseif now - r.t > WAIT_S then
			cur = nil
			if v == r.ask then
				put(r.was, key)
			end
			N.ok = false
			finish(r, nil)
		end
		return
	end
	if #line == 0 then
		busy_s = 0
		return
	end
	if key == nil and not pick() then
		clock += dt
		if clock > LOST_S then
			clock, N.ok = 0, false
			finish(table.remove(line, 1), nil)
		end
		return
	end
	clock = 0
	local was = get(key)
	if was == nil then
		N.ok = false
		return finish(table.remove(line, 1), nil)
	end
	if is_note(was) then
		-- Another script's turn. A note nobody picks up any more is thrown away.
		busy_s += dt
		if busy_s < LOST_S then
			return
		end
		was = 0
	end
	busy_s = 0
	local r = table.remove(line, 1)
	r.was, r.t = was, now
	put(r.ask, key)
	cur = r
end
-- Before the script goes.
function N.drop()
	if cur ~= nil and key ~= nil and me ~= nil and get(key) == cur.ask then
		put(cur.was, key)
	end
	cur, line = nil, {}
end
return N
