-- Portrait shop: order of the Reroll and Next Round buttons.
-- Runs the real portrait.lua on a shop definition laid out like vanilla G.UIDEF.shop.
-- Since 2.1.2 portrait puts Reroll on the left and Next Round on the right, so Next Round is
-- harder to hit by mistake. Settings > Interface > "Next Round on Left" (GRAPHICS.portrait_next_round_left)
-- puts them back in the old order.
local fails, passes = 0, 0
local function ok(cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL " .. msg) end
end

love = {graphics = {getDimensions = function() return 411, 923 end}, timer = {getTime = function() return 0 end}}
G = {
  TILESIZE = 20, TILESCALE = 2.303, MENU_ZOOM = 1.3, TILE_W = 10.8, TILE_H = 24.85,
  CARD_W = 2.4 * 35 / 41, CARD_H = 2.4 * 47 / 41,
  ID = 1, I = {UIBOX = {}, NODE = {}, MOVEABLE = {}, POPUP = {}, CARD = {}, SPRITE = {}, UIBOX_ROOT = {}},
  SETTINGS = {paused = false, GRAPHICS = {}},
  TIMERS = {REAL = 0, TOTAL = 0}, FRAMES = {MOVE = 0, DRAW = 0}, exp_times = {xy = 0, scale = 0, r = 0},
  STAGES = {MAIN_MENU = 1, RUN = 2}, STAGE = 2, STAGE_OBJECTS = {{}, {}}, MOVEABLES = {},
  UIT = {T = 1, B = 2, C = 3, R = 4, O = 5, ROOT = 7, S = 8, I = 9, padding = 0},
  C = setmetatable({}, {__index = function() return {0, 0, 0, 1} end}),
  FUNCS = {}, UIDEF = {},
  CONTROLLER = {clicked = {}, focused = {}, dragging = {}, hovering = {}, released_on = {}, cursor_down = {}, cursor_up = {}, cursor_hover = {}},
}
function EMPTY(t)
  for k in pairs(t or {}) do t[k] = nil end
  return t or {}
end
G.ROOM = {T = {x = 0, y = 0, w = 10.8, h = 24.25}}
G.ROOM_ATTACH = {T = {x = 0, y = 0, w = 10.8, h = 24.25}, VT = {x = 0, y = 0, w = 10.8, h = 24.25}}
for _, engine_file in ipairs({"object", "node", "moveable", "ui"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
G.ROOM_ATTACH = Moveable{T = {0, 0, 10.8, 24.25}}
package.preload["overhaul.hooks"] = function() return dofile("assets/overhaul/hooks.lua") end

-- The shop as vanilla G.UIDEF.shop lays it out: Next Round above Reroll in one column, the jokers
-- beside them, then a spacer and the vouchers / boosters row.
local function vanilla_shop()
  return {n = G.UIT.ROOT, config = {align = 'cl', colour = G.C.CLEAR}, nodes = {
    {n = G.UIT.C, config = {align = "cm", padding = 0.1, r = 0.1}, nodes = {
      {n = G.UIT.R, config = {align = "cm", padding = 0.05}, nodes = {
        {n = G.UIT.C, config = {align = "cm", padding = 0.1}, nodes = {
          {n = G.UIT.R, config = {id = 'next_round_button', align = "cm", minw = 2.8, minh = 1.5, r = 0.15, button = 'toggle_shop', hover = true}, nodes = {}},
          {n = G.UIT.R, config = {align = "cm", minw = 2.8, minh = 1.6, r = 0.15, button = 'reroll_shop', hover = true}, nodes = {}},
        }},
        {n = G.UIT.C, config = {align = "cm", padding = 0.2, r = 0.2, minw = 8.2}, nodes = {}},
      }},
      {n = G.UIT.R, config = {align = "cm", minh = 0.2}, nodes = {}},
      {n = G.UIT.R, config = {align = "cm", padding = 0.1}, nodes = {
        {n = G.UIT.C, config = {align = "cm", padding = 0.15, r = 0.2}, nodes = {}},
        {n = G.UIT.C, config = {align = "cm", padding = 0.15, r = 0.2}, nodes = {}},
      }},
    }},
  }}
end
G.UIDEF.shop = vanilla_shop

dofile("assets/functions/portrait.lua")
local P = PORTRAIT
P.active = true

local function button_order(def)
  local row1 = def.nodes[1].nodes[1]
  local buttons = row1.nodes[1]
  local order = {}
  for i, b in ipairs(buttons.nodes) do
    order[i] = b.config.id == 'next_round_button' and 'next_round' or b.config.button == 'reroll_shop' and 'reroll' or '?'
  end
  return table.concat(order, ","), buttons
end

ok(type(P.next_round_left) == 'function', "portrait.lua has P.next_round_left")

-- Default (setting not set yet, as in an old save): Reroll left, Next Round right.
local order, buttons = button_order(G.UIDEF.shop())
ok(order == "reroll,next_round", "default order is Reroll then Next Round, got " .. order)
ok(buttons.n == G.UIT.R, "the buttons sit side by side in one row")

G.SETTINGS.GRAPHICS.portrait_next_round_left = false
order = button_order(G.UIDEF.shop())
ok(order == "reroll,next_round", "setting off: Reroll then Next Round, got " .. order)

-- Setting on: the old order, Next Round left.
G.SETTINGS.GRAPHICS.portrait_next_round_left = true
order, buttons = button_order(G.UIDEF.shop())
ok(order == "next_round,reroll", "setting on: Next Round then Reroll, got " .. order)
ok(buttons.n == G.UIT.R, "setting on: the buttons still sit side by side in one row")
for _, b in ipairs(buttons.nodes) do ok(b.n == G.UIT.C, "setting on: each button is a column of the row") end

-- Landscape is untouched either way: vanilla's column, Next Round on top.
P.active = false
for _, value in ipairs({false, true}) do
  G.SETTINGS.GRAPHICS.portrait_next_round_left = value
  order, buttons = button_order(G.UIDEF.shop())
  ok(order == "next_round,reroll" and buttons.n == G.UIT.C, "landscape keeps vanilla's column with setting " .. tostring(value) .. ", got " .. order)
end

-- The settings defaults give old saves the setting turned off.
G.SETTINGS = {GRAPHICS = {}}
local catalog = io.open("assets/functions/settings/catalog.lua"):read("*a")
ok(catalog:find("if GR.portrait_next_round_left == nil then GR.portrait_next_round_left = false end", 1, true) ~= nil, "settings default the setting to off")
ok(catalog:find("id = 'set_portrait_next_round_left'", 1, true) ~= nil, "settings show a Next Round on Left toggle")

print(string.format("portrait_shop_button_order_test: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
