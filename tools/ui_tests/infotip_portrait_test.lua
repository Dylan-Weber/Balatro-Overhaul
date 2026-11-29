-- Where a card description's extra tips (info_queue boxes) go when there is no room beside it.
-- Builds a real card popup UIBox with the game's own engine and places its tips with the real
-- tip_ux.lua, in a portrait sized room.
-- Bug this guards: on a phone in portrait a wide description (Cryptid's code cards, tags with four
-- tips) has no room on either side, and the right edge clamp pushed the tips over the description.
local fails, passes = 0, 0
local function ok(cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL " .. msg) end
end

local ROOM_WIDTH, ROOM_HEIGHT = 10.8, 24.25
love = {graphics = {getDimensions = function() return 411, 923 end}, timer = {getTime = function() return 0 end}}
G = {
  TILESIZE = 20, TILESCALE = 2.303, MENU_ZOOM = 1.3, TILE_W = ROOM_WIDTH, TILE_H = 24.85,
  ID = 1, I = {UIBOX = {}, NODE = {}, MOVEABLE = {}, POPUP = {}, CARD = {}, SPRITE = {}, UIBOX_ROOT = {}},
  SETTINGS = {paused = false},
  TIMERS = {REAL = 0, TOTAL = 0}, FRAMES = {MOVE = 0, DRAW = 0}, exp_times = {xy = 0, scale = 0, r = 0, max_vel = 70},
  STAGES = {MAIN_MENU = 1, RUN = 2}, STAGE = 1, STAGE_OBJECTS = {{}, {}}, MOVEABLES = {},
  UIT = {T = 1, B = 2, C = 3, R = 4, O = 5, ROOT = 7, S = 8, I = 9, padding = 0},
  C = setmetatable({}, {__index = function() return {0, 0, 0, 1} end}),
  FUNCS = {}, UIDEF = {},
  CONTROLLER = {clicked = {}, focused = {}, dragging = {}, hovering = {}, released_on = {}, cursor_down = {}, cursor_up = {}, cursor_hover = {}},
}
function EMPTY(table_to_clear)
  for key in pairs(table_to_clear or {}) do table_to_clear[key] = nil end
  return table_to_clear or {}
end
G.ROOM = {T = {x = 0, y = 0, w = ROOM_WIDTH, h = ROOM_HEIGHT}}
G.ROOM_ATTACH = {T = {x = 0, y = 0, w = ROOM_WIDTH, h = ROOM_HEIGHT}, VT = {x = 0, y = 0, w = ROOM_WIDTH, h = ROOM_HEIGHT}}

for _, engine_file in ipairs({"object", "node", "moveable", "ui"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
G.ROOM_ATTACH = Moveable{T = {0, 0, ROOM_WIDTH, ROOM_HEIGHT}}
QOL = {feature = function(_, module_table) return module_table end}
local TipUX = dofile("assets/functions/qol/tip_ux.lua")

local function info_tip_boxes(count, width, height)
  local boxes = {}
  for index = 1, count do
    boxes[index] = {n = G.UIT.R, config = {align = "cm", minw = width, minh = height}, nodes = {}}
  end
  return boxes
end

-- A card popup like G.UIDEF.card_h_popup: a column holding the description, whose tips go in
-- ref_table for G.FUNCS.show_infotip. It sits over a card at (card_x, card_y).
local function card_popup(description_width, card_x, card_y, tips)
  local card_spot = Moveable{T = {card_x, card_y, 2.4, 3.2}}
  local popup = UIBox{definition = {n = G.UIT.ROOT, config = {align = "cm"}, nodes = {
    {n = G.UIT.C, config = {align = "cm", ref_table = tips}, nodes = {
      {n = G.UIT.R, config = {minw = description_width, minh = 3}, nodes = {}},
    }},
  }}, config = {align = "tm", offset = {x = 0, y = -0.1}, major = card_spot, lr_clamp = true}}
  popup:move_with_major(0)
  popup:lr_clamp()
  local description_column = popup.UIRoot.children[1]
  popup.UIRoot:set_alignments()
  return popup, description_column
end

-- Moves the tips box the way the game does on the next frame, clamp included.
local function settle(tips_box)
  tips_box:move_with_major(0)
  if tips_box.alignment.lr_clamp then tips_box:lr_clamp() end
  return tips_box.T
end

local function overlaps(first, second)
  return first.x < second.x + second.w - 0.001 and second.x < first.x + first.w - 0.001
    and first.y < second.y + second.h - 0.001 and second.y < first.y + first.h - 0.001
end

-- A wide description over a card near the bottom: no room left or right, so the tips go above it.
local _, wide_column = card_popup(7, 4.2, 18, info_tip_boxes(1, 4, 1.5))
TipUX.place_infotip(wide_column)
local wide_tips = settle(wide_column.children.info)
ok(not overlaps(wide_tips, wide_column.T), "tips beside a wide description do not cover it")
ok(wide_tips.y + wide_tips.h <= wide_column.T.y + 0.001, "with more room above, the tips go above the description")
ok(wide_tips.x >= 0 and wide_tips.x + wide_tips.w <= ROOM_WIDTH + 0.001, "the tips stay on screen")

-- The same near the top of the screen: the tips go below.
local _, top_column = card_popup(7, 4.2, 5, info_tip_boxes(1, 4, 1.5))
TipUX.place_infotip(top_column)
local top_tips = settle(top_column.children.info)
ok(not overlaps(top_tips, top_column.T), "tips beside a wide description near the top do not cover it")
ok(top_tips.y >= top_column.T.y + top_column.T.h - 0.001, "with more room below, the tips go below the description")

-- Several tips stacked (a tag that names four other tags).
local _, stacked_column = card_popup(6.5, 4.2, 18, info_tip_boxes(4, 3.5, 1.2))
TipUX.place_infotip(stacked_column)
local stacked_tips = settle(stacked_column.children.info)
ok(not overlaps(stacked_tips, stacked_column.T), "a stack of tips does not cover the description")

-- A narrow description on the right still gets its tips on the left, like before.
local _, narrow_column = card_popup(3, 7.5, 12, info_tip_boxes(1, 3, 1.5))
TipUX.place_infotip(narrow_column)
local narrow_tips = settle(narrow_column.children.info)
ok(narrow_tips.x + narrow_tips.w <= narrow_column.T.x + 0.001, "with room on the left, the tips stay left of the description")
ok(math.abs(narrow_tips.y + narrow_tips.h / 2 - (narrow_column.T.y + narrow_column.T.h / 2)) < 0.01, "tips on the left are centred on the description")

-- A narrow description on the left: the tips go to its right.
local _, left_column = card_popup(3, 0.2, 12, info_tip_boxes(1, 3, 1.5))
TipUX.place_infotip(left_column)
local left_tips = settle(left_column.children.info)
ok(left_tips.x >= left_column.T.x + left_column.T.w - 0.001, "with no room on the left, the tips go right of the description")

print(string.format("infotip_portrait_test: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
