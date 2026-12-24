--!nocheck
-- Beef: what the other beef files share (helpers, the gangs, guns, cars and places).
local B = { now = 0.0, me = nil, x = 0.0, y = 0.0, z = 0.0, driving = false, story = false }

B.NO_H = string.rep("\0", 16)
B.NO64 = "0x0000000000000000"
B.PISTOL, B.SMG, B.RIFLE, B.AK = 0x5875B5DC, 0x241C85A2, 0x298D4E30, 0x5DD5E66D
B.WALLET, B.BANK = 0x96F2DE61, 0x545AA73A

-- The street sets. people: who you meet; guard, leader: who a big one has with him.
B.GANGS = {
	["Cash City"] = { people = { "0x724ABB11BF7F968F" }, group = nil, color = { 92, 168, 98 } },
	["San4San"] = { people = { "0xBC50B64D025B33B9", "0x9745BC8892786254", "0xC65A0E25F6817F49" },
		guard = "0xB878414F80DF5B42", leader = "0xAC15C475079DB8C2", group = 0x35ABD691, color = { 196, 84, 74 } },
	["Final Chapter"] = { people = { "0xF409F72CEE49EDE6", "0x760B47539CCB62EF" },
		guard = "0x760B47539CCB62EF", leader = "0x82CE64EDB982F29B", group = 0x8C74960F, color = { 176, 132, 70 } },
	["M7 Mara"] = { people = { "0x738D7DEA1347CCC9", "0x704825B738D59AD6" },
		guard = "0x6EE1534010E24B98", leader = "0x3A9068264B217056", group = 0x618CAA60, color = { 84, 128, 200 } },
	-- A mutual who set you up. Nobody meets these by chance.
	["No set"] = { people = { "0xCB497456903293DE", "0x5811C7659F82FBAB", "0x3B629271B16A085E", "0x7C560DE7DD8B77C6" }, solo = true, color = { 132, 104, 176 } },
}
B.NAMES = {
	["M7 Mara"] = { "Flaco", "Smiley", "Oso", "Grillo", "Tico", "Sombra", "Chuy", "Payaso", "Nando", "Gato" },
	["Final Chapter"] = { "Rusty", "Hoss", "Diesel", "Wade", "Crank", "Tank", "Buck", "Stitch", "Dutch", "Slim" },
	any = { "Quan", "Dolo", "Peanut", "Smoke", "Tre", "Bishop", "Kilo", "Ghost", "Zay", "Boogie", "Duce", "Mook",
		"Stacks", "Woo", "Cutty", "Pookie", "Twin", "Big Reese", "Lil Dee", "Nine", "Rello", "Juice" },
}
-- Till you have seen him: what his people mostly have on.
B.LOOKS = {
	["Cash City"] = "They mostly in hoodies or jackets, baggy jeans and shades.",
	["San4San"] = "They mostly in chains, baggy jeans and sneakers.",
	["Final Chapter"] = "They mostly in leather biker vests, jeans and biker boots.",
	["No set"] = "Regular street clothes. You know his face.",
	["M7 Mara"] = "They mostly in tank tops or polos, with work shorts or baggy jeans.",
}
B.GANG_OF, B.GROUPS = {}, {}
for name, g in B.GANGS do
	for _, m in if g.solo then {} else g.people do
		B.GANG_OF[m] = name
	end
	for _, m in { g.guard or "", g.leader or "" } do
		if m ~= "" then
			B.GANG_OF[m] = name
		end
	end
	if g.group ~= nil then
		B.GROUPS[g.group] = name
	end
end
-- With four doors.
B.CARS = {
	{ "0x1226EFAFEE3CCE80", "Granger" }, { "0xAC66DA55BED1EB5F", "Baller" }, { "0x0969E976D376E60B", "Landstalker XL" },
	{ "0x334A71C4C0F2E29E", "Primo" }, { "0x8DB3B5E206EACA67", "'85 Emperor" }, { "0x973E6181F0D879DD", "Tailgater S" },
	{ "0x72373068D9E0599E", "'98 Stanier" },
}
-- Where they are at (spots from the Open GTA 6 map data, CC BY 4.0; the strips from ZoeLife's list).
B.SPOTS = {
	["Cash City"] = { { "Southside", -1715.2, -2160.0, 7.5 }, { "Kamar Devon Center", -1683.2, -1971.2, 13.6 },
		{ "Southside Store", -1705.6, -1817.6, 6.2 }, { "Little Cuba Strip", -1230.0, 70.0, 4.0 }, { "Midtown Shops", -1022.0, 1248.0, 4.0 } },
	["San4San"] = { { "La Perle", -784.0, 1705.6, 4.8 }, { "Sneaker Trade", -995.2, 1491.2, 5.5 }, { "Janjak's Garage", -1264.0, 1203.2, 5.5 },
		{ "Parlor Apartments", -1334.4, 700.8, 4.0 }, { "Sound4Sound Studio", -390.4, 1920.0, 3.6 } },
	["Final Chapter"] = { { "Farm Fix", -1196.8, 3721.6, 35.4 }, { "Biker Hideout", -2012.8, 3916.8, 25.8 },
		{ "Hog Stars Garage", -2764.8, 4064.0, 22.7 }, { "Irons Supply", -3020.8, 3964.8, 25.4 } },
	["M7 Mara"] = { { "North Mainland Plaza", -414.0, 1662.0, 4.0 }, { "Little Cuba Strip", -1230.0, 70.0, 4.0 },
		{ "Nova Junkyard", -2476.8, -3408.0, 9.3 } },
	["No set"] = { { "Little Cuba Strip", -1230.0, 70.0, 4.0 }, { "Midtown Shops", -1022.0, 1248.0, 4.0 }, { "Southside Store", -1705.6, -1817.6, 6.2 },
		{ "North Mainland Plaza", -414.0, 1662.0, 4.0 } },
}
-- How hard he is. people: how many he brings on foot and in a car; with: who is round him
-- when you slide. sees: from how far; quick: seconds till he is sure it is you.
B.LEVELS = {
	{ word = "LACKIN", gun = B.PISTOL, aim = 18, health = 200, vest = 0, hits = 1.0, foot = 1, car = 2, with = 0, sees = 11, quick = 3.2, runs = 0.35, ambush = 0 },
	{ word = "AWARE", gun = B.PISTOL, aim = 28, health = 230, vest = 0, hits = 1.0, foot = 2, car = 2, with = 1, sees = 16, quick = 2.4, runs = 0.1, ambush = 0 },
	{ word = "STAYS READY", gun = B.SMG, aim = 36, health = 260, vest = 0, hits = 1.05, foot = 2, car = 3, with = 2, sees = 22, quick = 1.8, runs = 0, ambush = 0.1 },
	{ word = "STRAPPED", gun = B.SMG, aim = 44, health = 300, vest = 50, hits = 1.15, foot = 3, car = 4, with = 2, sees = 28, quick = 1.3, runs = 0, ambush = 0.25 },
	{ word = "KILLER", gun = B.RIFLE, aim = 52, health = 350, vest = 100, hits = 1.3, foot = 3, car = 4, with = 3, sees = 34, quick = 1.0, runs = 0, ambush = 0.35 },
}
-- Every gun the game has: looked for on you before he takes them.
B.GUNS = {
	[0x63701876] = "Duke 1922", [0x29EB8AE0] = "Fairview Kalinga .50", [0xB46F4EFE] = "Girardi ES18", [0x362C337E] = "Girardi ES9",
	[0x5875B5DC] = "Klose K17", [0x58A6DAA2] = "Klose K17 MCD", [0x9FCAD864] = "Schlamm DRX", [0xA0F6D6A7] = "Scorpio Nipper .38",
	[0x7F0243FE] = "Pistol", [0x63900E61] = "Duke Mustang .357", [0xB0942FB7] = "Hawk & Little .38", [0x796A1F2A] = "Hawk & Little Morgan",
	[0xA96D4140] = "Scorpio Akulus", [0x40C2BFB8] = "Wortham WCR1", [0x78F78BAD] = "AdB PD-90", [0x5EA6E528] = "BZI Vatra",
	[0x3B209582] = "Deever Tech DSG", [0x42A2194A] = "Schlamm DW-9", [0x9B877501] = "Vom Feuer VF5", [0xEDDA1BF8] = "Vom Feuer VF5C",
	[0x241C85A2] = "Wortham W-10", [0x817F229B] = "Zhang Wu Type 9", [0x73C0E6BD] = "Fortune & Son Gorse 425",
	[0xF238661C] = "Fortune & Son Moreland 850", [0x2E40179C] = "Girardi AZ1200", [0xA4C51AAE] = "Girardi Super400",
	[0x218CBD7D] = "Girardi Verro", [0x8A47693C] = "Goodwin Comshot 12", [0x62315124] = "Kozlov KVGA-12", [0x6EE185AC] = "Mason & Keen Longshot",
	[0xDD26FA33] = "Mason & Keen Shortstraw", [0x3A7F4DE1] = "Shrewsbury Drifter", [0xF6A49C8C] = "Shrewsbury Hobo", [0xE33BF980] = "Shotgun",
	[0xD20C3144] = "AdB FRA", [0x298D4E30] = "Duke 556", [0x1CDD313E] = "Hillinger Heathen", [0x01B42DD9] = "Kozlov Hind",
	[0x5DD5E66D] = "Kozlov KZ-59", [0xB371B958] = "Vom Feuer VF-G1", [0xE685E32F] = "Hawk & Little Mediator", [0xACBF3E81] = "Hillinger M306",
	[0xCF339C0D] = "Hillinger M306 TMR", [0x77080F3E] = "Wortham W-14", [0x5694B416] = "Wortham W-22", [0xA13BCF8E] = "Assault Rifle",
	[0xF6F083A9] = "Fairview FF-50", [0x2F824957] = "Fairview FF-SR", [0x13A8DC79] = "Fortune & Son Laird 350", [0x3DB03763] = "Shrewsbury SM-69",
	[0xC4E9D4ED] = "Shrewsbury SMS-01", [0xD1882243] = "AdB M350 Combat MG", [0xF2FB85F4] = "Goodwin LMG 6", [0x9C7767FE] = "Arras Bullhead",
	[0x7115D13A] = "Deever Tech GLR40", [0x1FEF3CBD] = "Hauners H-AT RPG", [0x9A605B86] = "Hillinger Boomer", [0xCECD88AB] = "Arras Flasher",
	[0x5DDF8E20] = "Hauners H-AT (Homing)", [0xF591E1D5] = "Coil Shocker",
}

function B.log(m)
	vise.log(string.sub("beef: " .. m, 1, 250))
end
function B.call(name, sig, ...)
	return pcall(vise.native.call, name, sig, ...)
end
local call = B.call
function B.yes(name, sig, ...)
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
local yes = B.yes
local moaned = {}
-- An order. A failed one is in the log once, never an error.
function B.order(name, sig, ...)
	local ok, why = call(name, sig, ...)
	if not ok and not moaned[name] then
		moaned[name] = true
		B.log(name .. " did not work: " .. tostring(why))
	end
	return ok
end
local order = B.order
-- The game's card holds two short lines and cuts the rest off: what is longer comes on more
-- cards, one after the other.
local LINE = 25
local cards, next_card = {}, 0.0
function B.parts(body)
	local lines, line = {}, ""
	for w in string.gmatch(body, "%S+") do
		if line == "" then
			line = w
		elseif #line + 1 + #w <= LINE then
			line ..= " " .. w
		else
			table.insert(lines, line)
			line = w
		end
	end
	table.insert(lines, line)
	local out = {}
	for i = 1, #lines, 2 do
		table.insert(out, lines[i] .. (if lines[i + 1] ~= nil then " " .. lines[i + 1] else ""))
	end
	return out
end
-- One card, two lines: the pieces of a list that still fit.
function B.few(start, list)
	local best = start .. "."
	local got = {}
	for piece in string.gmatch(list, "[^,]+") do
		table.insert(got, (string.gsub(piece, "^%s+", "")))
		local body = start .. " " .. table.concat(got, ", ") .. "."
		if #B.parts(body) > 1 then
			break
		end
		best = body
	end
	return best
end
function B.say_tick()
	if #cards > 0 and B.now >= next_card then
		local c = table.remove(cards, 1)
		pcall(vise.gameui.notice, "card", c.title, c.body, nil, c.s)
		next_card = B.now + c.s
	end
end
function B.hush()
	cards = {}
end
-- Fewer pop-ups: only what you have to know right now.
B.few_cards = false
local MUST = { ["RUN YOUR POCKETS"] = true, ["GET OUT THE CAR"] = true, ["ROBBED"] = true, ["HE TOOK YOUR CAR"] = true, ["YO, YOUR CAR!"] = true,
	["IT'S A SETUP"] = true, ["IT'S WAR"] = true, ["MONEY TALK"] = true, ["YOU WON THE WAR"] = true, ["THEY WON THIS ONE"] = true, ["BOOBIE"] = true,
	["GOT THE BAG"] = true, ["GOT THE WHIP"] = true, ["HE'S MOVING"] = true, ["THAT'S THE SPOT"] = true, ["HE TALKS"] = true, ["TEST"] = true, ["COPY OF YOUR CAR"] = true }
function B.say(title, body, seconds)
	B.log("[" .. title .. "] " .. body)
	if B.few_cards and not MUST[title] then
		return
	end
	local parts = B.parts(body)
	for i, b in parts do
		table.insert(cards, { title = title, body = b, s = if #parts > 1 then 3.6 else math.min(seconds or 5, 6) })
	end
	while #cards > #parts + 1 do
		table.remove(cards, 1)
	end
	B.say_tick()
end
-- After what is said next.
local after = {}
function B.later_say(title, body, seconds)
	table.insert(after, { t = B.now + 1, title = title, body = body, s = seconds })
end
function B.later_tick()
	if #after > 0 and B.now >= after[1].t then
		local a = table.remove(after, 1)
		B.say(a.title, a.body, a.s)
	end
end
-- What has to be read right now: before all that waits.
function B.say_now(title, body, seconds)
	cards, next_card = {}, 0
	B.say(title, body, seconds)
end
-- Kept on disk too: after a crash it says how far things got.
function B.step(m)
	B.log(m)
	pcall(vise.storage.set, "last_step", m)
end
function B.where(h)
	local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
	if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
		return x, y, z
	end
	return nil, 0, 0
end
function B.exists(h)
	return h ~= nil and vise.native.handle_valid(h) and yes("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
end
function B.dead(h)
	return yes("ENTITY::IS_ENTITY_DEAD", "h->b", h)
end
function B.limp(h)
	return yes("PED::IS_PED_RAGDOLL", "h->b", h)
end
-- Out cold (the checks The Contractor uses), not only knocked over.
function B.cold(h)
	return yes("PED::WAS_PED_KNOCKED_OUT", "h->b", h) or yes("PED::IS_PED_INCAPACITATED", "h->b", h)
		or yes("PED::_IS_INCAPACITATED", "h,b,b->b", h, false, false) or yes("PED::_IN_DOWNED_MOTION_STATE", "h->b", h)
end
function B.model_of(h)
	local ok, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
	if ok and type(m) == "string" and string.match(m, "^0[xX]%x+$") then
		local hex = string.upper(string.sub(m, 3))
		return "0x" .. string.rep("0", 16 - #hex) .. hex
	end
	return ""
end
function B.seated(h)
	return yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", h, false)
end
function B.let_be(h)
	if B.exists(h) then
		order("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(h))
	end
end
function B.remove(h)
	if B.exists(h) then
		order("ENTITY::DELETE_ENTITY", "buf->", buffer.fromstring(h))
	end
end
function B.flat(x, y)
	return math.sqrt((x - B.x) ^ 2 + (y - B.y) ^ 2)
end
function B.dist(h)
	local x, y, z = B.where(h)
	if x == nil then
		return 1e9
	end
	return math.sqrt((x - B.x) ^ 2 + (y - B.y) ^ 2 + (z - B.z) ^ 2)
end
function B.in_mission()
	return yes("VISE::_IS_MISSION_ACTIVE", "->b")
end
function B.wanted()
	local ok, n = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", B.me)
	return ok and type(n) == "number" and n > 0
end
function B.inside()
	local ok, n = call("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", B.me)
	return ok and type(n) == "number" and n > 0
end
-- The direction the camera looks in: a cosine with a spot's direction.
function B.in_view(x, y, tight)
	local ok, _, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
	if not ok or type(yaw) ~= "number" then
		return false
	end
	local dx, dy = x - B.x, y - B.y
	local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
	return (-math.sin(yaw) * dx + math.cos(yaw) * dy) / d > (tight or 0.35)
end
local zb = buffer.create(16)
function B.ground(x, y, z)
	for _, up in { 1.5, 4 } do
		if yes("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,u64->b", x, y, (z or B.z) + up, zb, B.NO64) then
			return buffer.readf32(zb, 0)
		end
	end
	return nil
end
local nb, hb, sb = buffer.create(16), buffer.create(16), buffer.create(16)
local function sane(x, y, z)
	return x == x and y == y and z == z and math.abs(x) < 1e6 and math.abs(y) < 1e6 and not (x == 0 and y == 0)
end
function B.road_near(x, y, z)
	if not yes("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,u32->b", x, y, z or B.z, nb, hb, 1) then
		return nil, 0, 0, 0
	end
	local nx, ny, nz, h = buffer.readf32(nb, 0), buffer.readf32(nb, 4), buffer.readf32(nb, 8), buffer.readf32(hb, 0)
	if not sane(nx, ny, nz) then
		return nil, 0, 0, 0
	end
	if h ~= h or math.abs(h) > 1e4 then
		h = 0
	elseif math.abs(h) > 2 * math.pi + 0.01 then
		h = math.rad(h)
	end
	return nx, ny, nz, h
end
-- Where the game would let somebody stand, near a spot.
function B.walk_near(x, y, z)
	buffer.fill(sb, 0, 0)
	if yes("PATH::GET_SAFE_COORD_FOR_PED", "v3,b,buf,i32->b", x, y, z, true, sb, 0) then
		local a, b, c = buffer.readf32(sb, 0), buffer.readf32(sb, 4), buffer.readf32(sb, 8)
		if sane(a, b, c) then
			return a, b, c
		end
	end
	return nil, 0, 0
end
function B.money(bucket, change)
	local ok, v = call("VISE::_ADD_CASH", "u32,i64->i64", bucket, change)
	return if ok then tonumber(v) or -1 else -1
end
-- Takes up to this much; returns what really left.
function B.take(bucket, want)
	local have = B.money(bucket, 0)
	if have <= 0 or want <= 0 then
		return 0
	end
	B.money(bucket, -math.min(have, want))
	local left = B.money(bucket, 0)
	return if left >= 0 and left < have then have - left else 0
end
function B.dollars(n)
	local s, more = string.format("%d", n), 1
	while more > 0 do
		s, more = string.gsub(s, "^(%-?%d+)(%d%d%d)", "%1,%2")
	end
	return "$" .. s
end
-- Everybody close by (up to about 60 m): the game's own list, read the same tick.
local box = buffer.create(64)
function B.nearby()
	local out = {}
	buffer.fill(box, 0, 0)
	if type(vise.memory) ~= "table" or not B.order("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", B.me, box, -1) then
		return out
	end
	local lo, hi = buffer.readu32(box, 0), buffer.readu32(box, 4)
	if hi == 0 and lo < 0x10000 then
		return out
	end
	local at = string.format("0x%08X%08X", hi, lo)
	local ok, head = pcall(vise.memory.read, at, 0x28)
	if not ok or head == nil then
		return out
	end
	local n = buffer.readu32(head, 0x10)
	if n == 0 or n > 64 then
		return out
	end
	local ok2, items = pcall(vise.memory.read, at, 0x28 + n * 16)
	if not ok2 or items == nil then
		return out
	end
	for i = 0, n - 1 do
		local h = buffer.readstring(items, 0x28 + i * 16, 16)
		if h ~= B.me and vise.native.handle_valid(h) then
			table.insert(out, h)
		end
	end
	return out
end
function B.gang_of(h)
	local m = B.model_of(h)
	local g = B.GANG_OF[m]
	local ok, v = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->i32", h)
	local grp = if ok and type(v) == "number" then v % 0x100000000 else 0
	return g or B.GROUPS[grp], m
end
-- ---- The map -------
local RED = 0x333FC632
local function tint(id)
	if type(id) == "number" and id ~= 0 then
		B.call("MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", id, true, RED)
		return id
	end
	return nil
end
function B.circle(x, y, r)
	local ok, id = call("MAP::BLIP_ADD_FOR_RADIUS", "u32,v3,f32,b->i32", 0x85C4987B, x, y, 0.0, r, false)
	B.log("map circle: " .. tostring(ok) .. ", " .. tostring(id))
	return if ok then tint(id) else nil
end
-- The game's own waypoint, with its route: how to get there. Taken off again only if it is
-- still ours (you may have set your own since).
local way = nil
function B.waypoint(x, y, z)
	if order("HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, 0) then
		way = { x, y }
	end
end
function B.waypoint_off()
	if way ~= nil then
		local ok, x, y = call("MAP::_GET_WAYPOINT_COORDS", "->v3")
		if yes("MAP::IS_WAYPOINT_ACTIVE", "->b") and ok and type(x) == "number" and type(y) == "number" and (x - way[1]) ^ 2 + (y - way[2]) ^ 2 < 900 then
			order("MAP::SET_WAYPOINT_OFF", "->")
		end
		way = nil
	end
end
local SIDES = { "east", "northeast", "north", "northwest", "west", "southwest", "south", "southeast" }
function B.way_to(x, y)
	local i = math.floor(math.atan2(y - B.y, x - B.x) / (math.pi / 4) + 0.5) % 8
	local d = B.flat(x, y)
	return (if d > 950 then string.format("%.1f km ", d / 1000) else string.format("%d m ", math.floor(d / 50 + 0.5) * 50)) .. SIDES[i + 1]
end
function B.mark(x, y, z)
	local ok, id = call("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", 0x9A7FB0BF, x, y, z)
	return if ok then tint(id) else nil
end
-- The game takes one away only when it is asked at the right moment: it is tried again until
-- the mark is gone.
local going = {}
local function unmark_now(id)
	local b = buffer.create(16)
	buffer.writei32(b, 0, id)
	order("MAP::REMOVE_BLIP", "buf->", b)
	return not yes("MAP::DOES_BLIP_EXIST", "i32->b", id)
end
function B.unmark(id)
	if type(id) == "number" and id ~= 0 and not unmark_now(id) then
		going[id] = 0
	end
end
function B.unmark_tick()
	for id, n in going do
		if unmark_now(id) then
			going[id] = nil
		elseif n >= 60 then
			going[id] = nil
			B.log("a mark on the map would not go: " .. tostring(id))
		else
			going[id] = n + 1
		end
	end
end
-- The dots the game itself puts on people who fight you.
local dots = {}
function B.no_dot(h, keep)
	if (dots[h] or 0) >= 8 then
		return
	end
	local ok, id = call("MAP::GET_BLIP_FROM_ENTITY", "h->i32", h)
	if ok and type(id) == "number" and id ~= 0 and id ~= keep then
		dots[h] = (dots[h] or 0) + 1
		local gone = unmark_now(id)
		if dots[h] == 1 then
			B.log("the game's dot on one of them: " .. (if gone then "taken off" else "still there"))
		end
	end
end
function B.forget_dots()
	dots = {}
end

-- ---- What somebody has on -------
-- The game lists the pieces a person wears (PED::_GET_EQUIPPED_ITEM_KIT_DATA_FOR_PED: how many at
-- +0x08, the size of one at +0x10, the first at +0x28: its item). Nothing is kept of it but words.
local CLOTHES = require("beef_clothes")
local SAY = { 4, 5, 7, 1, 2, 3, 6, 8 }
function B.wearing(h)
	if type(vise.memory) ~= "table" then
		return nil
	end
	local ok, at = call("PED::_GET_EQUIPPED_ITEM_KIT_DATA_FOR_PED", "h->u64", h)
	at = if ok then tonumber(at) else nil
	if at == nil or at < 0x10000 then
		return nil
	end
	local ok2, head = pcall(vise.memory.read, at, 0x28)
	if not ok2 or head == nil or buffer.len(head) < 0x28 then
		return nil
	end
	local n, size = buffer.readu32(head, 8), buffer.readu32(head, 0x10)
	if n == 0 or n > 200 or size < 12 or size > 64 then
		return nil
	end
	local has, other = {}, 0
	for i = 0, n - 1 do
		local ok3, e = pcall(vise.memory.read, at + 0x28 + i * size, 12)
		if ok3 and e ~= nil and buffer.len(e) >= 12 then
			local item = buffer.readu32(e, 0)
			local w = CLOTHES.W[CLOTHES.I[item] or 0]
			if w == nil and item ~= 0 then
				local okc, cat = call("MISC::_GET_KIT_CATEGORY", "u32->u32", item)
				w = if okc and type(cat) == "number" then CLOTHES.C[cat % 0x100000000] else nil
			end
			if w ~= nil then
				has[w[1]] = has[w[1]] or w[2]
			else
				other += 1
			end
		end
	end
	local list = {}
	for _, k in SAY do
		if has[k] ~= nil and #list < 5 then
			table.insert(list, has[k])
		end
	end
	if #list == 0 then
		return nil, other
	end
	return table.concat(list, ", "), other
end

return B
