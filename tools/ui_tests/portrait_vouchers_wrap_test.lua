-- Portrait layout of Run Info > Vouchers.
-- Builds real UIBoxes with the game's own engine and runs the real portrait.lua on them.
-- Bug this guards: the tab's rows of 5 vouchers were too wide for portrait, so the reflow turned
-- each row into a column (one tall vertical line), or, when that made the menu too tall, undid it
-- and shrank one long horizontal line. Vouchers must wrap into rows that fill the panel width.
local fails, passes = 0, 0
local function ok(cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL " .. msg) end
end

-- Sizes read from the debug app on a Pixel 9 emulator in portrait.
love = {graphics = {getDimensions = function() return 411, 923 end}, timer = {getTime = function() return 0 end}}
G = {
  TILESIZE = 20, TILESCALE = 2.303, MENU_ZOOM = 1.3, TILE_W = 10.8, TILE_H = 24.85,
  CARD_W = 2.4 * 35 / 41, CARD_H = 2.4 * 47 / 41,
  ID = 1, I = {UIBOX = {}, NODE = {}, MOVEABLE = {}, POPUP = {}, CARD = {}, SPRITE = {}, UIBOX_ROOT = {}},
  SETTINGS = {paused = false},
  TIMERS = {REAL = 0, TOTAL = 0}, FRAMES = {MOVE = 0, DRAW = 0}, exp_times = {xy = 0, scale = 0, r = 0},
  STAGES = {MAIN_MENU = 1, RUN = 2}, STAGE = 2, STAGE_OBJECTS = {{}, {}}, MOVEABLES = {},
  UIT = {T = 1, B = 2, C = 3, R = 4, O = 5, ROOT = 7, S = 8, I = 9, padding = 0},
  C = setmetatable({}, {__index = function() return {0, 0, 0, 1} end}),
  FUNCS = {}, UIDEF = {},
  CONTROLLER = {clicked = {}, focused = {}, dragging = {}, hovering = {}, released_on = {}, cursor_down = {}, cursor_up = {}, cursor_hover = {}},
}
function EMPTY(table_to_clear)
  for key in pairs(table_to_clear or {}) do table_to_clear[key] = nil end
  return table_to_clear or {}
end
function remove_all(nodes)
  for node_index = #nodes, 1, -1 do
    local node = table.remove(nodes, node_index)
    if node and node.children then remove_all(node.children) end
    if node then node:remove() end
  end
  for _, node in pairs(nodes) do
    if node.children then remove_all(node.children) end
    node:remove()
  end
end
G.ROOM = {T = {x = 0, y = 0, w = 10.8, h = 24.25}}
G.ROOM_ATTACH = {T = {x = 0, y = 0, w = 10.8, h = 24.25}, VT = {x = 0, y = 0, w = 10.8, h = 24.25}}

for _, engine_file in ipairs({"object", "node", "moveable", "ui"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
G.ROOM_ATTACH = Moveable{T = {0, 0, 10.8, 24.25}}
package.preload["overhaul.hooks"] = function() return dofile("assets/overhaul/hooks.lua") end
local Hooks = require("overhaul.hooks")
local vouchers_tab_definition
G.UIDEF.used_vouchers = function(...) return vouchers_tab_definition(...) end
dofile("assets/functions/portrait.lua")
local P = PORTRAIT
P.active = true
P.read_need = function() return 0 end

-- A voucher CardArea as G.UIDEF.used_vouchers makes it: 1 card wide, or 1.33 when the upgrade
-- is redeemed too, 0.75 card tall once 10 or more pairs are shown.
local function voucher_area(pair_redeemed, voucher_total, single_width)
  local area = Moveable{T = {0, 0, (pair_redeemed and 1.33 or single_width or 1) * G.CARD_W, (voucher_total >= 10 and 0.75 or 1.07) * G.CARD_H}}
  area.config = {card_limit = 2, type = 'voucher', highlight_limit = 0}
  return area
end

-- The tab's definition, laid out like vanilla G.UIDEF.used_vouchers: rows of 5 voucher columns.
-- With cryptid_layout, like Cryptid's replacement: rows of 18, one voucher per column, half a
-- card wide.
function vouchers_tab_definition(voucher_total, cryptid_layout)
  local voucher_table_rows, voucher_tables = {}, {}
  local row_length = cryptid_layout and 18 or 5
  for voucher_index = 1, voucher_total do
    if voucher_index > 1 and (voucher_index - 1) % row_length == 0 then
      voucher_table_rows[#voucher_table_rows + 1] = {n = G.UIT.R, config = {align = "cm", padding = 0, no_fill = true}, nodes = voucher_tables}
      voucher_tables = {}
    end
    voucher_tables[#voucher_tables + 1] = {n = G.UIT.C, config = {align = "cm", padding = 0, no_fill = true}, nodes = {
      {n = G.UIT.O, config = {object = cryptid_layout and voucher_area(false, voucher_total, 0.5) or voucher_area(voucher_index % 3 == 0, voucher_total)}},
    }}
  end
  voucher_table_rows[#voucher_table_rows + 1] = {n = G.UIT.R, config = {align = "cm", padding = 0, no_fill = true}, nodes = voucher_tables}
  return {n = G.UIT.ROOT, config = {align = "cm", colour = G.C.CLEAR}, nodes = {
    {n = G.UIT.R, config = {align = "cm"}, nodes = {
      {n = G.UIT.O, config = {object = Moveable{T = {0, 0, 4, 0.6}}}},
    }},
    {n = G.UIT.R, config = {align = "cm", minh = 0.5}, nodes = {}},
    {n = G.UIT.R, config = {align = "cm", colour = G.C.BLACK, r = 1, padding = 0.15, emboss = 0.05}, nodes = {
      {n = G.UIT.R, config = {align = "cm"}, nodes = voucher_table_rows},
    }},
  }}
end

ok(Hooks.installed("portrait.used_vouchers"), "portrait.lua wraps G.UIDEF.used_vouchers")

-- Cryptid replaces G.UIDEF.used_vouchers after Overhaul has wrapped it, and Overhaul's own re-wrap
-- does not run in modded games. Portrait's update must wrap the replacement again.
local function wrapped_row_count(definition)
  local count = 0
  local function walk(node)
    if node.config and node.config.portrait_wrap then count = count + 1 end
    for _, child in ipairs(node.nodes or {}) do walk(child) end
  end
  walk(definition)
  return count
end
G.UIDEF.used_vouchers = function(...) return vouchers_tab_definition(...) end
ok(wrapped_row_count(G.UIDEF.used_vouchers(12)) == 0, "a replaced used_vouchers is no longer wrapped")
if P.keep_hooks then P.keep_hooks() end
ok(Hooks.installed("portrait.used_vouchers"), "P.keep_hooks wraps the replaced used_vouchers again")
ok(wrapped_row_count(G.UIDEF.used_vouchers(12)) == 1, "the replaced used_vouchers puts the vouchers in one wrap row")
local wrapped_once = G.UIDEF.used_vouchers
if P.keep_hooks then P.keep_hooks() end
ok(G.UIDEF.used_vouchers == wrapped_once, "P.keep_hooks leaves an installed hook alone")

-- The Run Info overlay around the tab: tab buttons above, Back button below.
local function run_info_overlay(tab_box)
  return UIBox{definition = {n = G.UIT.ROOT, config = {align = "cm", padding = 0.1}, nodes = {
    {n = G.UIT.C, config = {align = "cm", padding = 0.2}, nodes = {
      {n = G.UIT.R, config = {align = "cm", minw = 8, minh = 0.8}, nodes = {}},
      {n = G.UIT.R, config = {align = "cm", padding = 0.15}, nodes = {
        {n = G.UIT.O, config = {id = "tab_contents", object = tab_box}},
      }},
      {n = G.UIT.R, config = {align = "cm", minw = 4, minh = 0.8}, nodes = {}},
    }},
  }}, config = {align = "cm", offset = {x = 0, y = 0}, major = G.ROOM_ATTACH}}
end

local function voucher_nodes(node, out)
  if node.UIT == G.UIT.O and node.config.object and node.config.object.config and node.config.object.config.type == 'voucher' then
    out[#out + 1] = node
  end
  for _, child in ipairs(node.children or {}) do voucher_nodes(child, out) end
  return out
end

-- Groups voucher nodes into rows by their top edge.
local function voucher_rows(tab_box)
  local rows_by_top, row_tops = {}, {}
  for _, node in ipairs(voucher_nodes(tab_box.UIRoot, {})) do
    local row_top = math.floor(node.T.y * 100 + 0.5)
    if not rows_by_top[row_top] then
      rows_by_top[row_top] = {}
      row_tops[#row_tops + 1] = row_top
    end
    table.insert(rows_by_top[row_top], node)
  end
  table.sort(row_tops)
  local rows = {}
  for _, row_top in ipairs(row_tops) do rows[#rows + 1] = rows_by_top[row_top] end
  return rows
end

for _, layout in ipairs({{7}, {12}, {16}, {32}, {40, true}}) do
  local voucher_total, cryptid_layout = layout[1], layout[2]
  local tab_box = UIBox{definition = G.UIDEF.used_vouchers(voucher_total, cryptid_layout), config = {offset = {x = 0, y = 0}, align = "cm"}}
  local overlay = run_info_overlay(tab_box)
  G.OVERLAY_MENU = overlay
  local label = voucher_total .. (cryptid_layout and " Cryptid" or "") .. " vouchers: "
  if cryptid_layout then
    local narrowest_voucher = math.huge
    for _, node in ipairs(voucher_nodes(tab_box.UIRoot, {})) do narrowest_voucher = math.min(narrowest_voucher, node.config.object.T.w) end
    ok(narrowest_voucher >= G.CARD_W - 0.01, label .. "each voucher gets a full card width so they don't overlap, got " .. narrowest_voucher)
  end
  local outer_column = overlay.UIRoot
  -- the width the reflow aims for: the portrait width at the menu's landscape zoom
  local target_width = P.reflow_width() / P.read_target(overlay, outer_column)
  P.read_check(overlay)
  local rows = voucher_rows(tab_box)
  if os.getenv("VOUCHER_TEST_DEBUG") then
    local row_sizes = {}
    for _, row in ipairs(rows) do row_sizes[#row_sizes + 1] = #row end
    print(label .. "rows " .. table.concat(row_sizes, ",") .. " menu width " .. outer_column.T.w .. " target " .. target_width)
  end
  local shown = 0
  local widest_row, narrowest_row = 0, math.huge
  for _, row in ipairs(rows) do
    shown = shown + #row
    widest_row = math.max(widest_row, #row)
    narrowest_row = math.min(narrowest_row, #row)
  end
  ok(shown == voucher_total, label .. "every voucher is shown, got " .. shown)
  ok(outer_column.T.w <= target_width + 0.01, label .. "the menu fits the portrait width, got " .. outer_column.T.w .. " > " .. target_width)
  ok(#rows > 1, label .. "vouchers wrap onto more than one row, got " .. #rows)
  ok(widest_row > 1, label .. "rows hold more than one voucher (not one vertical line), widest " .. widest_row)
  ok(widest_row - narrowest_row <= 1, label .. "rows are evenly filled, " .. narrowest_row .. " to " .. widest_row)
  ok(overlay.portrait_flips == nil, label .. "the voucher columns are wrapped, not flipped into a column")
  -- Filling the panel: one more voucher per row would no longer fit.
  ok(outer_column.T.w + 1.33 * G.CARD_W > target_width - (P.WRAP_MARGIN or 0), label .. "rows fill the panel width, menu " .. outer_column.T.w)
  -- Going back to landscape undoes the wrap.
  P.active = false
  P.read_check(overlay)
  ok(overlay.portrait_chunks == nil and #voucher_rows(tab_box) == 1, label .. "landscape undoes the wrapped rows")
  P.active = true
  overlay:remove()
end

ok(P.even_rows ~= nil, "portrait.lua has P.even_rows")
local even_rows = P.even_rows or function() return {} end
local eleven_at_four = even_rows(11, 4)
ok(#eleven_at_four == 3 and eleven_at_four[1] == 4 and eleven_at_four[2] == 4 and eleven_at_four[3] == 3, "11 vouchers at 4 a row make rows of 4, 4, 3")
local sixteen_at_three = even_rows(16, 3)
ok(#sixteen_at_three == 6 and sixteen_at_three[1] == 3 and sixteen_at_three[6] == 2, "16 vouchers at 3 a row make 6 rows of 3 or 2")

-- Landscape menus keep vanilla's rows of 5.
P.active = false
local landscape_definition = G.UIDEF.used_vouchers(12)
local voucher_row_holder = landscape_definition.nodes[3].nodes[1]
ok(#voucher_row_holder.nodes == 3 and #voucher_row_holder.nodes[1].nodes == 5, "landscape keeps the rows of 5")

print(string.format("portrait_vouchers_wrap_test: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
