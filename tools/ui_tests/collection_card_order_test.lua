-- Card collections reflowed for portrait keep the card order their mod counts on.
-- Patches Steamodded's real src/ui.lua with the real Overhaul late patches through the real
-- lovely engine, runs the patched SMODS.card_collection_UIBox, and opens Cryptid's ://VARIABLE
-- rank picker (create_UIBox_variable_code, copied below) with the rows reflowed for a phone.
-- Bug this guards: the picker names each card's rank from its row place as (j - 1) * 5 + i.
-- Portrait reflowed its 5, 5, 5 rows to 4, 4, 4, 1, so 6 and Jack never showed and the last
-- cards got no rank ("missing ranks in the choose a rank list").
package.path = "assets/?.lua;" .. package.path

local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end

local function read_disk_file(path)
  local handle = io.open(path, "rb")
  if not handle then return nil end
  local contents = handle:read("*a")
  handle:close()
  return contents
end

love = {
  filesystem = {
    read = function(path)
      local contents = read_disk_file(path)
      if contents then return contents, #contents end
      return nil, "missing"
    end,
    getInfo = function(path) return read_disk_file(path) and {type = "file"} or nil end,
    getDirectoryItems = function() return {} end,
    getSaveDirectory = function() return "/save" end,
    createDirectory = function() return true end,
    write = function() return true end,
    remove = function() return true end,
  },
}

local collection_card_order = require("functions/collection_card_order")

-- original_position walks the reflowed rows back onto the rows the mod asked for
do
  local original_rows, reflowed_rows = {5, 5, 5}, {4, 4, 4, 1}
  local seen_positions = {}
  for row_index, row_size in ipairs(reflowed_rows) do
    for card_index_in_row = 1, row_size do
      local original_index_in_row, original_row_index =
        collection_card_order.original_position(original_rows, reflowed_rows, card_index_in_row, row_index)
      seen_positions[#seen_positions + 1] = (original_row_index - 1) * 5 + original_index_in_row
    end
  end
  ok(table.concat(seen_positions, ",") == "1,2,3,4,5,6,7,8,9,10,11,12,13",
    "reflowed 4,4,4,1 maps back to list positions 1..13, got " .. table.concat(seen_positions, ","))
  ok(collection_card_order.original_position({2}, {1, 1, 1}, 1, 3) == nil,
    "a slot past the original rows has no original position")
  local untouched_args = {modify_card = function() end}
  local same_rows = {5, 5, 5}
  ok(collection_card_order.keep_original_positions(untouched_args, same_rows, same_rows) == untouched_args,
    "rows that were not reflowed leave args alone")
end

-- Patch Steamodded's ui.lua the way the game does and pull card_collection_UIBox out of it
local Engine = require("modloader.lovely")
local late_patch_files = {
  "assets/overhaul/late/collection_card_order.toml",
  "assets/overhaul/late/smods_ui_auto.toml",
  "assets/overhaul/late/UI_definitions_auto.toml",
}
Engine.load("mods", {enabled = {}, late = late_patch_files})
local ui_source = read_disk_file("assets/smods/src/ui.lua")
local patched_ui = Engine.apply_patches('=[SMODS _ "src/ui.lua"]', ui_source)
local collection_start = patched_ui:find("SMODS.card_collection_UIBox = function(_pool, rows, args)", 1, true)
ok(collection_start ~= nil, "Steamodded's ui.lua still defines SMODS.card_collection_UIBox")
local collection_end = patched_ui:find("\nend\n", collection_start, true)
local collection_source = patched_ui:sub(collection_start, collection_end + 4)
local remember_at = collection_source:find("local collection_rows_before_reflow = rows", 1, true)
local reflow_at = collection_source:find("PORTRAIT.collection_rows(rows", 1, true)
local keep_at = collection_source:find("keep_original_positions(args, collection_rows_before_reflow, rows)", 1, true)
ok(remember_at and reflow_at and remember_at < reflow_at, "the rows are remembered before the portrait reflow")
ok(reflow_at and keep_at and reflow_at < keep_at, "modify_card is wrapped after the portrait reflow")

-- Stubs for the game objects card_collection_UIBox touches
local reflowed_rows_for_phone = {4, 4, 4, 1}
PORTRAIT = {
  on = function() return true end,
  collection_rows = function(rows) return reflowed_rows_for_phone end,
}
G = {
  ROOM = {T = {x = 0, y = 0, w = 20, h = 12}},
  CARD_W = 2.4, CARD_H = 3.2,
  P_CARDS = {empty = {}},
  P_CENTERS = {c_base = {key = "c_base"}},
  C = {RED = {1, 0, 0, 1}, BLACK = {0, 0, 0, 1}},
  UIT = {R = 1, C = 2, O = 3, T = 4},
  FUNCS = {},
}
CardArea = function(x, y, width, height, config)
  local area = {T = {x = x, y = y, w = width, h = height}, config = config, cards = {}}
  function area:emplace(card) self.cards[#self.cards + 1] = card end
  function area:remove_card(card)
    for card_index, area_card in ipairs(self.cards) do
      if area_card == card then table.remove(self.cards, card_index) return card end
    end
  end
  return area
end
Card = function(x, y, width, height, front, center)
  return {center = center, base = {}, remove = function() end, start_materialize = function() end}
end
local rank_ids = {["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5, ["6"] = 6, ["7"] = 7, ["8"] = 8, ["9"] = 9,
  ["10"] = 10, Jack = 11, Queen = 12, King = 13, Ace = 14}
SMODS = {Ranks = {}}
for rank_key, rank_id in pairs(rank_ids) do SMODS.Ranks[rank_key] = {key = rank_key, id = rank_id} end
function SMODS.change_base(card, suit, rank)
  if not rank then return nil end
  card.base.suit, card.base.value = suit, rank
  return card
end
function SMODS.collection_pool(base_pool)
  local pool = {}
  for _, center in ipairs(base_pool) do pool[#pool + 1] = center end
  return pool
end
function localize(key) return key end
function INIT_COLLECTION_CARD_ALERTS() end
function create_option_cycle(args) return {cycle = args} end
function create_UIBox_generic_options(args) return args end

local card_collection_UIBox = assert(loadstring(collection_source, "@smods/src/ui.lua"))
card_collection_UIBox()

-- Cryptid's ://VARIABLE picker, as in SpectralPack/Cryptid lib/misc.lua (GPL-3.0)
function create_UIBox_variable_code()
	local cards = {}
	local ranks = {}
	for i, v in pairs(SMODS.Ranks) do
		cards[#cards + 1] = G.P_CENTERS.c_base
		ranks[#ranks + 1] = i
	end
	table.sort(ranks, function(a, b)
		return SMODS.Ranks[a].id < SMODS.Ranks[b].id
	end)
	return SMODS.card_collection_UIBox(cards, { 5, 5, 5 }, {
		no_materialize = true,
		snap_back = true,
		h_mod = 1.03,
		hide_single_page = true,
		back_func = "exit_overlay_menu_code",
		modify_card = function(card, center, i, j)
			SMODS.change_base(card, "Spades", ranks[(j - 1) * 5 + i])
		end,
	})
end

local function shown_ranks()
  local ranks_in_order = {}
  for _, collection_area in ipairs(G.your_collection) do
    for _, card in ipairs(collection_area.cards) do ranks_in_order[#ranks_in_order + 1] = tostring(card.base.value) end
  end
  return table.concat(ranks_in_order, ",")
end
local every_rank = "2,3,4,5,6,7,8,9,10,Jack,Queen,King,Ace"

create_UIBox_variable_code()
ok(#G.your_collection == 4, "the picker is laid out in the phone's 4 rows")
ok(shown_ranks() == every_rank, "portrait rank picker shows every rank once, in order, got " .. shown_ranks())

G.FUNCS.SMODS_card_collection_page({cycle_config = {current_option = 1}})
ok(shown_ranks() == every_rank, "turning to the page again keeps every rank, got " .. shown_ranks())

-- Landscape (rows not reflowed) is unchanged
PORTRAIT.on = function() return false end
create_UIBox_variable_code()
ok(#G.your_collection == 3, "landscape keeps Cryptid's 3 rows of 5")
ok(shown_ranks() == every_rank, "landscape rank picker shows every rank, got " .. shown_ranks())

print(string.format("collection_card_order_test: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
