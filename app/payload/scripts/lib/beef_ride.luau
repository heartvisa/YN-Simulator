--!nocheck
-- Beef: how a car of yours is built (parts, rims, paint), read off it and put on another one of
-- its kind. In this game paint, rims, tint and plates are all parts ("mod items") of the car.
-- (What these calls take: VISE's and Kerosene's notes on the game.)
local B = require("beef_base")
local R = {}
local ITEMS, ADD = "0xA94B764BC661FD57", "0xF8D9720AB9633C40"
-- The game can keep a car's whole look itself, under a number, and put it on another one of its
-- kind (found by worldsmith by worldsmithh). It has room for about 50, so each is given back.
local KEEP, LOOK, FREE = "0xB06B500DCD937238", "0xDE70272384A816A7", "0x18E5C2204FFA7A1F"
local kept = {}
local out = buffer.create(64)
-- A list of parts (numbers), or nil when it can not be read.
function R.read(car)
	if type(vise.memory) ~= "table" or not B.exists(car) then
		return nil
	end
	buffer.fill(out, 0, 0)
	if not B.order(ITEMS, "h,buf->", car, out) then
		return nil
	end
	local lo, hi = buffer.readu32(out, 0), buffer.readu32(out, 4)
	if hi == 0 and lo < 0x10000 then
		return nil
	end
	local at = string.format("0x%08X%08X", hi, lo)
	local ok, head = pcall(vise.memory.read, at, 0x28)
	if not ok or head == nil or buffer.len(head) < 0x28 then
		return nil
	end
	local n = buffer.readu32(head, 0x10)
	if n == 0 or n > 256 then
		return nil
	end
	local ok2, all = pcall(vise.memory.read, at, 0x28 + n * 4)
	if not ok2 or all == nil or buffer.len(all) < 0x28 + n * 4 then
		return nil
	end
	local list, seen = {}, {}
	local function add(v)
		if type(v) == "number" and v ~= 0 and not seen[v] then
			seen[v] = true
			table.insert(list, v)
		end
	end
	for i = 0, n - 1 do
		add(buffer.readu32(all, 0x28 + i * 4))
	end
	return list
end
-- The whole look of a car, kept by the game: its number, or nil.
function R.keep(car)
	if not B.exists(car) then
		return nil
	end
	local ok, key = B.call(KEEP, "h,b->u32", car, true)
	if not ok or type(key) ~= "number" or key == 0 or key == 0xFFFFFFFF then
		B.log("the look of that car was not kept: " .. tostring(key))
		return nil
	end
	kept[key] = B.me
	return key
end
function R.look(car, key)
	if key == nil or kept[key] == nil then
		return false
	end
	local ok, v = B.call(LOOK, "h,u32->b", car, key)
	if not ok then
		B.log("the look did not go on: " .. tostring(v))
	end
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
-- Only ever one this script kept itself, since the game started: never one of yours.
function R.free(key)
	if key ~= nil and kept[key] ~= nil then
		kept[key] = nil
		B.order(FREE, "i32->", if key >= 0x80000000 then key - 0x100000000 else key)
	end
end
-- Gives back all that is in nobody's hands any more.
function R.sweep(used)
	for key, me in kept do
		if me ~= B.me then
			kept[key] = nil -- another game was loaded: not ours to touch
		elseif not used[key] then
			R.free(key)
		end
	end
end
-- As it was: the game's own way, else part by part.
function R.dress(car, key, list)
	if R.look(car, key) then
		return true
	end
	R.put(car, list)
	return false
end
function R.put(car, list)
	if type(list) ~= "table" then
		return
	end
	-- Only ever puts on. The list is not the whole car, and the body is a part too: taking off
	-- what is not in it leaves a car with no middle.
	local has = {}
	for _, v in R.read(car) or {} do
		has[v] = true
	end
	for _, v in list do
		if not has[v] then
			B.order(ADD, "h,u32,b->", car, v, false)
		end
	end
end
-- How many of these parts a car has.
function R.same(car, list)
	local now, n = R.read(car) or {}, 0
	for _, v in list do
		if table.find(now, v) then
			n += 1
		end
	end
	return n
end
function R.clean(list)
	local t = {}
	for _, v in if type(list) == "table" then list else {} do
		if type(v) == "number" and v > 0 and v < 0x100000000 and #t < 256 then
			table.insert(t, math.floor(v))
		end
	end
	return if #t > 0 then t else nil
end
return R
