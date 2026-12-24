--!nocheck
-- Beef: getting his drop. You do not just know where he is: you read his posts, ask a mutual,
-- pay somebody, make one of his people talk, or ride by his spots and hope.
-- A drop: which spot, how big the circle is, whether he is there, who set you up if it is a
-- setup, and how long it is good for (time you play).
local B = require("beef_base")
local K = require("beef_book")
local S = require("beef_scene")
local D = { press = nil }
local MIN = 60

local function found(o, r, there, setup, how)
	o.drop = { spot = S.pick_spot(o), r = r, there = there, setup = setup, till = K.played + 20 * MIN }
	K.hist(o, how)
	K.save()
	B.log(string.format("drop on %s: %s, %.0f m, %s%s", o.name, how, r, if there then "he is there" else "he is not", if setup then ", a setup" else ""))
	return B.SPOTS[o.gang][o.drop.spot][1]
end
function D.good(o)
	if o.drop ~= nil and o.drop.till <= K.played then
		o.drop = nil
	end
	return o.drop
end
function D.wait(t)
	return math.max(1, math.ceil((t - K.played) / MIN)) .. " min"
end

-- ---- His posts: free, only roughly, and sometimes old -------
local POSTS = { "We outside", "Come see me", "Ain't hard to find", "Same spot every day", "Money time", "Posted", "Big steppin", "Who want smoke" }
function D.ig(o)
	if o.ig > K.played then
		return nil, "Nothing new. Look again in " .. D.wait(o.ig) .. "."
	end
	o.ig = K.played + 12 * MIN
	-- The harder he is the less he tells.
	if math.random() > 0.85 - 0.09 * o.level then
		K.save()
		return nil, "Just old pics. Nothing you can use."
	end
	local where = found(o, 250.0, math.random() < 0.8, nil, "You seen his post")
	return true, "\"" .. POSTS[math.random(#POSTS)] .. "\" Tagged around " .. where .. "."
end

-- ---- Mutuals: free, close, if he is not playing both sides -------
function D.known(m)
	return if m.trust > 0.75 then "day one" elseif m.trust > 0.45 then "know him from around" else "cool with everybody"
end
function D.ask(o, m)
	if m.next > K.played then
		return nil, m.name .. " ain't answering. Try in " .. D.wait(m.next) .. "."
	end
	m.next = K.played + 25 * MIN
	local r, bad = math.random(), (1 - m.trust) * 0.45
	if r < bad then
		-- It sounds the same.
		local where = found(o, 120.0, true, m.name, m.name .. " gave you his drop")
		return true, m.name .. ": \"He over by " .. where .. " right now.\""
	elseif r < bad + 0.22 then
		K.save()
		return nil, m.name .. ": \"I ain't seen him.\""
	end
	local where = found(o, 120.0, true, nil, m.name .. " gave you his drop")
	return true, m.name .. ": \"He over by " .. where .. " right now.\""
end

-- ---- Somebody who knows, for money: close and nearly always right -------
function D.price(o)
	return math.floor((400 + 350 * o.level ^ 1.5) / 50) * 50
end
function D.pay(o)
	local cost = D.price(o)
	if B.money(B.WALLET, 0) + math.max(0, B.money(B.BANK, 0)) < cost then
		return nil, "You ain't got it."
	end
	local got = B.take(B.WALLET, cost)
	got += B.take(B.BANK, cost - got)
	if got < cost then
		B.money(B.WALLET, got)
		return nil, "The money didn't go through."
	end
	local where = found(o, 80.0, math.random() < 0.95, nil, "You paid for his drop")
	return true, "He's at " .. where .. ". That cost you " .. B.dollars(cost) .. "."
end

-- ---- One of his people: hold your gun on him and he may talk -------
function D.start_press(o)
	D.stop_press()
	local x, y, place = nil, 0, ""
	local best = 1e9
	for _, s in B.SPOTS[o.gang] do
		local d = B.flat(s[2], s[3])
		if d < best then
			best, x, y, place = d, s[2], s[3], s[1]
		end
	end
	D.press = { opp = o, till = K.played + 15 * MIN, circle = B.circle(x, y, 150.0) }
	B.waypoint(x, y, B.z)
	return true, "His people be by " .. place .. ". Hold your gun on one, close."
end
function D.stop_press()
	if D.press ~= nil then
		B.unmark(D.press.circle)
		B.waypoint_off()
		D.press = nil
	end
end
-- One of them has his hands up. Returns what he says.
function D.pressed(gang)
	local p = D.press
	if p == nil or p.opp.gang ~= gang or not K.has(p.opp) then
		return nil
	end
	if math.random() < 0.3 then
		return "\"I ain't telling you nothing.\" Try somebody else."
	end
	local o = p.opp
	D.stop_press()
	return "\"Aight, aight! " .. o.name .. " at " .. found(o, 110.0, math.random() < 0.9, nil, "You made his homie talk") .. "!\""
end
function D.tick()
	local p = D.press
	if p ~= nil and (p.till <= K.played or not K.has(p.opp)) then
		D.stop_press()
	end
end

-- ---- Ride by his spots: free, and a guess -------
function D.ride(o)
	if o.ride > K.played then
		return nil, "You just rode by. Give it " .. D.wait(o.ride) .. "."
	end
	o.ride = K.played + 10 * MIN
	return true, "Might be by " .. found(o, 150.0, math.random() < 0.4, nil, "You rode by his spots") .. ". Might not."
end

return D
