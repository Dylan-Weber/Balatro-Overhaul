-- "Instant draw": cards reach the hand at once, without changing the order things happen in.
-- Runs the real functions/qol/instant_draw.lua with the game's real Event and EventManager
-- (engine/event.lua) and the game's own draw functions, cut out of their files unchanged:
-- draw_card and delay (functions/common_events.lua), G.FUNCS.draw_from_deck_to_hand
-- (functions/state_events.lua) and SMODS.draw_cards (smods/src/utils.lua).
-- Timing this guards: Fast packs once let pack cards arrive before their pack box existed,
-- so packs opened empty. Instant draw must not let anything queued after a draw (the hand
-- becoming playable, jokers hearing what was drawn) run before every card is in the hand.
local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end

local function read_file(path)
  local file = assert(io.open(path, "rb"))
  local source = file:read("*a")
  file:close()
  return source
end

-- Loads one function from a game file, from its first line to the "end" that closes it:
-- the first "end" alone on a line at the first line's indent or at no indent (the game
-- closes some indented functions at no indent).
local function load_game_function(path, first_line)
  local source = read_file(path)
  local start_position = assert(source:find(first_line, 1, true), first_line .. " not found in " .. path)
  local line_start = start_position
  while line_start > 1 and source:sub(line_start - 1, line_start - 1) ~= "\n" do line_start = line_start - 1 end
  local indent = source:sub(line_start, start_position - 1)
  local function_end
  for _, closing_end in ipairs({"\n" .. indent .. "end\n", "\nend\n"}) do
    local end_position = source:find(closing_end, start_position, true)
    if end_position and (not function_end or end_position + #closing_end - 1 < function_end) then
      function_end = end_position + #closing_end - 1
    end
  end
  assert(function_end, "no end for " .. first_line)
  assert(loadstring(source:sub(start_position, function_end), "=" .. path))()
end

local FRAME_TIME = 1 / 60
local HAND_SIZE = 8
local DECK_SIZE = 60

G = {
  SETTINGS = {paused = false, qol_instant_draw = true},
  TIMERS = {REAL = 0, TOTAL = 0},
  STATES = {SELECTING_HAND = 1, DRAW_TO_HAND = 2, GAME_OVER = 3, TAROT_PACK = 4, SPECTRAL_PACK = 5, SMODS_BOOSTER_OPENED = 6},
  FUNCS = {},
  ARGS = {},
  VIBRATION = 0,
}
G.STATE = G.STATES.DRAW_TO_HAND

assert(loadfile("assets/engine/object.lua"))()
assert(loadfile("assets/engine/event.lua"))()
load_game_function("assets/functions/common_events.lua", "function delay(")
load_game_function("assets/functions/common_events.lua", "function draw_card(")
load_game_function("assets/functions/state_events.lua", "G.FUNCS.draw_from_deck_to_hand = function(e)")
local base_draw_from_deck_to_hand = G.FUNCS.draw_from_deck_to_hand
load_game_function("assets/functions/state_events.lua", "G.FUNCS.draw_from_hand_to_discard = function(e)")
load_game_function("assets/functions/state_events.lua", "G.FUNCS.draw_from_discard_to_deck = function(e)")
load_game_function("assets/functions/state_events.lua", "G.FUNCS.draw_from_hand_to_deck = function(e)")
local base_draw_from_discard_to_deck = G.FUNCS.draw_from_discard_to_deck

SMODS = {drawn_cards = {}, heard_contexts = {}}
function SMODS.calculate_context(context)
  SMODS.heard_contexts[#SMODS.heard_contexts + 1] = {context = context, cards_in_hand = #G.hand.cards}
  return {}
end
load_game_function("assets/smods/src/utils.lua", "function SMODS.draw_cards(hand_space)")

local played_sounds = 0
function play_sound(sound_code) if sound_code == "card1" then played_sounds = played_sounds + 1 end end

-- A card area with the parts of CardArea the draw functions use.
local function new_card_area(card_limit)
  local card_area = {cards = {}, config = {card_limit = card_limit}, sort_count = 0}
  function card_area:remove_card()
    return table.remove(self.cards)
  end
  function card_area:emplace(card)
    self.cards[#self.cards + 1] = card
    card.arrived_at = G.TIMERS.TOTAL
    if SMODS and card.playing_card then SMODS.drawn_cards[#SMODS.drawn_cards + 1] = card end
  end
  function card_area:draw_card_from(from_area)
    local card = from_area:remove_card()
    if card then self:emplace(card) return true end
  end
  function card_area:sort() self.sort_count = self.sort_count + 1 end
  return card_area
end

local function new_round(hand_size)
  G.deck = new_card_area(52)
  for card_number = 1, DECK_SIZE do G.deck.cards[card_number] = {id = card_number, playing_card = true} end
  G.hand = new_card_area(hand_size or HAND_SIZE)
  G.discard = new_card_area(500)
  G.GAME = {blind = {name = "Small Blind", stay_flipped = function() return false end}, modifiers = {},
    current_round = {hands_played = 0, discards_used = 0}, facing_blind = true}
  G.E_MANAGER = EventManager()
  G.STATE = G.STATES.DRAW_TO_HAND
  SMODS.drawn_cards, SMODS.heard_contexts = {}, {}
  played_sounds = 0
end

local function run_frames(frame_count)
  for _ = 1, frame_count do
    G.TIMERS.REAL = G.TIMERS.REAL + FRAME_TIME
    G.TIMERS.TOTAL = G.TIMERS.TOTAL + FRAME_TIME
    G.E_MANAGER:update(FRAME_TIME)
  end
end

local function run_until(condition, frame_limit)
  local started_at = G.TIMERS.TOTAL
  for _ = 1, frame_limit or 600 do
    if condition() then return G.TIMERS.TOTAL - started_at end
    run_frames(1)
  end
  return nil
end

-- What the round start does: draw a hand, then let the player pick cards.
local function draw_hand_then_select(draw_function)
  local state_changed_with_cards
  G.E_MANAGER:add_event(Event({func = function()
    draw_function()
    G.E_MANAGER:add_event(Event({func = function()
      G.STATE = G.STATES.SELECTING_HAND
      state_changed_with_cards = #G.hand.cards
      return true
    end}))
    return true
  end}))
  local seconds_taken = run_until(function() return G.STATE == G.STATES.SELECTING_HAND end)
  return seconds_taken, state_changed_with_cards
end

local function hand_ids()
  local ids = {}
  for _, card in ipairs(G.hand.cards) do ids[#ids + 1] = card.id end
  return table.concat(ids, ",")
end

Game = {start_run_count = 0}
function Game.start_run() Game.start_run_count = Game.start_run_count + 1 end

QOL = {
  modules = {},
  feature = function(key, module) QOL.modules[key] = module return module end,
  default = function() end,
  on = function(key) return G.SETTINGS[key] == true end,
  solo = function() return not G.GAME.multiplayer end,
  row = function() end,
  save = function() end,
}

local instant_draw = assert(loadfile("assets/functions/qol/instant_draw.lua"))()
instant_draw.init()
instant_draw.init()
ok(G.FUNCS.draw_from_deck_to_hand ~= base_draw_from_deck_to_hand, "instant draw wraps the hand draw")
ok(G.FUNCS.draw_from_discard_to_deck ~= base_draw_from_discard_to_deck, "instant draw wraps putting the discard pile back")
ok(instant_draw.wrap_draw(G.FUNCS.draw_from_deck_to_hand) == G.FUNCS.draw_from_deck_to_hand, "a wrapped draw is not wrapped twice")

-- the game's own timing, with instant draw off
G.SETTINGS.qol_instant_draw = false
new_round()
local normal_seconds, normal_cards_at_select = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
local normal_order = hand_ids()
ok(normal_seconds and normal_seconds >= 1.0, "with instant draw off a hand still takes the game's 1.1s, took " .. tostring(normal_seconds))
ok(normal_cards_at_select == HAND_SIZE, "with instant draw off the hand is full when it becomes playable")

-- instant draw on: the same cards, in the same order, in a handful of frames
G.SETTINGS.qol_instant_draw = true
new_round()
local instant_seconds, instant_cards_at_select = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
ok(instant_seconds and instant_seconds <= 3 * FRAME_TIME, "with instant draw on the hand is drawn within 3 frames, took " .. tostring(instant_seconds))
ok(instant_cards_at_select == HAND_SIZE, "the hand only becomes playable once all " .. HAND_SIZE .. " cards are in it, it had " .. tostring(instant_cards_at_select))
ok(hand_ids() == normal_order, "instant draw draws the same cards in the same order: " .. hand_ids() .. " vs " .. normal_order)
ok(#G.deck.cards == DECK_SIZE - HAND_SIZE, "the drawn cards left the deck")
ok(G.hand.sort_count == HAND_SIZE, "every card still sorts the hand")
ok(played_sounds >= 1 and played_sounds <= instant_draw.DRAW_SOUNDS_PER_FRAME, "cards landing together play a few draw sounds, not " .. played_sounds)
ok(instant_draw.draw_depth == 0, "instant draw is off again once the draw has been queued")

-- a 52 card hand: the case instant draw is for
local BIG_HAND_SIZE = 52
G.SETTINGS.qol_instant_draw = false
new_round(BIG_HAND_SIZE)
local big_normal_seconds, big_normal_cards_at_select = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
local big_normal_order = hand_ids()
ok(big_normal_seconds and big_normal_seconds >= 5.5, "with instant draw off 52 cards take the game's 5.5s, took " .. tostring(big_normal_seconds))
ok(big_normal_cards_at_select == BIG_HAND_SIZE, "with instant draw off the 52 card hand is full when it becomes playable")
G.SETTINGS.qol_instant_draw = true
new_round(BIG_HAND_SIZE)
local big_cards_by_frame = {}
local big_first_frame_time = G.TIMERS.TOTAL
local big_seconds, big_cards_at_select = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
for _, card in ipairs(G.hand.cards) do
  local frame_number = math.floor((card.arrived_at - big_first_frame_time) / FRAME_TIME + 0.5)
  big_cards_by_frame[frame_number] = (big_cards_by_frame[frame_number] or 0) + 1
end
local big_landing_frames = 0
for _ in pairs(big_cards_by_frame) do big_landing_frames = big_landing_frames + 1 end
ok(big_seconds and big_seconds <= 3 * FRAME_TIME, "with instant draw on 52 cards are drawn within 3 frames, took " .. tostring(big_seconds))
ok(big_landing_frames == 1, "all 52 cards land in the same frame, they landed over " .. big_landing_frames .. " frames")
ok(big_cards_at_select == BIG_HAND_SIZE, "the 52 card hand only becomes playable once every card is in it, it had " .. tostring(big_cards_at_select))
ok(hand_ids() == big_normal_order, "the 52 card hand has the same cards in the same order")
ok(played_sounds <= instant_draw.DRAW_SOUNDS_PER_FRAME, "52 cards landing together play at most " .. instant_draw.DRAW_SOUNDS_PER_FRAME .. " draw sounds, played " .. played_sounds)

-- Steamodded's draw as Cryptid runs it queues an immediate event beside each card
new_round(BIG_HAND_SIZE)
local interleaved_seconds, interleaved_cards_at_select = draw_hand_then_select(instant_draw.wrap_draw(function()
  for _ = 1, BIG_HAND_SIZE do
    G.E_MANAGER:add_event(Event({trigger = "immediate", func = function() return true end}))
    draw_card(G.deck, G.hand, 50, "up", true)
  end
end))
ok(interleaved_seconds and interleaved_seconds <= 3 * FRAME_TIME, "52 cards with an immediate event beside each are drawn within 3 frames, took " .. tostring(interleaved_seconds))
ok(interleaved_cards_at_select == BIG_HAND_SIZE, "and the hand only becomes playable once all 52 are in it")

-- a draw event that is not done yet holds the queue again, as the game expects
new_round()
local unfinished_tries, ran_after_unfinished_with_tries = 0, nil
G.E_MANAGER:add_event(Event({func = function()
  instant_draw.wrap_draw(function()
    G.E_MANAGER:add_event(Event({trigger = "before", delay = 0.1, func = function()
      unfinished_tries = unfinished_tries + 1
      return unfinished_tries >= 3
    end}))
  end)()
  G.E_MANAGER:add_event(Event({func = function() ran_after_unfinished_with_tries = unfinished_tries return true end}))
  return true
end}))
run_until(function() return ran_after_unfinished_with_tries ~= nil end)
ok(ran_after_unfinished_with_tries == 3, "the next event waits until an unfinished draw event is done, it ran after " .. tostring(ran_after_unfinished_with_tries) .. " tries")

-- events queued after the draw keep their own waits
new_round()
local later_event_ran_at
G.E_MANAGER:add_event(Event({func = function()
  G.FUNCS.draw_from_deck_to_hand()
  return true
end}))
G.E_MANAGER:add_event(Event({trigger = "after", delay = 0.5, func = function() later_event_ran_at = G.TIMERS.TOTAL return true end}))
local queued_at = G.TIMERS.TOTAL
run_until(function() return later_event_ran_at ~= nil end)
ok(later_event_ran_at and later_event_ran_at - queued_at >= 0.5, "an event queued after the draw keeps its 0.5s wait")

-- Steamodded's draw: jokers hear about the drawn cards only once they are all in the hand
new_round()
local smods_seconds, smods_cards_at_select = draw_hand_then_select(function() SMODS.draw_cards(HAND_SIZE) end)
local heard_drawn
for _, heard in ipairs(SMODS.heard_contexts) do
  if heard.context.hand_drawn then heard_drawn = heard end
end
ok(smods_seconds and smods_seconds <= 3 * FRAME_TIME, "Steamodded draws are instant too, took " .. tostring(smods_seconds))
ok(smods_cards_at_select == HAND_SIZE, "with Steamodded the hand is full when it becomes playable")
ok(heard_drawn and #heard_drawn.context.hand_drawn == HAND_SIZE and heard_drawn.cards_in_hand == HAND_SIZE,
  "jokers hear about all " .. HAND_SIZE .. " drawn cards after they are in the hand")

-- multiplayer, replays and speedruns keep the game's timing
new_round()
G.GAME.multiplayer = true
local multiplayer_seconds = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
ok(multiplayer_seconds and multiplayer_seconds >= 1.0, "multiplayer draws keep the game's timing, took " .. tostring(multiplayer_seconds))

new_round()
bom_playback = {active = function() return true end}
local replay_seconds = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
bom_playback = nil
ok(replay_seconds and replay_seconds >= 1.0, "replays keep the game's timing, took " .. tostring(replay_seconds))

new_round()
FairLock = {blocks = function(key) return key == "instant_draw" and "Off in Speedrun" or nil end}
local speedrun_seconds = draw_hand_then_select(G.FUNCS.draw_from_deck_to_hand)
FairLock = nil
ok(speedrun_seconds and speedrun_seconds >= 1.0, "speedruns keep the game's timing, took " .. tostring(speedrun_seconds))

-- putting cards back at the end of a round, as end_round does it: the hand goes to the
-- discard pile, then the discard pile goes back into the deck from an event that queues one
-- event per card. Those per-card events land behind the round's 0.3s wait for the cash out
-- screen, with or without instant draw, so the deck fills just after that wait.
local ROUND_EVAL_WAIT = 0.3
local function end_round()
  local hand_size_at_cash_out
  G.E_MANAGER:add_event(Event({func = function()
    G.FUNCS.draw_from_hand_to_discard()
    G.FUNCS.draw_from_discard_to_deck()
    G.E_MANAGER:add_event(Event({trigger = "after", delay = ROUND_EVAL_WAIT, func = function()
      G.STATE = G.STATES.ROUND_EVAL
      hand_size_at_cash_out = #G.hand.cards
      return true
    end}))
    return true
  end}))
  local started_at = G.TIMERS.TOTAL
  run_until(function() return #G.hand.cards == 0 end)
  local seconds_until_hand_empty = G.TIMERS.TOTAL - started_at
  run_until(function() return #G.deck.cards == DECK_SIZE end)
  local seconds_until_deck_full = G.TIMERS.TOTAL - started_at
  return seconds_until_hand_empty, seconds_until_deck_full, hand_size_at_cash_out
end

local function deal_big_hand_with_discards()
  new_round(BIG_HAND_SIZE)
  for _ = 1, BIG_HAND_SIZE do G.hand.cards[#G.hand.cards + 1] = table.remove(G.deck.cards) end
  for _ = 1, #G.deck.cards do G.discard.cards[#G.discard.cards + 1] = table.remove(G.deck.cards) end
  G.STATE = G.STATES.SELECTING_HAND
end

G.SETTINGS.qol_instant_draw = false
deal_big_hand_with_discards()
local normal_hand_seconds, normal_deck_seconds, normal_hand_at_cash_out = end_round()
ok(normal_hand_seconds >= 3.5, "with instant draw off a 52 card hand takes the game's 3.6s to leave, took " .. normal_hand_seconds)
ok(normal_deck_seconds >= normal_hand_seconds + ROUND_EVAL_WAIT + 0.5, "with instant draw off the deck fills card by card after that, took " .. normal_deck_seconds)
ok(normal_hand_at_cash_out == 0, "with instant draw off the hand is empty by the cash out")

G.SETTINGS.qol_instant_draw = true
deal_big_hand_with_discards()
local instant_hand_seconds, instant_deck_seconds, instant_hand_at_cash_out = end_round()
ok(instant_hand_seconds <= 3 * FRAME_TIME, "with instant draw on a 52 card hand leaves within 3 frames, took " .. instant_hand_seconds)
ok(instant_deck_seconds <= ROUND_EVAL_WAIT + 5 * FRAME_TIME, "with instant draw on the whole discard pile is back right after the cash out wait, took " .. instant_deck_seconds)
ok(instant_hand_at_cash_out == 0, "with instant draw on the hand is empty by the cash out")
ok(#G.hand.cards == 0 and #G.discard.cards == 0, "the hand and the discard pile are empty")
ok(played_sounds <= 2 * instant_draw.DRAW_SOUNDS_PER_FRAME, "cards going back together play a few sounds, played " .. played_sounds)
ok(instant_draw.draw_depth == 0 and instant_draw.reaching_depth == 0, "instant draw is off again once the cards are back")

-- events queued later by events that a return queued keep their waits when they are not part of it
deal_big_hand_with_discards()
local unrelated_event_ran_at, unrelated_event_queued_at
G.E_MANAGER:add_event(Event({func = function()
  G.FUNCS.draw_from_discard_to_deck()
  return true
end}))
run_until(function() return #G.discard.cards == 0 end)
G.E_MANAGER:add_event(Event({trigger = "after", delay = 0.5, func = function() unrelated_event_ran_at = G.TIMERS.TOTAL return true end}))
unrelated_event_queued_at = G.TIMERS.TOTAL
run_until(function() return unrelated_event_ran_at ~= nil end)
ok(unrelated_event_ran_at - unrelated_event_queued_at >= 0.5, "an event queued after the cards are back keeps its 0.5s wait")

-- the Code card ://REBOOT: Cryptid replaces draw_from_discard_to_deck when it loads, after
-- instant draw is set up, so instant draw wraps it again when a run starts
G.FUNCS.draw_from_discard_to_deck = function()
  G.E_MANAGER:add_event(Event({trigger = "immediate", func = function()
    local discard_count = #G.discard.cards
    for discard_number = 1, discard_count do
      local card = G.discard.cards[discard_number]
      if not card.destroyed then draw_card(G.discard, G.deck, discard_number * 100 / discard_count, "up", nil, card, 0.005, discard_number % 2 == 0) end
    end
    return true
  end}))
end
local function remove_specific_card(card_area, card)
  for card_number, area_card in ipairs(card_area.cards) do
    if area_card == card then return table.remove(card_area.cards, card_number) end
  end
end
local mod_remove_card = function(self, card) if card then return remove_specific_card(self, card) end return table.remove(self.cards) end
Game.start_run()
ok(Game.start_run_count == 1, "the game's start_run still runs")
ok(instant_draw.wrapped_draw_functions[G.FUNCS.draw_from_discard_to_deck], "a mod's replacement is wrapped when a run starts")
deal_big_hand_with_discards()
G.discard.remove_card = mod_remove_card
G.hand.remove_card = mod_remove_card
local reboot_hand_seconds, reboot_deck_seconds = end_round()
ok(reboot_hand_seconds <= 3 * FRAME_TIME and reboot_deck_seconds <= ROUND_EVAL_WAIT + 5 * FRAME_TIME,
  "with a mod's version the cards go back as fast, took " .. reboot_hand_seconds .. "s and " .. reboot_deck_seconds .. "s")

-- the game's results and errors come back through the wrapper
new_round()
G.hand.config.card_limit = 0
ok(G.FUNCS.draw_from_deck_to_hand() == true, "a draw with no hand space still ends the run")
ok(G.STATE == G.STATES.GAME_OVER, "and the game is over")

local failing_draw = instant_draw.wrap_draw(function() error("draw failed") end)
new_round()
local failed = not pcall(failing_draw)
ok(failed and instant_draw.draw_depth == 0, "a draw that fails turns instant draw back off")

print(string.format("instant_draw: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
