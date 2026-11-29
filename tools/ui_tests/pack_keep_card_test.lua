-- Taking a card a mod lets you keep out of a pack (Cryptid's Code cards: "Pull"), by touch.
-- Patches the real misc_functions.lua and card.lua with the real Overhaul late patches through
-- the real lovely engine, then drags and swipes pack cards the way the touch controls do.
-- Bug this guards: dragging a Code card in a Program Pack only offered Use, which Code cards
-- can't do in a pack, so there was no way to take one; the Use zone also pulled instead of used.
package.path = "assets/?.lua;" .. package.path

local fails, passes = 0, 0
local function ok(cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL " .. msg) end
end

local function read_disk_file(path)
  local handle = io.open(path, "rb")
  if not handle then return nil end
  local contents = handle:read("*a")
  handle:close()
  return contents
end

love = {filesystem = {
  read = function(path)
    local contents = read_disk_file(path)
    if contents then return contents, #contents end
    return nil, "missing"
  end,
  getInfo = function(path, kind)
    local handle = io.open(path, "rb")
    if not handle then return nil end
    handle:close()
    if kind and kind ~= "file" then return nil end
    return {type = "file"}
  end,
  getDirectoryItems = function() return {} end,
  getSaveDirectory = function() return "/save" end,
  createDirectory = function() return true end,
  write = function() return true end,
  remove = function() return true end,
}}

local Engine = require("modloader.lovely")
local late_patch_files = {}
for _, name in ipairs({"misc_functions_auto", "card_auto", "globals_auto", "button_callbacks_auto"}) do
  late_patch_files[#late_patch_files + 1] = "assets/overhaul/late/" .. name .. ".toml"
end
Engine.load("mods", {enabled = {}, late = late_patch_files})
local patched_misc_functions = Engine.apply_patches("functions/misc_functions.lua", read_disk_file("assets/functions/misc_functions.lua"))
local patched_card = Engine.apply_patches("card.lua", read_disk_file("assets/card.lua"))

G = {ID = 1, I = {NODE = {}, MOVEABLE = {}, CARD = {}}, MOVEABLES = {}, STAGES = {RUN = 2}, STAGE = 2, STAGE_OBJECTS = {{}, {}},
  TIMERS = {REAL = 0, TOTAL = 0}, exp_times = {xy = 0, scale = 0, r = 0, max_vel = 70},
  STATES = {SELECTING_HAND = 1, HAND_PLAYED = 2, SHOP = 5, SMODS_BOOSTER_OPENED = 999}, STATE = 999,
  SETTINGS = {}, CONTROLLER = {HID = {touch = true}},
  C = setmetatable({}, {__index = function() return {0, 0, 0, 1} end}), FUNCS = {}}
for _, engine_file in ipairs({"object", "node", "moveable"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
function play_sound() end
function haptic_buzz() end
function adjust_alpha(colour) return colour end
function copy_table(source) local copy = {} for key, value in pairs(source) do copy[key] = value end return copy end
local drop_targets = {}
function drag_target(args) drop_targets[#drop_targets + 1] = args end
assert(loadstring(patched_misc_functions, "=misc_functions.lua"))()
assert(loadstring(patched_card, "=card.lua"))()
-- after misc_functions.lua, which has the real one
function localize(key) return key end

local function test_area(cards, limit)
  return {cards = cards or {}, config = {card_limit = limit or 2}, T = {x = 1, y = 10, w = 4, h = 3}}
end
G.jokers, G.consumeables, G.deck, G.play, G.hand = test_area(), test_area(), test_area(), test_area(), test_area()
G.pack_cards = test_area()

-- What Steamodded adds: the opened pack, the keep check, the Pull text and its button check.
local used_cards = {}
G.FUNCS.use_card = function(e) used_cards[#used_cards + 1] = {card = e.config.ref_table, smods_use = e.config.SMODS_use_card} end
G.FUNCS.can_select_from_booster = function(e)
  local card = e.config.ref_table
  local keep_area = card:selectable_from_pack(booster_obj)
  if keep_area and #G[keep_area].cards < G[keep_area].config.card_limit then
    e.config.button = 'use_card'
  else
    e.config.button = nil
  end
end
SMODS = {get_select_text = function(card) return card.select_text end}
function Card:selectable_from_pack() return self.keep_area, self.can_also_use end
booster_obj = {key = "p_cry_code_normal_1"}

local function pack_card(key, fields)
  local card = setmetatable({area = G.pack_cards, ability = {consumeable = true, set = "Code"}, cost = 0,
    config = {center = {key = key}}, usable = false}, {__index = Card})
  for field, value in pairs(fields or {}) do card[field] = value end
  function card:can_use_consumeable() return self.usable end
  return card
end
local function drag(card)
  drop_targets, G.DRAG_TARGETS = {}, nil
  create_drag_target_from_card(card)
  return drop_targets
end
local function zone_named(targets, text)
  for _, target in ipairs(targets) do
    if target.text[1] == text then return target end
  end
end

-- A Code card: kept into the consumable slots, not usable in the pack.
local code_card = pack_card("c_cry_run", {keep_area = "consumeables", select_text = "PULL"})
local code_zones = drag(code_card)
local pull_zone = zone_named(code_zones, "PULL")
ok(pull_zone ~= nil, "dragging a Code card offers Pull")
ok(zone_named(code_zones, "b_use") == nil, "a card that can only be kept offers no Use")
ok(pull_zone and pull_zone.active_check(code_card), "Pull is active with a free consumable slot")
used_cards = {}
pull_zone.release_func(code_card)
ok(#used_cards == 1 and used_cards[1].card == code_card and not used_cards[1].smods_use, "dropping on Pull keeps the card")

G.consumeables.cards = {{}, {}}
ok(not pull_zone.active_check(code_card), "Pull is inactive with the consumable slots full")
used_cards = {}
pull_zone.release_func(code_card)
ok(#used_cards == 0, "dropping on an inactive Pull does nothing")
G.consumeables.cards = {}

-- A card its type lets you keep or use: both zones, and Use really uses it.
local keep_or_use_card = pack_card("c_mod_both", {keep_area = "consumeables", can_also_use = true, usable = true, select_text = "SAVE"})
local both_zones = drag(keep_or_use_card)
local use_zone = zone_named(both_zones, "b_use")
ok(zone_named(both_zones, "SAVE") ~= nil and use_zone ~= nil, "a card that can be kept or used offers both")
used_cards = {}
use_zone.release_func(keep_or_use_card)
ok(#used_cards == 1 and used_cards[1].smods_use == true, "dropping on Use uses the card instead of keeping it")

-- Swiping up keeps a Code card too.
used_cards = {}
code_card:swipe_up()
ok(#used_cards == 1 and not used_cards[1].smods_use, "swiping up a Code card keeps it")
G.consumeables.cards = {{}, {}}
used_cards = {}
code_card:swipe_up()
ok(#used_cards == 0, "swiping up a Code card with full slots does nothing")
G.consumeables.cards = {}

-- An ordinary Tarot in a pack keeps the old Use zone and swipe.
local tarot_card = pack_card("c_fool", {usable = true})
tarot_card.ability.set = "Tarot"
local tarot_zones = drag(tarot_card)
ok(zone_named(tarot_zones, "b_use") ~= nil and #tarot_zones == 1, "a Tarot in a pack still offers only Use")
used_cards = {}
tarot_card:swipe_up()
ok(#used_cards == 1 and used_cards[1].card == tarot_card, "swiping up a Tarot still uses it")

-- Without Steamodded's opened pack, nothing changes.
booster_obj = nil
local plain_zones = drag(code_card)
ok(zone_named(plain_zones, "PULL") == nil and zone_named(plain_zones, "b_use") ~= nil, "without Steamodded a pack consumable offers Use as before")

print(string.format("pack_keep_card_test: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
