-- An eternal card that something tries to destroy after it is played leaves the play area.
-- Patches Steamodded's real src/utils.lua with the real Overhaul late patch through the real
-- lovely engine, then plays a hand through the real SMODS.calculate_destroying_cards,
-- SMODS.destroy_cards and SMODS.is_eternal, and the game's real draw_from_play_to_discard.
-- Bug this guards: with Cryptid, an eternal card with an Azure seal asks to be destroyed when
-- played. Steamodded marked it destroyed, then kept it because it is eternal, and the marks
-- made the game skip it when moving the hand to the discard pile. It stayed in the play area,
-- and with a card in play nothing could be used, sold, played or discarded.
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

-- the source of a top-level function, up to its closing "end" at the start of a line
local function function_source(file_source, function_name)
  local function_start = assert(file_source:find("function " .. function_name .. "(", 1, true), function_name .. " not found")
  local function_end = assert(file_source:find("\nend\n", function_start, true), function_name .. " has no end")
  return file_source:sub(function_start, function_end + 4)
end

local Engine = require("modloader.lovely")
Engine.load("mods", {enabled = {}, late = {"assets/overhaul/late/eternal_card_destroy.toml"}})
local utils_source = read_disk_file("assets/smods/src/utils.lua")
local patched_utils = Engine.apply_patches('=[SMODS _ "src/utils.lua"]', utils_source)
ok(patched_utils:find('require("functions/eternal_card_destroy").keep_spared_cards(cards, queued_for_destruction)', 1, true) ~= nil,
  "SMODS.destroy_cards clears the marks on cards it keeps")
local state_events_source = read_disk_file("assets/functions/state_events.lua")

local function remove_from_area(area, card)
  for index, area_card in ipairs(area.cards) do
    if area_card == card then table.remove(area.cards, index) return end
  end
end

local function load_game(smods_utils_source)
  SMODS = {}
  G = {FUNCS = {}, E_MANAGER = {queue = {}}}
  function G.E_MANAGER:add_event(event) self.queue[#self.queue + 1] = event end
  function G.E_MANAGER:run_all()
    while #self.queue > 0 do table.remove(self.queue, 1).func() end
  end
  Event = function(definition) return definition end
  check_for_unlock = function() end
  highlight_card = function() end
  local moved_to_discard = {}
  -- like the game, the move happens in a later event, not while the play area is looped over
  draw_card = function(from_area, to_area, percent, direction, sort, card)
    moved_to_discard[#moved_to_discard + 1] = card
    G.E_MANAGER:add_event(Event({func = function() remove_from_area(from_area, card); to_area.cards[#to_area.cards + 1] = card end}))
  end
  for _, function_name in ipairs({"SMODS.calculate_destroying_cards", "SMODS.destroy_cards", "SMODS.is_eternal",
      "SMODS.is_playing_card", "SMODS.in_scoring", "SMODS.merge_defaults"}) do
    assert(loadstring(function_source(smods_utils_source, function_name), "@smods/src/utils.lua"))()
  end
  local draw_source = state_events_source:match("G%.FUNCS%.draw_from_play_to_discard = function%(e%).-\n  end\n")
  assert(loadstring(assert(draw_source, "draw_from_play_to_discard not found"), "@functions/state_events.lua"))()
  return moved_to_discard
end

-- a played card whose seal asks to destroy it, like Cryptid's Azure seal
local function played_card(name, eternal, shatters)
  return {name = name, playing_card = true, ability = {set = "Default", eternal = eternal},
    config = {center = {}}, seal = "cry_azure", shatters = shatters, removed = false,
    start_dissolve = function(self) self.removed = true; remove_from_area(G.play, self) end,
    shatter = function(self) self.removed = true; remove_from_area(G.play, self) end}
end

local function play_hand(smods_utils_source)
  local moved_to_discard = load_game(smods_utils_source)
  local eternal_card = played_card("eternal Azure", true, false)
  local glass_eternal_card = played_card("eternal Glass", true, true)
  local plain_card = played_card("plain Azure", false, false)
  G.play = {cards = {eternal_card, glass_eternal_card, plain_card}}
  G.discard = {cards = {}}
  SMODS.shatters = function(card) return card.shatters end
  SMODS.calculate_context = function(context, return_table)
    -- the Azure seal's destroy_card answer, the way Cryptid writes it
    if context.destroy_card and context.cardarea == G.play then
      context.destroy_card.will_shatter = true
      return {remove = true}
    end
    return {}
  end
  local scoring_hand = {eternal_card, glass_eternal_card, plain_card}
  local cards_destroyed = {}
  SMODS.calculate_destroying_cards({full_hand = G.play.cards, scoring_hand = scoring_hand, cardarea = G.play}, cards_destroyed, scoring_hand)
  SMODS.destroy_cards(cards_destroyed)
  G.E_MANAGER:run_all()
  G.FUNCS.draw_from_play_to_discard()
  G.E_MANAGER:run_all()
  return {eternal = eternal_card, glass = glass_eternal_card, plain = plain_card, moved_to_discard = moved_to_discard}
end

-- without the patch, the eternal cards stay in the play area (the soft lock)
local unpatched = play_hand(utils_source)
ok(#G.play.cards == 2 and G.play.cards[1] == unpatched.eternal and G.play.cards[2] == unpatched.glass,
  "without the fix the eternal cards are stuck in play (the bug)")

local patched = play_hand(patched_utils)
ok(#G.play.cards == 0, "with the fix the play area is empty after the hand")
ok(patched.plain.removed, "a card that is not eternal is still destroyed")
ok(G.discard.cards[1] == patched.eternal, "the eternal Azure card goes to the discard pile")
ok(G.discard.cards[2] == patched.glass, "an eternal Glass card that shattered goes to the discard pile too")
ok(#G.discard.cards == 2, "the destroyed card does not go to the discard pile")
ok(not patched.eternal.removed and not patched.glass.removed, "eternal cards are not destroyed")
for _, card in ipairs({patched.eternal, patched.glass}) do
  ok(not card.getting_sliced and not card.destroyed and not card.shattered,
    card.name .. " has no destroyed marks left")
  ok(not card.will_shatter, card.name .. " has no will_shatter left, so Cryptid scores it next time")
end
ok(patched.plain.getting_sliced and patched.plain.destroyed, "the destroyed card keeps its marks")

-- a card destroyed with bypass_eternal is still destroyed even if it is eternal
load_game(patched_utils)
local bypassed_card = played_card("bypassed", true, false)
G.play = {cards = {bypassed_card}}
SMODS.calculate_context = function() return {} end
SMODS.shatters = function() return false end
SMODS.destroy_cards({bypassed_card}, {bypass_eternal = true})
G.E_MANAGER:run_all()
ok(bypassed_card.removed and bypassed_card.destroyed, "bypass_eternal still destroys an eternal card")

print(string.format("eternal_card_destroy: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
