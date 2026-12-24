--!nonstrict
-- Back Seat Bags v1.0.0 - put the bag you carry on an empty back seat, one bag per seat.
-- Runs on VISE 0.9.5 or newer; needs no other plugin.
-- License: MIT
--
-- How it works: the bag is let go and fixed to the seat the same way the game does it with a bag on the front
-- passenger seat. Taking it out hands it back to you. Whenever something does not work out (somebody takes the
-- seat, the car burns, the script stops), the bag is put on the ground beside the car. It is never deleted.
-- Your character opens and shuts the back door with the same task the game's own scripts give people for it. When
-- the game does not play it, the door opens by itself, and the script does not wait for it again.
-- Natives are called from vise.on_tick and vise.on_unload only.

local VERSION = "1.0.0"
local TAG = "[BackSeatBags] "

local ok_cfg, Config = pcall(require, "back_seat_bags_config")
if not ok_cfg or type(Config) ~= "table" then
    vise.log(TAG .. "ERROR: could not load scripts/lib/back_seat_bags_config.luau: " .. tostring(Config))
    return
end
local ok_ui, GameUI = pcall(require, "game_ui")
if not ok_ui or type(GameUI) ~= "table" then
    vise.log(TAG .. "ERROR: scripts/lib/game_ui.luau is missing. Update VISE.")
    return
end

local WALLET = 0x96F2DE61
local NO_MODEL = "0x0000000000000000"
-- the carry flag the game sets while a bag rides in a car
local FLAG_IN_CAR = "0x0001000000000000" -- vise-validate: model-hash
local CARRY_NOW = 512                      -- straight into the hands, as the game does when you step out
-- places on the body where the game's own scripts hold carried things
local SLOTS = { -2095170587, -914080701, -458109080, -1040871746, -2010847512 }
-- Doors on this game's cars: 0 front left, 1 back left, 2 front right, 3 back right
local SEATS = {
    { name = "left", bone = "seat_dside_r", door_bone = "door_dside_r", door = 1 },
    { name = "right", bone = "seat_pside_r", door_bone = "door_pside_r", door = 3 },
}
local OPEN_TIME, SHUT_TIME, CHECK_TIME = 0.55, 0.75, 1.0
local HAND_TIME = 2.6                      -- how long your character gets to open or shut the door by hand

local abs, sqrt, sin, cos, rad, max = math.abs, math.sqrt, math.sin, math.cos, math.rad, math.max

-- ------------------------------------------------------------------ small helpers

local function N(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a, b, c
    end
    return nil
end

local function valid(h)
    if h == nil then
        return false
    end
    local ok, yes = pcall(vise.native.handle_valid, h)
    return ok and yes == true
end

local function exists(h)
    return valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function key32(name)
    local h = vise.joaat(name)
    if type(h) == "number" and h < 0 then
        h = h + 4294967296
    end
    return h
end

local function log(text, ...)
    vise.log(TAG .. string.format(text, ...))
end

local logged = {}
local function log_once(id, text, ...)
    if not logged[id] then
        logged[id] = true
        log(text, ...)
    end
end

local function coords(h)
    local x, y, z = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
    if type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return x, y, z
    end
    return nil
end

local function cash()
    local v = N("VISE::_ADD_CASH", "u32,i64->i64", WALLET, 0)
    return tonumber(v)
end

local function is_dead(h)
    return N("ENTITY::IS_ENTITY_DEAD", "h->b", h) == true
end

local function model_size(model)
    local ok, lo, hi = pcall(function()
        return buffer.create(16), buffer.create(16)
    end)
    if not ok then
        return nil
    end
    if not pcall(vise.native.call, "MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, lo, hi) then
        return nil
    end
    local s = {}
    for i = 0, 2 do
        s[i + 1] = abs(buffer.readf32(hi, i * 4) - buffer.readf32(lo, i * 4))
    end
    return s
end

-- ------------------------------------------------------------------ the car

local cars = {}                  -- what a car offers, worked out once per car
local cars_n = 0
local stored = {}                -- bags on seats

local function car_info(car)
    local c = cars[car]
    if c ~= nil then
        return c
    end
    if cars_n > 150 then         -- forget old cars now and then, but never one with bags in it
        local keep = {}
        for _, e in ipairs(stored) do
            keep[e.car] = cars[e.car]
        end
        cars, cars_n = keep, 0
    end
    cars[car] = false
    cars_n = cars_n + 1
    local model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
    if model == nil or N("VEHICLE::IS_THIS_MODEL_A_CAR", "u64->b", model) ~= true then
        return false
    end
    if (N("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS", "u64->i32", model) or 0) < 4 then
        return false
    end
    local size = model_size(model)
    c = { model = tostring(model), half = size and size[1] > 1.0 and size[1] / 2 or 1.0, seats = {} }
    for i, s in ipairs(SEATS) do
        local bone = N("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", car, key32(s.bone)) or -1
        local door = N("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", car, key32(s.door_bone)) or -1
        if bone >= 0 and door >= 0 then
            local wx, wy, wz = N("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", car, bone)
            if wx then
                local lx, ly, lz = N("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", car, wx, wy, wz)
                if lx and abs(lx) > 0.1 and abs(lx) < 2.0 then
                    -- the back door starts at its hinge: the front door's handle is just ahead of it
                    local hinge = ly + 0.55
                    local hx, hy, hz = N("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", car, door)
                    if hx then
                        local _, dy = N("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", car, hx, hy, hz)
                        if type(dy) == "number" and dy > ly - 0.1 and dy < ly + 1.3 then
                            hinge = dy
                        end
                    end
                    c.seats[#c.seats + 1] = { id = i, name = s.name, door = s.door, bone = bone, x = lx, y = ly, z = lz, hinge = hinge, side = lx < 0 and -1 or 1 }
                end
            end
        end
    end
    if #c.seats == 0 then
        return false
    end
    cars[car] = c
    log("car %s: %d back seat(s), half width %.2f", c.model, #c.seats, c.half)
    return c
end

-- a person on that back seat?
local function sitter(car, seat)
    for s = 1, 2 do
        local ped = N("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", car, s)
        if exists(ped) then
            local x, y, z = coords(ped)
            if x then
                local lx = N("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", car, x, y, z)
                if type(lx) == "number" and (lx < 0 and -1 or 1) == seat.side then
                    return ped
                end
            end
        end
    end
    return nil
end

local function door_angle(car, seat)
    return abs(N("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", car, seat.door) or 0)
end

-- a door that is broken off, or open already, is left as it is
local function door_to_open(car, seat)
    return N("VEHICLE::_IS_VEHICLE_DOOR_BROKEN", "h,i32->b", car, seat.door) ~= true and door_angle(car, seat) <= 0.4
end

local function door_open(car, seat)
    N("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", car, seat.door, false, false)
end

-- Ask your character to work the door. Opening uses the game's "open this seat's door" task; shutting uses the task
-- its scripts give people for an open back door. A way that did nothing once is not waited for again.
local gave_up = {}

local function door_by_hand(ped, car, seat, open)
    if Config.animation == false or gave_up[open] then
        return false
    end
    local ok, why = pcall(function()
        if open then
            vise.native.call("TASK::TASK_OPEN_VEHICLE_DOOR", "h,h,i32,i32,f32->", ped, car, -1, seat.id, 1.0)
            return
        end
        local ask = buffer.create(96)
        buffer.writestring(ask, 16, car)     -- what to work on: this car ...
        buffer.writeu32(ask, 52, 2)          -- ... which is a thing in the world
        vise.native.call("TASK::_TASK_VEHICLE_DOOR_INTERACT", "h,buf,i32,i32->", ped, ask, seat.door, 0)
    end)
    if not ok then
        gave_up[open] = true
        log_once("door" .. tostring(open), "the door task did not start: %s", tostring(why))
    end
    return ok
end

local function door_shut(car, seat)
    if exists(car) then
        N("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", car, seat.door, false)
    end
end

-- ------------------------------------------------------------------ the bags

local pinned = {}                -- things this script asked the game to keep

local function pin(h)
    if pinned[h] == nil and N("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) == false then
        N("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
        pinned[h] = true
    end
end

local function unpin(h)
    if pinned[h] then
        pinned[h] = nil
        if exists(h) then
            N("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, false, true)
        end
    end
end

local function bag_on(car, seat)
    for _, e in ipairs(stored) do
        if e.car == car and e.seat.id == seat.id then
            return e
        end
    end
    return nil
end

local function forget(e)
    for i, x in ipairs(stored) do
        if x == e then
            table.remove(stored, i)
            break
        end
    end
    unpin(e.bag)
    for _, x in ipairs(stored) do
        if x.car == e.car then
            return
        end
    end
    unpin(e.car)
end

local function free_bag(bag)
    N("ENTITY::_SET_ENTITY_CARRYING_FLAG", "h,u64,b->", bag, FLAG_IN_CAR, false)
    N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", bag, true)
    N("ENTITY::DETACH_ENTITY", "h,b,b->", bag, true, true)
end

-- beside the back door, whichever way the car has ended up
local function put_beside(car, seat, bag, gap)
    local x, y, z = coords(car)
    local h = N("ENTITY::GET_ENTITY_HEADING", "h->f32", car)
    if not x or type(h) ~= "number" then
        return false
    end
    local info = cars[car]
    local a, out = rad(h), seat.side * ((info and info.half or 1.0) + gap)
    N("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", bag,
        x + out * cos(a) - seat.y * sin(a), y + out * sin(a) + seat.y * cos(a), z + 0.35, false, false, false, -1.0)
    N("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", bag, 0.0, 0.0, -0.2)
    return true
end

local function drop(e, why, gap)
    if exists(e.bag) then
        free_bag(e.bag)
        if exists(e.car) then
            put_beside(e.car, e.seat, e.bag, gap or 0.6)
        end
        log("DROP bag %s beside the car: %s", e.model, why)
    else
        log("LOST bag %s: it was already gone (%s)", e.model, why)
    end
    forget(e)
end

local function fix_to_seat(bag, car, seat)
    local o = Config.seat_offset
    N("ENTITY::_SET_ENTITY_CARRYING_FLAG", "h,u64,b->", bag, FLAG_IN_CAR, true)
    N("ENTITY::DETACH_ENTITY", "h,b,b->", bag, true, true)
    N("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", bag, car, seat.bone,
        o.x, o.y, o.z, 0.0, 0.0, Config.seat_turn, false, false, false, false, 2)
end

local function attached(bag, to)
    return N("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", bag, to) == true
end

-- the bag in the player's hands, or nil
local refused = {}
local function carried(ped)
    if N("ENTITY::_GET_IS_CARRYING_SOMETHING", "h->b", ped) ~= true then
        return nil
    end
    local bag = N("PED::_GET_FIRST_ENTITY_PED_IS_CARRYING", "h->h", ped)
    if not exists(bag) or N("ENTITY::IS_ENTITY_AN_OBJECT", "h->b", bag) ~= true then
        return nil               -- a person over the shoulder is not a bag
    end
    local model = tostring(N("ENTITY::GET_ENTITY_MODEL", "h->u64", bag) or NO_MODEL)
    if refused[model] == nil then
        local s = model_size(model)
        local long = s and max(s[1], s[2], s[3]) or 0.5
        refused[model] = long < Config.min_size or long > Config.max_size
        log("you carry %s, %.2f m long: %s", model, long, refused[model] and "not a bag for a seat" or "fits a back seat")
    end
    if refused[model] then
        return nil
    end
    return bag, model
end

local function slot_of(ped, bag)
    for _, s in ipairs(SLOTS) do
        if N("ENTITY::_GET_ENTITY_ATTACHED_AT_SLOT", "h,i32->h", ped, s) == bag then
            return s
        end
    end
    return 0
end

-- ------------------------------------------------------------------ where you stand

local function good_car(car, last, px, py, pz)
    if not exists(car) or is_dead(car) or not car_info(car) then
        return false
    end
    local x, y, z = coords(car)
    if not x or (x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2 > 36.0 then
        return false
    end
    if (N("ENTITY::GET_ENTITY_SPEED", "h->f32", car) or 0) > 0.6 then
        return false
    end
    for _, e in ipairs(stored) do
        if e.car == car then
            return true
        end
    end
    if car == last then
        return true
    end
    -- somebody else's car: only when it is open and nobody sits at the wheel
    return (N("VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS", "h->i32", car) or 9) <= 1
        and N("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", car, -1) == true
end

local function find_spot(ped)
    local px, py, pz = coords(ped)
    if not px then
        return nil
    end
    local last = N("PED::_GET_LAST_VEHICLE_PED_WAS_USING", "h->h", ped)
    local list = {}
    for _, e in ipairs(stored) do
        list[#list + 1] = e.car
    end
    if valid(last) then
        list[#list + 1] = last
    end
    local near = N("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", px, py, pz, 5.0, NO_MODEL, 70)
    if valid(near) then
        list[#list + 1] = near
    end
    for _, car in ipairs(list) do
        if good_car(car, last, px, py, pz) then
            local c = cars[car]
            local lx, ly = N("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", car, px, py, pz)
            if type(lx) == "number" and abs(lx) > c.half - 0.35 and abs(lx) < c.half + Config.side_reach then
                for _, seat in ipairs(c.seats) do
                    local behind = seat.hinge - ly          -- metres behind the front edge of the back door
                    if (lx < 0 and -1 or 1) == seat.side and behind > Config.front_gap and behind < Config.front_gap + Config.reach then
                        return car, seat
                    end
                end
            end
        end
    end
    return nil
end

-- ------------------------------------------------------------------ the walk-up button

local button = { handle = nil, id = nil }
local pressed = nil

local function hide_button()
    local h = button.handle
    button.handle, button.id = nil, nil
    if h ~= nil then
        pcall(function()
            h:remove()
        end)
    end
end

local function show_button(kind, car, seat)
    local id = kind .. seat.name .. car
    if button.id == id and button.handle ~= nil then
        return
    end
    hide_button()
    local x, y, z = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", car, seat.side * cars[car].half, seat.y + 0.25, seat.z + 0.25)
    if not x then
        return
    end
    local ok, handle, why = pcall(GameUI.prompt, {
        at = { x = x, y = y, z = z },
        text = kind == "put" and Config.text_put or Config.text_take,
        on_press = function()
            pressed = { kind = kind, car = car, seat = seat }
        end,
    })
    if ok and handle ~= nil then
        button.handle, button.id = handle, id
    else
        log_once("button", "the button could not be made: %s", tostring(ok and why or handle))
    end
end

-- ------------------------------------------------------------------ putting in and taking out

local job = nil
local rest = 0.0

local function start_job(ped, p)
    if not exists(p.car) or not cars[p.car] then
        return
    end
    if p.kind == "put" then
        local bag, model = carried(ped)
        if not bag or bag_on(p.car, p.seat) or sitter(p.car, p.seat) then
            return
        end
        job = { kind = "put", car = p.car, seat = p.seat, bag = bag, model = model, slot = slot_of(ped, bag) }
    else
        local e = bag_on(p.car, p.seat)
        if not e then
            return
        end
        job = { kind = "take", car = p.car, seat = p.seat, bag = e.bag, model = e.model, slot = e.slot, entry = e }
    end
    job.t, job.step = 0.0, 1
    if door_to_open(job.car, job.seat) then
        job.opened = true
        if door_by_hand(ped, job.car, job.seat, true) then
            job.step = 0
        else
            door_open(job.car, job.seat)
        end
    end
end

-- let go of a door task that hangs, but never while a bag is in your hands: that could drop it
local function free_hands(ped, why)
    if N("ENTITY::_GET_IS_CARRYING_SOMETHING", "h->b", ped) == false then
        N("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
        log("door task stopped: %s", why)
    end
end

local function end_job()
    if job and job.opened then
        door_shut(job.car, job.seat)
    end
    job, rest = nil, 0.6
end

local function far_from(ped, car)
    local px, py, pz = coords(ped)
    local x, y, z = coords(car)
    return not px or not x or (x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2 > 49.0
end

local function run_job(ped, dt)
    local j = job
    j.t = j.t + dt
    if not exists(j.bag) then
        log("the bag went away while the door was open")
        if j.entry then
            forget(j.entry)
        end
        end_job()
        return
    end
    if j.step == 0 then          -- your character is opening the door
        local angle = door_angle(j.car, j.seat)
        if angle > 0.35 then
            log("door opened by hand after %.1f s", j.t)
            j.by_hand = true
            j.step, j.t = 1, 0.0
        elseif far_from(ped, j.car) or is_dead(ped) then
            end_job()
        elseif j.t >= HAND_TIME then
            gave_up[true] = true
            log("the character did not open the door in %.1f s (angle %.2f, task %s): from now on it opens by itself", j.t, angle, tostring(N("TASK::GET_SCRIPT_TASK_STATUS", "h,i32,i32->i32", ped, 33, 0)))
            free_hands(ped, "it never reached the door")
            door_open(j.car, j.seat)
            j.step, j.t = 1, 0.0
        end
        return
    end
    if j.step == 1 and j.t >= OPEN_TIME then
        j.t = 0.0
        if far_from(ped, j.car) or is_dead(ped) then
            end_job()            -- you walked away: nothing happens
            return
        end
        if j.kind == "put" then
            local still = carried(ped)
            if still ~= j.bag or not exists(j.car) or is_dead(j.car) or sitter(j.car, j.seat) then
                end_job()        -- you walked off with it, or the seat is taken: nothing happens
                return
            end
            j.cash = cash()
            log("PUT bag %s on the %s back seat of %s | type %s, state %s, slot %d, cash %s", j.model, j.seat.name, cars[j.car].model,
                tostring(N("ENTITY::_GET_CARRIABLE_ENTITY_CARRY_TYPE", "h->i32", j.bag)), tostring(N("ENTITY::GET_CARRIABLE_ENTITY_STATE", "h->i32", j.bag)), j.slot, tostring(j.cash))
            if Config.keep_car then
                pin(j.car)
                pin(j.bag)
            end
            fix_to_seat(j.bag, j.car, j.seat)
            j.entry = { bag = j.bag, car = j.car, seat = j.seat, model = j.model, slot = j.slot, cash = j.cash, far = 0.0, age = 0.0 }
            stored[#stored + 1] = j.entry
        else
            free_bag(j.bag)
            put_beside(j.car, j.seat, j.bag, 0.45)
            N("TASK::TASK_CARRIABLE", "h,i32,h,i32,i32->", j.bag, 0, ped, j.slot, CARRY_NOW)
        end
        j.step = 2
    elseif j.step == 2 and j.t >= SHUT_TIME then
        j.step = 3
        if j.opened then
            if j.by_hand and exists(j.car) and not far_from(ped, j.car) and door_by_hand(ped, j.car, j.seat, false) then
                j.step, j.t = 4, 0.0
            else
                door_shut(j.car, j.seat)
                j.opened = false
            end
        end
    elseif j.step == 4 then      -- your character is shutting the door
        if not exists(j.car) or door_angle(j.car, j.seat) < 0.05 then
            log("door shut by hand after %.1f s", j.t)
            j.opened = false
            j.step, j.t = 3, CHECK_TIME * 0.6
        elseif j.t >= HAND_TIME or far_from(ped, j.car) or is_dead(ped) then
            gave_up[false] = true
            log("the door was not shut by hand in %.1f s: from now on it shuts by itself", j.t)
            free_hands(ped, "the door stayed open")
            door_shut(j.car, j.seat)
            j.opened = false
            j.step, j.t = 3, CHECK_TIME * 0.6
        end
    elseif j.step == 3 and j.t >= CHECK_TIME then
        if j.kind == "put" then
            if attached(j.bag, j.car) then
                log("the bag is on the seat (%d stored)", #stored)
            else
                drop(j.entry, "it did not stay on the seat")
            end
        else
            local e = j.entry
            if attached(j.bag, ped) then
                log("TAKE bag %s: back in your hands after %.0f s, farthest %.0f m, cash %s then, %s now", j.model, e.age, e.far, tostring(e.cash), tostring(cash()))
            else
                log("TAKE bag %s: it is on the ground by the door (state %s). Pick it up with the game's own button.", j.model, tostring(N("ENTITY::GET_CARRIABLE_ENTITY_STATE", "h->i32", j.bag)))
            end
            forget(e)
        end
        end_job()
    end
end

-- ------------------------------------------------------------------ looking after stored bags

local function watch(ped, dt)
    local px, py, pz = coords(ped)
    for i = #stored, 1, -1 do
        local e = stored[i]
        e.age = e.age + dt
        if not exists(e.bag) then
            log("LOST bag %s after %.0f s, farthest %.0f m from the car. Car still there: %s", e.model, e.age, e.far, tostring(exists(e.car)))
            forget(e)
        elseif not exists(e.car) then
            drop(e, "the car is gone")
        elseif is_dead(e.car) then
            drop(e, "the car is wrecked", 1.6)
        elseif not attached(e.bag, e.car) then
            log("bag %s left the seat without this mod: %s", e.model, attached(e.bag, ped) and "you took it with the game's own button" or "it lies loose")
            free_bag(e.bag)
            forget(e)
        else
            local x, y, z = coords(e.car)
            if x and px then
                e.far = max(e.far, sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
            end
            if sitter(e.car, e.seat) then
                local other
                for _, s in ipairs(cars[e.car] and cars[e.car].seats or {}) do
                    if s.id ~= e.seat.id and not bag_on(e.car, s) and not sitter(e.car, s) then
                        other = s
                    end
                end
                if other then
                    e.seat = other
                    fix_to_seat(e.bag, e.car, other)
                    log("somebody needs the seat: bag %s moved to the %s seat", e.model, other.name)
                elseif (N("ENTITY::GET_ENTITY_SPEED", "h->f32", e.car) or 0) < 1.0 then
                    drop(e, "somebody needs the seat and the other one is taken")
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ every tick

local on = Config.enabled ~= false
local ask = {}
local scan, look, money, last_cash = 0.0, 0.0, 0.0, nil

local function tick(dt)
    dt = type(dt) == "number" and dt > 0 and dt < 1 and dt or 0.033
    pcall(GameUI.update)
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    if not exists(ped) then
        hide_button()
        return
    end
    if ask.drop_all then
        ask.drop_all = nil
        hide_button()
        for i = #stored, 1, -1 do
            drop(stored[i], "you asked for it in the menu")
        end
        job = nil
    end
    look = look + dt
    if look >= 0.25 then
        if job == nil and #stored > 0 then
            watch(ped, look)
        end
        look = 0.0
    end
    -- did money come in while bags were on the seats? This answers whether they keep their worth.
    money = money + dt
    if money >= 2.0 then
        money = 0.0
        local now = #stored > 0 and cash() or nil
        if now and last_cash and now ~= last_cash then
            log("cash went from %s to %s with %d bag(s) on the seats", tostring(last_cash), tostring(now), #stored)
        end
        last_cash = now
    end
    if job then
        pressed = nil
        run_job(ped, dt)
        return
    end
    rest = max(0.0, rest - dt)
    if pressed then
        local p = pressed
        pressed = nil
        hide_button()
        if on and rest <= 0 then
            start_job(ped, p)
        end
        return
    end
    scan = scan + dt
    if scan < 0.15 then
        return
    end
    scan = 0.0
    if not on or rest > 0 or is_dead(ped) or N("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, true, false, true) ~= false then
        hide_button()
        return
    end
    local bag = carried(ped)
    if not bag and #stored == 0 then
        hide_button()
        return
    end
    local car, seat = find_spot(ped)
    if not car then
        hide_button()
    elseif bag_on(car, seat) then
        show_button("take", car, seat)
    elseif bag and not sitter(car, seat) then
        show_button("put", car, seat)
    else
        hide_button()
    end
end

vise.on_tick(function(dt)
    local ok, why = pcall(tick, dt)
    if not ok then
        log_once("tick" .. tostring(why), "ERROR: %s", tostring(why))
    end
end)

if type(vise.ui) == "table" and type(vise.ui.on_menu) == "function" then
    vise.ui.on_menu(function()
        vise.ui.window("Back Seat Bags", function()
            vise.ui.text(string.format("Version %s. Bags on seats: %d", VERSION, #stored))
            local now = vise.ui.checkbox("Back seat button", on)
            if type(now) == "boolean" then
                on = now
            end
            if vise.ui.button("Put every bag beside the car") then
                ask.drop_all = true
            end
        end)
    end)
end

vise.on_unload(function(reason)
    if reason == "shutdown" then
        return                   -- the game itself is closing
    end
    hide_button()
    if job and job.kind == "put" and job.opened then
        door_shut(job.car, job.seat)
    end
    for i = #stored, 1, -1 do
        drop(stored[i], "the script stopped")
    end
end)

log("v%s ready", VERSION)
