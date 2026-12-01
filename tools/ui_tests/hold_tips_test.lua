-- Holding a card on touch lays out the tips its description names ({T:key}), which the game
-- only opens for a mouse hover. Builds real UIBoxes with the game's engine and runs the real
-- functions/qol/hold_tips.lua on them.
-- Case this guards: Cryptid's Chocolate Die lists its ten events as hover-only numbers
-- ("Hover for info"), so on a phone there was no way to read them.
local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end

local game_updates = 0
local clock_seconds = 0
love = {
  graphics = {getDimensions = function() return 411, 923 end, newText = function() return {} end},
  timer = {getTime = function() return clock_seconds end},
  update = function() game_updates = game_updates + 1 end,
}
G = {
  TILESIZE = 20, TILESCALE = 2.303, MENU_ZOOM = 1.3, TILE_W = 10.8, TILE_H = 24.85,
  ID = 1, I = {UIBOX = {}, NODE = {}, MOVEABLE = {}, POPUP = {}, CARD = {}, SPRITE = {}, UIBOX_ROOT = {}, ALERT = {}},
  SETTINGS = {paused = false},
  TIMERS = {REAL = 0, TOTAL = 0}, FRAMES = {MOVE = 0, DRAW = 0}, exp_times = {xy = 0, scale = 0, r = 0},
  STAGES = {MAIN_MENU = 1, RUN = 2}, STAGE = 1, STAGE_OBJECTS = {{}, {}}, MOVEABLES = {},
  UIT = {T = 1, B = 2, C = 3, R = 4, O = 5, ROOT = 7, S = 8, I = 9, padding = 0},
  C = setmetatable({UI = setmetatable({}, {__index = function() return {0, 0, 0, 1} end})},
    {__index = function() return {0, 0, 0, 1} end}),
  FUNCS = {}, UIDEF = {},
  CONTROLLER = {clicked = {}, focused = {}, dragging = {}, hovering = {}, released_on = {}, cursor_down = {}, cursor_up = {}, cursor_hover = {}},
}
function EMPTY(table_to_clear)
  for key in pairs(table_to_clear or {}) do table_to_clear[key] = nil end
  return table_to_clear or {}
end
function play_sound() end
-- The game's remove_all (functions/misc_functions.lua), which UIBox removal calls.
function remove_all(nodes)
  for index = #nodes, 1, -1 do
    local node = table.remove(nodes, index)
    if node and node.children then remove_all(node.children) end
    if node then node:remove() end
  end
  for _, node in pairs(nodes) do
    if node.children then remove_all(node.children) end
    node:remove()
  end
end
-- A font that measures every character 10 pixels wide, enough for the layout to run.
G.LANG = {font = {FONT = {getWidth = function(_, text) return 10 * #text end, getHeight = function() return 20 end},
  squish = 1, FONTSCALE = 0.1, TEXT_HEIGHT_SCALE = 1}}
G.ROOM = {T = {x = 0, y = 0, w = 10.8, h = 24.25}}
G.ROOM_ATTACH = {T = {x = 0, y = 0, w = 10.8, h = 24.25}, VT = {x = 0, y = 0, w = 10.8, h = 24.25}}

for _, engine_file in ipairs({"object", "node", "moveable", "ui"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
G.ROOM_ATTACH = Moveable{T = {0, 0, 10.8, 24.25}}
G.CURSOR = {T = {x = 3, y = 12}}

Card = Moveable:extend()
function Card:stop_hover() Node.stop_hover(self) end

local is_touch = true
UIK = {thumb = function() return is_touch end}

-- Stands in for the game's detailed tip box (a description generated from the tooltip's key).
local rendered_tooltip_keys = {}
local tip_width, tip_height = 3, 1.5
function create_UIBox_detailed_tooltip(tooltip)
  rendered_tooltip_keys[#rendered_tooltip_keys + 1] = tooltip.key
  return {n = G.UIT.ROOT, config = {align = "cm"}, nodes = {
    {n = G.UIT.R, config = {align = "cm", minw = tip_width, minh = tip_height, tooltip_key = tooltip.key}, nodes = {}},
  }}
end
function localize(args) return args.key == "j_cry_chocolate_dice" and "Chocolate Die" or "ERROR" end

QOL = {feature = function(_, module) return module end}
local HoldTips = dofile("assets/functions/qol/hold_tips.lua")
HoldTips.init()

local function event_tooltip(number) return {key = "ev_cry_choco" .. number, set = "Other"} end

-- A row of "1 2 3 4 5" style text, each number naming its event, like the Chocolate Die's
-- "Possible Events" side tip; the number 1 shows up twice to check repeats are dropped.
local function event_numbers_row(first_number, last_number)
  local nodes = {}
  for number = first_number, last_number do
    nodes[#nodes + 1] = {n = G.UIT.C, config = {align = "cm", minw = 0.3, minh = 0.3, detailed_tooltip = event_tooltip(number)}, nodes = {}}
  end
  return {n = G.UIT.R, config = {align = "cm"}, nodes = nodes}
end

-- Objects a description definition makes up front, like card_h_popup's Moveable.
local made_objects = {}
local function made_object()
  local object = Moveable{T = {0, 0, 1, 1}}
  made_objects[#made_objects + 1] = object
  return object
end

-- What G.UIDEF.card_h_popup returns: the main description, plus a show_infotip node whose
-- ref_table holds the side tips (the Chocolate Die's "Possible Events" box).
function G.UIDEF.card_h_popup(card)
  local description = card.ability_UIBox_table
  local side_tip = {n = G.UIT.C, config = {align = "cm", func = "show_infotip", object = made_object(),
    ref_table = description.side_tips}, nodes = {}}
  return {n = G.UIT.ROOT, config = {align = "cm"}, nodes = {
    {n = G.UIT.R, config = {align = "cm"}, nodes = {
      side_tip,
      -- a missing name row leaves a hole before the badge, as card_h_popup's rows can
      {n = G.UIT.C, config = {align = "cm", minw = 3, minh = 2}, nodes = {
        nil,
        {n = G.UIT.O, config = {object = made_object()}},
      }},
    }},
  }}
end

local function test_card(key, side_tips)
  local card = Card{T = {2, 10, 2, 3}}
  card.config = {center = {key = key, set = "Joker"}}
  card.states.drag.can = true
  -- on touch a held joker has no h_popup, so the tips must come from the description
  card.generate_UIBox_ability_table = function() return {side_tips = side_tips} end
  return card
end

local function chocolate_die_card()
  return test_card("j_cry_chocolate_dice", {
    {n = G.UIT.R, config = {align = "cm"}, nodes = {event_numbers_row(1, 5), nil, event_numbers_row(6, 10), event_numbers_row(1, 1)}},
  })
end

local function plain_card()
  return test_card("j_joker", nil)
end

local press_count = 0
local function press(card)
  press_count = press_count + 1
  G.CONTROLLER.is_cursor_down = true
  G.CONTROLLER.cursor_down = {T = {x = 3, y = 12}, time = press_count, handled = true, target = card}
  G.CONTROLLER.dragging = {target = card, handled = true}
  card.states.drag.is = true
  G.CURSOR.T.x, G.CURSOR.T.y = 3, 12
end
local function next_frame(frame_seconds, game_dt)
  clock_seconds = clock_seconds + frame_seconds
  love.update(game_dt or frame_seconds)
end
local function release()
  G.CONTROLLER.is_cursor_down = false
  next_frame(0.016)
end
local function hold_for(seconds)
  local frame_seconds = 0.05
  for _ = 1, math.floor(seconds / frame_seconds + 0.5) do next_frame(frame_seconds) end
end

local function box_rows()
  local panel = HoldTips.box:get_UIE_by_ID("hold_tips_panel")
  local tip_rows = {}
  for _, row in ipairs(panel.children) do
    local first_cell = row.children[1]
    local tip = first_cell and first_cell.children and first_cell.children[1]
    if tip and tip.config.tooltip_key then tip_rows[#tip_rows + 1] = row end
  end
  return panel, tip_rows
end

-- What the tooltips walk finds.
local die = chocolate_die_card()
local found = HoldTips.card_tooltips(die)
ok(#found == 10, "finds the ten events once each, got " .. #found)
local in_order = true
for number = 1, 10 do in_order = in_order and found[number] and found[number].key == "ev_cry_choco" .. number end
ok(in_order, "keeps the events in reading order")
ok(#HoldTips.card_tooltips(plain_card()) == 0, "a card with no named tips has nothing to show")
local objects_removed = #made_objects > 0
for _, object in ipairs(made_objects) do objects_removed = objects_removed and object.REMOVED end
ok(objects_removed, "objects the read-only description made are removed again")

-- A short press does nothing; holding past a second opens the box.
ok(game_updates == 0, "no frames run yet")
press(die)
hold_for(0.6)
ok(HoldTips.box == nil, "no box after 0.6 seconds")
hold_for(0.5)
ok(game_updates > 0, "the game's own update still runs every frame")
ok(HoldTips.box ~= nil, "the box opens after holding for over a second")
ok(G.CONTROLLER.dragging.target == nil and not die.states.drag.is, "the hold stops dragging the card")
ok(G.CONTROLLER.cursor_down.target == nil, "lifting the finger won't click or select the card")
ok(die.children.h_popup == nil, "the card's own tip is put away under the box")
ok(#rendered_tooltip_keys >= 10 and rendered_tooltip_keys[1] == "ev_cry_choco1" and rendered_tooltip_keys[10] == "ev_cry_choco10",
  "all ten events are drawn, first to last")

local panel, tip_rows = box_rows()
ok(#tip_rows == 10 and HoldTips.box.hold_tips_scale == 1, "small tips fit portrait in one column at full size, got "
  .. #tip_rows .. " rows at " .. tostring(HoldTips.box.hold_tips_scale))
ok(HoldTips.box.draw == HoldTips.draw, "the box draws the dimmed backdrop itself")
ok(not HoldTips.box.states.collide.can and not panel.states.collide.can and not tip_rows[1].children[1].states.collide.can,
  "nothing in the box catches taps, so they can't reach the tips' mouse-only hovers")
local title_found = false
for _, row in ipairs(HoldTips.box:get_UIE_by_ID("hold_tips_panel").children) do
  local text_node = row.children[1]
  if text_node and text_node.config.text == "Chocolate Die" then title_found = true end
end
ok(title_found, "the box is titled with the card's name")

release()
ok(HoldTips.box ~= nil, "the box stays open after lifting the finger")

-- The next tap closes it, and does nothing to what's underneath (here the joker beside it).
local joker_under_box = plain_card()
press(joker_under_box)
next_frame(0.016)
ok(HoldTips.box == nil, "the next tap closes the box")
ok(G.CONTROLLER.cursor_down.target == nil and G.CONTROLLER.dragging.target == nil and not joker_under_box.states.drag.is,
  "and that tap doesn't drag or click what's under the box")
hold_for(1.2)
ok(HoldTips.box == nil, "holding on after the closing tap doesn't open anything")
release()

-- Holding again from the same press doesn't reopen it; a new press does.
press(die)
hold_for(1.2)
ok(HoldTips.box ~= nil, "a new hold opens it again")
HoldTips.close()
hold_for(1.2)
ok(HoldTips.box == nil, "the same press doesn't reopen it once closed")
release()

-- Real event tips are wide and tall: pick the column count that shrinks them least.
tip_width, tip_height = 7, 3
local function check_layout(room_width, room_height, expected_columns, label)
  G.ROOM.T.w, G.ROOM.T.h = room_width, room_height
  local layout_die = chocolate_die_card()
  press(layout_die)
  hold_for(1.2)
  local _, rows = box_rows()
  local scale = HoldTips.box.hold_tips_scale
  local panel = HoldTips.box:get_UIE_by_ID("hold_tips_panel")
  ok(#rows[1].children == expected_columns, label .. ": " .. expected_columns .. " to a row, got " .. #rows[1].children)
  ok(scale < 1 and panel.T.w * scale <= room_width * 0.951 and panel.T.h * scale <= room_height * 0.951,
    label .. ": shrunk to fit the screen, scale " .. scale)
  HoldTips.close()
  release()
end
check_layout(10.8, 24.25, 2, "portrait")
check_layout(20, 11.5, 3, "landscape")
G.ROOM.T.w, G.ROOM.T.h = 10.8, 24.25
tip_width, tip_height = 3, 1.5

-- A slow phone: the game caps dt at 0.1, but the hold is a real second, not ten frames.
local slow_die = chocolate_die_card()
press(slow_die)
for _ = 1, 3 do next_frame(0.25, 0.1) end
ok(HoldTips.box == nil, "no box after 0.75 real seconds of slow frames")
for _ = 1, 2 do next_frame(0.25, 0.1) end
ok(HoldTips.box ~= nil, "opens after a real second even though the frames only added up 0.5")
HoldTips.close()
release()

-- Moving the finger is a drag, not a hold.
local dragged_die = chocolate_die_card()
press(dragged_die)
hold_for(0.3)
G.CURSOR.T.x = 4
hold_for(1.2)
ok(HoldTips.box == nil, "dragging the card around doesn't open the box")
ok(G.CONTROLLER.dragging.target == dragged_die, "and leaves the drag alone")
release()

-- A card with nothing to show keeps its drag.
local joker = plain_card()
press(joker)
hold_for(1.2)
ok(HoldTips.box == nil, "a plain card opens nothing")
ok(G.CONTROLLER.dragging.target == joker and G.CONTROLLER.cursor_down.target == joker, "and keeps its drag and click")
release()

-- With a mouse the game's own hover already opens these tips.
is_touch = false
local mouse_die = chocolate_die_card()
press(mouse_die)
hold_for(1.2)
ok(HoldTips.box == nil, "a mouse hold opens nothing")
release()
is_touch = true

-- Pressing on something that isn't a card does nothing.
press(G.ROOM_ATTACH)
hold_for(1.2)
ok(HoldTips.box == nil, "a hold on the background opens nothing")
release()

-- The card going away (sold, destroyed) closes the box.
local sold_die = chocolate_die_card()
press(sold_die)
hold_for(1.2)
ok(HoldTips.box ~= nil, "opens for the card about to go")
release()
sold_die.REMOVED = true
next_frame(0.016)
ok(HoldTips.box == nil, "the box closes once its card is gone")

print(string.format("hold_tips_test: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
