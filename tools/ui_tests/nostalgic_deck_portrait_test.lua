-- Portrait run layout with Cryptid's Nostalgic deck, where G.consumeables is the same CardArea as G.jokers.
-- Runs the real portrait.lua layout and drag zones, and the real tally_joker.lua counter fit.
-- Bugs this guards:
--   * the merged joker row was moved down onto the deck's row, so the last Joker sat behind the deck;
--   * the Sell zone for the merged row covered the joker row itself instead of the row below it;
--   * the x/y counter under the joker row moved up and down while a Joker was dragged.
local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end
local function near(first_value, second_value) return math.abs(first_value - second_value) < 0.01 end

love = {graphics = {getDimensions = function() return 448, 997 end, getWidth = function() return 448 end, getHeight = function() return 997 end}, timer = {getTime = function() return 0 end}}
G = {
  TILESIZE = 20, TILESCALE = 1.931, MENU_ZOOM = 1, TILE_W = 10.8, TILE_H = 24.6,
  CARD_W = 2.4 * 35 / 41, CARD_H = 2.4 * 47 / 41,
  ID = 1, I = {UIBOX = {}, NODE = {}, MOVEABLE = {}, POPUP = {}, CARD = {}, SPRITE = {}, UIBOX_ROOT = {}},
  SETTINGS = {paused = false},
  TIMERS = {REAL = 0, TOTAL = 0}, FRAMES = {MOVE = 0, DRAW = 0}, exp_times = {xy = 0, scale = 0, r = 0},
  STAGES = {MAIN_MENU = 1, RUN = 2}, STAGE = 2, STAGE_OBJECTS = {{}, {}}, MOVEABLES = {},
  STATES = {SELECTING_HAND = 1, DRAW_TO_HAND = 2, HAND_PLAYED = 3, TUTORIAL = 4},
  UIT = {T = 1, B = 2, C = 3, R = 4, O = 5, ROOT = 7, S = 8, I = 9, padding = 0},
  C = setmetatable({}, {__index = function() return {0, 0, 0, 1} end}),
  FUNCS = {}, UIDEF = {},
  CONTROLLER = {clicked = {}, focused = {}, dragging = {}, hovering = {}, released_on = {}, cursor_down = {}, cursor_up = {}, cursor_hover = {}},
}
function EMPTY(table_to_clear)
  for key in pairs(table_to_clear or {}) do table_to_clear[key] = nil end
  return table_to_clear or {}
end
G.ROOM = {T = {x = 0.4, y = 0.4, w = 10.8, h = 24.6}}
G.ROOM_ATTACH = {T = {x = 0, y = 0, w = 10.8, h = 24.6}, VT = {x = 0, y = 0, w = 10.8, h = 24.6}}

for _, engine_file in ipairs({"object", "node", "moveable", "ui"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
G.ROOM_ATTACH = Moveable{T = {0, 0, 10.8, 24.6}}
package.preload["overhaul.hooks"] = function() return {wrap = function() end} end
dofile("assets/functions/portrait.lua")
local P = PORTRAIT
P.active = true

-- Landscape sizes like Game:start_run makes them; the Nostalgic deck's merged area spans both rows' widths.
local joker_width, consumable_width, row_height = 4.9 * G.CARD_W, 2.3 * G.CARD_W, 0.95 * G.CARD_H
local function new_area(width) return Moveable{T = {x = 0, y = 0, w = width, h = row_height}} end
local function start_run(nostalgic_deck)
  G.jokers = new_area(nostalgic_deck and joker_width + consumable_width or joker_width)
  G.consumeables = nostalgic_deck and G.jokers or new_area(consumable_width)
  G.deck = Moveable{T = {x = 0, y = 0, w = G.CARD_W, h = row_height}}
  G.hand = new_area(6 * G.CARD_W)
  G.play = new_area(5 * G.CARD_W)
  G.discard = new_area(G.CARD_W)
  G.DRAG_TARGETS = nil
  P.place_run()
end

local function bottom(box) return box.y + box.h end
local function right(box) return box.x + box.w end
local function overlaps(first_box, second_box)
  return first_box.x < right(second_box) and second_box.x < right(first_box)
    and first_box.y < bottom(second_box) and second_box.y < bottom(first_box)
end

-- a normal deck keeps its two rows: jokers on top, consumables and the deck under them
start_run(false)
local joker_row_y = G.jokers.T.y
local second_row_y = G.consumeables.T.y
ok(near(joker_row_y, P.band_bottom() + 0.3), "the joker row sits under the HUD")
ok(near(second_row_y, joker_row_y + row_height + P.ROW_GAP), "the consumable row is under the joker row")
ok(near(G.deck.T.y, second_row_y), "the deck is on the consumable row")
P.drag_targets({area = G.jokers})
ok(near(G.DRAG_TARGETS.J_sell.T.y, second_row_y - 0.2), "a normal deck sells Jokers on the row below them")
ok(near(G.DRAG_TARGETS.C_sell.T.y, joker_row_y - 0.2), "a normal deck sells consumables on the joker row")
P.drag_targets({area = G.consumeables})
ok(G.DRAG_TARGETS.C_use.T.y > bottom(G.consumeables.T), "a normal deck uses consumables below their row")

-- the Nostalgic deck keeps its merged row where the jokers go, and the deck on the row below
start_run(true)
ok(near(G.jokers.T.y, joker_row_y), "the merged row stays on the joker row, y " .. G.jokers.T.y .. " vs " .. joker_row_y)
ok(near(G.deck.T.y, second_row_y), "the deck stays on the second row")
ok(near(G.jokers.T.w, G.TILE_W - 2 * P.EDGE), "the merged row spans the screen")
ok(not overlaps(G.jokers.T, G.deck.T), "no Joker in the merged row sits behind the deck")
P.place_run()
ok(near(G.jokers.T.y, joker_row_y) and near(G.deck.T.y, second_row_y), "laying the run out again keeps both rows")

-- the Nostalgic deck's Sell zone is under the merged row, like a normal deck's joker Sell zone
P.drag_targets({area = G.jokers})
local sell_zone = G.DRAG_TARGETS.C_sell.T
ok(sell_zone.y >= bottom(G.jokers.T), "the Sell zone starts below the merged row, top " .. sell_zone.y .. " vs row bottom " .. bottom(G.jokers.T))
ok(near(sell_zone.y, second_row_y - 0.2), "the Sell zone is on the row below the jokers, like on a normal deck")
ok(right(sell_zone) <= G.deck.T.x, "the Sell zone stops left of the deck")
local use_zone = G.DRAG_TARGETS.C_use.T
ok(use_zone.y >= bottom(sell_zone), "the Use zone is below the Sell zone, not over it")
ok(not overlaps(use_zone, G.jokers.T), "the Use zone does not cover the merged row")

-- the multiplayer chat and emote buttons centre in the empty space left of the deck
local chat_box = UIBox{definition = {n = G.UIT.ROOT, config = {align = "cm", button = "mps_chat_open_run", minw = 1, minh = 0.6}, nodes = {}},
  config = {align = "tli", offset = {x = 0, y = 0}, major = G.ROOM_ATTACH}}
table.insert(G.I.UIBOX, chat_box)
P.place_floats()
ok(right(chat_box.T) <= G.deck.T.x and chat_box.T.x >= P.EDGE, "the chat button sits left of the deck, x " .. chat_box.T.x)
ok(chat_box.T.y >= bottom(G.jokers.T), "the chat button is below the merged row")

-- the x/y counter under the joker row holds still while a Joker is dragged
function mod_loc_register() end
Game = {update = function() end}
dofile("assets/functions/tally_joker.lua")
local TALLY = TALLY
local counter_spacer = {config = {h = 0.1}}
local counter_text = {T = {h = 0.3}}
local counter_row = {T = {y = bottom(G.jokers.T)}, config = {padding = 0.03}, children = {counter_spacer, counter_text}}
local recalculations = 0
G.jokers.children = {area_uibox = {UIRoot = {children = {{}, counter_row}}, states = {collide = {}}, recalculate = function() recalculations = recalculations + 1 end}}
local first_joker = {area = G.jokers, T = {x = P.EDGE, y = G.jokers.T.y, w = G.CARD_W, h = G.CARD_H}}
G.jokers.cards = {first_joker}
local tally_line = {T = {y = G.jokers.T.y + G.CARD_H - 0.1, h = 0.4}, states = {visible = true}}
TALLY.cards[first_joker] = {box = tally_line}

TALLY.fit_counter(true)
local resting_height = counter_spacer.config.h
ok(resting_height > 0.1, "the counter moves down to clear the first Joker's tally line")

G.CONTROLLER.dragging.target = first_joker
for drag_offset = -2, 2 do
  tally_line.T.y = G.jokers.T.y + G.CARD_H - 0.1 + drag_offset
  TALLY.fit_counter(true)
  ok(near(counter_spacer.config.h, resting_height), "the counter stays put with the Joker dragged " .. drag_offset .. " up or down")
end

G.CONTROLLER.dragging.target = nil
tally_line.T.y = G.jokers.T.y + G.CARD_H - 0.1
TALLY.fit_counter(true)
ok(near(counter_spacer.config.h, resting_height), "the counter is in the same place after the Joker is dropped")

-- dragging a card from another area (a hand card) still lets the counter follow the jokers
G.CONTROLLER.dragging.target = {area = G.hand}
tally_line.T.y = G.jokers.T.y + G.CARD_H + 0.4
TALLY.fit_counter(true)
ok(counter_spacer.config.h > resting_height, "a taller tally line still moves the counter while a hand card is dragged")

print(string.format("nostalgic_deck_portrait: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
