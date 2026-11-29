-- A tap on a card must reach mods that wrap Card.click.
-- Patches the real card.lua with the real Overhaul late patches (card_auto.toml) through the
-- real lovely engine, then taps cards the way the touch controller does (Card:single_tap).
-- Bug this guards: Cryptid's Pointer opens the collection and waits for Card.click on the card
-- you pick; Card:single_tap never called Card.click, so on Android nothing could be picked.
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
Engine.load("mods", {enabled = {}, late = {"assets/overhaul/late/card_auto.toml", "assets/overhaul/late/globals_auto.toml"}})
local patched_card_source = Engine.apply_patches("card.lua", read_disk_file("assets/card.lua"))
ok(patched_card_source:find("Card.single_tap = function(self)", 1, true) ~= nil, "card_auto.toml adds Card:single_tap to card.lua")

G = {ID = 1, I = {NODE = {}, MOVEABLE = {}, CARD = {}}, MOVEABLES = {}, STATES = {SELECTING_HAND = 1, HAND_PLAYED = 2, SHOP = 5},
  STATE = 1, SETTINGS = {touch_pc_select = false}, CONTROLLER = {HID = {touch = true}}, FUNCS = {}}
for _, engine_file in ipairs({"object", "node", "moveable"}) do dofile("assets/engine/" .. engine_file .. ".lua") end
function play_sound() end
function haptic_buzz() end
assert(loadstring(patched_card_source, "=card.lua"))()

-- A card area with only what Card:click and Card:single_tap touch.
local function test_area(can_highlight)
  local area = {cards = {}, highlighted = {}}
  function area:can_highlight() return can_highlight end
  function area:add_to_highlighted(card) card.highlighted = true; self.highlighted[#self.highlighted + 1] = card end
  function area:remove_from_highlighted(card) card.highlighted = false; self.highlighted = {} end
  return area
end
local function test_card(area)
  local card = setmetatable({area = area, highlighted = false, config = {center = {key = "j_joker", set = "Joker"}}}, {__index = Card})
  area.cards[#area.cards + 1] = card
  return card
end

-- Without mods, a tap keeps the touch rules: hand cards select, other areas only with touch_pc_select.
G.hand = test_area(true)
local hand_card = test_card(G.hand)
hand_card:single_tap()
ok(hand_card.highlighted == true, "a tap selects a hand card")
local joker_area = test_area(true)
local joker_card = test_card(joker_area)
joker_card:single_tap()
ok(joker_card.highlighted == false, "a tap does not select a joker without touch_pc_select")
G.SETTINGS.touch_pc_select = true
joker_card:single_tap()
ok(joker_card.highlighted == true, "a tap selects a joker with touch_pc_select")
G.SETTINGS.touch_pc_select = false

-- A mouse click still uses the game's own rules.
local mouse_card = test_card(test_area(true))
mouse_card:click()
ok(mouse_card.highlighted == true, "a mouse click still selects a card in any highlightable area")

-- A mod wraps Card.click the way Cryptid's Pointer does: while picking, a click picks the card
-- and does not call through; otherwise it calls the previous Card.click.
local picked_card_key = nil
G.GAME = {USING_POINTER = true}
local click_before_mod = Card.click
function Card:click()
  if G.GAME.USING_POINTER then
    picked_card_key = self.config.center.key
    return
  end
  return click_before_mod(self)
end

local collection_card = test_card(test_area(false))
collection_card.config.center.key = "j_cry_happyhouse"
collection_card:single_tap()
ok(picked_card_key == "j_cry_happyhouse", "a tap reaches a mod's Card.click wrapper")
ok(collection_card.highlighted == false, "the wrapper that did not call through leaves the card alone")

-- After the wrapper skipped the rest of the chain, the next mouse click is a mouse click again.
G.GAME.USING_POINTER = false
local second_mouse_card = test_card(test_area(true))
collection_card.area = test_area(true)
collection_card:click()
ok(collection_card.highlighted == true, "a mouse click after a swallowed tap uses the mouse rules")

-- Through the mod's wrapper, a tap still ends in the touch rules.
local wrapped_joker_card = test_card(test_area(true))
wrapped_joker_card:single_tap()
ok(wrapped_joker_card.highlighted == false, "through a mod wrapper a tap still needs touch_pc_select outside the hand")
local wrapped_hand_card = test_card(G.hand)
wrapped_hand_card:single_tap()
ok(wrapped_hand_card.highlighted == true, "through a mod wrapper a tap still selects a hand card")
second_mouse_card:click()
ok(second_mouse_card.highlighted == true, "through a mod wrapper a mouse click still uses the mouse rules")

-- A card with its own click function keeps it.
local own_click_runs = 0
local own_click_card = test_card(test_area(true))
own_click_card.click = function() own_click_runs = own_click_runs + 1 end
own_click_card:single_tap()
ok(own_click_runs == 1, "a card's own click function still runs on a tap")

print(string.format("%d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
