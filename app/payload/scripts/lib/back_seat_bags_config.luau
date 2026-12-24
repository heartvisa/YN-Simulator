--!nonstrict
-- Back Seat Bags - settings. Save the file and the script picks the changes up by itself.
local Config = {}

Config.enabled = true

-- Words on the walk-up button
Config.text_put = "Put Bag on Back Seat"
Config.text_take = "Take Bag"

-- Where a bag sits, measured from the seat: right, forward, up (metres) and its turn (radians).
-- These are the numbers the game itself uses when it puts a bag on the front passenger seat.
Config.seat_offset = { x = 0.0, y = 0.08, z = -0.135 }
Config.seat_turn = 1.5708

Config.min_size = 0.18           -- smaller things than this are not treated as bags (longest side, metres)
Config.max_size = 1.30           -- longer things than this do not go on a seat
Config.front_gap = 0.25          -- the button starts this far behind the front edge of the back door, so the front door stays free (metres)
Config.reach = 0.85              -- and it works over this length of the car from there (metres)
Config.side_reach = 0.90         -- how far from the side of the car you can stand (metres)
Config.animation = false         -- true = try to let your character open the door by hand first (does not work yet on game version 1.0.2.1)
Config.keep_car = true           -- the game does not clear away a car that has your bags in it

return Config
