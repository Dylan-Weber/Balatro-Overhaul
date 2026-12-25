-- The score preview runs the real scoring code on copies of the game. Anything a joker
-- can reach while scoring must be a copy, or a preview (run on every card selection)
-- changes the real run:
--   * every named CardArea, not just hand/play/jokers/consumables/deck/discard:
--     Steamodded scores G.vouchers with the jokers, Pokermon scores the cards in its
--     G.poke_scry_view area, other mods add their own areas;
--   * cards a joker keeps a reference to (in its ability table or as a field), which
--     must point at the copies, not the real cards;
--   * G.GAME when it is too big for the copy budget: the copy used to hand back the
--     real tables once the budget ran out, so the preview must give up instead.
-- Usage: luajit tools/ui_tests/score_preview_isolation_test.lua <path to functions/score_preview.lua>
local preview_path = arg[1] or "assets/functions/score_preview.lua"
local failure_count, check_count = 0, 0
local function expect(condition, message)
    check_count = check_count + 1
    if not condition then failure_count = failure_count + 1; print("FAIL " .. message) end
end

local function no_operation() end

CardArea = {}
CardArea.__index = CardArea
function CardArea:parse_highlighted() end
function CardArea:emplace(card) self.cards[#self.cards + 1] = card end
function CardArea:remove_card(card) return card end
local all_card_areas = {}
local function new_area(card_limit, area_type)
    local area = setmetatable({cards = {}, highlighted = {}, config = {card_limit = card_limit, type = area_type}, T = {x = 0, y = 0}, states = {}}, CardArea)
    all_card_areas[#all_card_areas + 1] = area
    return area
end

local Card = {}
Card.__index = Card
function Card:get_id() return self.base.id end
function Card:is_suit(suit) return self.base.suit == suit end
function Card:start_dissolve() self.removed = true end
function Card:calculate_joker(context)
    if not context.joker_main then return end
    local name = self.ability.name
    if name == 'voucher_counter' then
        -- A voucher with a scoring counter (Steamodded scores G.vouchers like jokers).
        self.ability.extra.times_scored = self.ability.extra.times_scored + 1
    elseif name == 'scry_marker' and G.poke_scry_view.cards[1] then
        -- Pokermon-style joker that looks at the cards in its scry area.
        G.poke_scry_view.cards[1].ability.scry_marked = true
    elseif name == 'target_keeper' then
        -- A joker that keeps a reference to a card and changes it when scoring.
        local target_card = self.ability.extra.target_card
        target_card.ability.targeted = true
        target_card.getting_sliced = true
        self.linked_card.ability.linked_touched = true
    elseif name == 'game_writer' then
        -- A joker that writes into a big table of mod state kept in G.GAME.
        local entries = G.GAME.mod_state.entries
        entries[#entries].value = 'changed by preview'
    end
end
local function new_card(fields)
    fields.T = {x = fields.x or 0, y = 0}
    fields.config = fields.config or {center = {name = fields.ability.name}}
    fields.states = {}
    return setmetatable(fields, Card)
end

function mod_loc_register() end
function pseudorandom() return 0.5 end
function pseudoseed() return 0 end
Event = function(event) return event end
love = {timer = {getTime = function() return 0 end}}
G = {FUNCS = {}, STATES = {SELECTING_HAND = 1}, STATE = 1, C = {}, E_MANAGER = {add_event = no_operation, queues = {base = {}}}, I = {CARDAREA = all_card_areas}}
-- Stand-in for the game's evaluate_play: like Steamodded's get_card_areas('jokers'), it
-- scores jokers, consumables and vouchers.
G.FUNCS.evaluate_play = function()
    for _, area in ipairs({G.jokers, G.consumeables, G.vouchers}) do
        for _, scoring_card in ipairs(area.cards) do scoring_card:calculate_joker({joker_main = true}) end
    end
    hand_chips, mult = 10, 2
    G.GAME.last_hand_played = 'Pair'
end
G.FUNCS.get_poker_hand_info = function() return 'Pair', 'Pair', {}, {}, 'Pair' end
G.FUNCS.discard_cards_from_highlighted = no_operation
G.FUNCS.hand_text_UI_set = no_operation
G.FUNCS.hand_chip_total_UI_set = no_operation

dofile(preview_path)

local function new_game()
    return {current_round = {hands_left = 4, discards_left = 3, hands_played = 0}, dollars = 4, blind = {name = 'Small Blind', config = {}}, round_scores = {}}
end
G.GAME = new_game()
G.hand = new_area(8, 'hand')
G.play = new_area(5, 'play')
G.jokers = new_area(5, 'joker')
G.consumeables = new_area(2, 'joker')
G.vouchers = new_area(10, 'voucher')
G.deck = new_area(52, 'deck')
G.discard = new_area(500, 'discard')
G.poke_scry_view = new_area(0, 'poke_scry')
G.playing_cards = {}
local function add_playing_card(area, rank_id)
    local playing_card = new_card({base = {id = rank_id, suit = 'Hearts', nominal = rank_id}, ability = {name = 'Default Base', effect = ''}, x = #area.cards + 1})
    area.cards[#area.cards + 1] = playing_card
    G.playing_cards[#G.playing_cards + 1] = playing_card
    return playing_card
end
for card_index = 1, 8 do add_playing_card(G.hand, card_index + 1) end
for card_index = 1, 10 do add_playing_card(G.deck, card_index + 1) end
local scry_card = new_card({base = {id = 11, suit = 'Clubs', nominal = 10}, ability = {name = 'Default Base', effect = ''}})
G.poke_scry_view.cards[1] = scry_card
local targeted_deck_card = G.deck.cards[3]

local voucher = new_card({ability = {name = 'voucher_counter', set = 'Voucher', extra = {times_scored = 0}}, base = {}})
G.vouchers.cards[1] = voucher
local scry_marker = new_card({ability = {name = 'scry_marker', set = 'Joker', extra = {}}, base = {}})
local target_keeper = new_card({ability = {name = 'target_keeper', set = 'Joker', extra = {target_card = targeted_deck_card}}, base = {}})
target_keeper.linked_card = G.hand.cards[8]
G.jokers.cards = {scry_marker, target_keeper}

local function run_previews(label)
    local results = {}
    for selection_count = 1, 3 do
        PREVIEW.clear_cache()
        local selected_cards = {G.hand.cards[selection_count], G.hand.cards[selection_count + 1]}
        G.hand.highlighted = selected_cards
        results[selection_count] = PREVIEW.compute(selected_cards)
    end
    return results
end

local area_results = run_previews('areas')
for selection_count = 1, 3 do
    expect(area_results[selection_count] ~= nil, "preview ran for selection " .. selection_count .. " (" .. tostring(PREVIEW.last_error) .. ")")
end
expect(voucher.ability.extra.times_scored == 0, "real voucher counter is untouched (" .. voucher.ability.extra.times_scored .. ")")
expect(scry_card.ability.scry_marked == nil, "real card in a mod's own CardArea (G.poke_scry_view) is untouched")
expect(targeted_deck_card.ability.targeted == nil, "real card a joker keeps in its ability table is untouched")
expect(targeted_deck_card.getting_sliced == nil, "real card a joker keeps in its ability table is not flagged getting_sliced")
expect(G.hand.cards[8].ability.linked_touched == nil, "real card a joker keeps as a field is untouched")
expect(target_keeper.ability.extra.target_card == targeted_deck_card, "real joker still points at the real card")
expect(G.vouchers.cards[1] == voucher and G.poke_scry_view.cards[1] == scry_card, "real voucher and scry areas are restored")

-- G.GAME too big for the copy budget: the preview may give up, but must not write to
-- the real tables.
local game_writer = new_card({ability = {name = 'game_writer', set = 'Joker', extra = {}}, base = {}})
G.jokers.cards = {game_writer}
G.GAME = new_game()
local real_entries = {}
for entry_index = 1, 70000 do real_entries[entry_index] = {value = entry_index} end
G.GAME.mod_state = {entries = real_entries}
run_previews('big game')
expect(real_entries[70000].value == 70000, "real G.GAME table past the copy budget is untouched (" .. tostring(real_entries[70000].value) .. ")")
expect(G.GAME.mod_state.entries == real_entries, "real G.GAME is restored")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
