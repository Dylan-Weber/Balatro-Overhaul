-- The score preview runs the real scoring code on copies of the cards. The deck and
-- discard pile must be copies too: Pokermon's Rage Candy Bar destroys the top 2 cards
-- of G.deck when the first hand scores, and Steamodded's destroy_cards flags them
-- (getting_sliced, destroyed) right away and removes them later in an event. The
-- preview throws its events away, so a real deck card it reaches keeps the flags; once
-- that card is drawn and played, draw_from_play_to_discard skips it as destroyed and it
-- stays stuck in G.play above the hand.
-- Usage: luajit tools/ui_tests/score_preview_deck_cards_test.lua <path to functions/score_preview.lua>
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
local function new_area(card_limit, area_type)
    return setmetatable({cards = {}, highlighted = {}, config = {card_limit = card_limit, type = area_type}, T = {x = 0, y = 0}, states = {}}, CardArea)
end

-- The part of Steamodded's SMODS.destroy_cards that runs at once; the removal itself
-- (start_dissolve) is queued as an event.
local function destroy_cards(cards)
    for _, card in ipairs(cards) do
        card.getting_sliced = true
        card.destroyed = true
        card:start_dissolve()
    end
end

local Card = {}
Card.__index = Card
function Card:get_id() return self.base.id end
function Card:is_suit(suit) return self.base.suit == suit end
function Card:start_dissolve() self.removed = true end
function Card:calculate_joker(context)
    -- Pokermon's Rage Candy Bar (pokemon/zotherjokers.lua).
    if self.ability.name == 'rage_candy_bar' and context.joker_main and G.GAME.current_round.hands_played == 0 then
        self.ability.extra.hands = self.ability.extra.hands - 1
        destroy_cards({G.deck.cards[#G.deck.cards], G.deck.cards[#G.deck.cards - 1]})
    end
    -- A joker that changes a card in the discard pile while scoring.
    if self.ability.name == 'discard_marker' and context.joker_main and G.discard.cards[1] then
        G.discard.cards[1].ability.marked_by_preview = true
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
G = {FUNCS = {}, STATES = {SELECTING_HAND = 1}, STATE = 1, C = {}, E_MANAGER = {add_event = no_operation, queues = {base = {}}}}
-- Stand-in for the game's evaluate_play: the sandbox calls this with G.deck, G.discard,
-- G.jokers and G.GAME swapped for its copies.
G.FUNCS.evaluate_play = function()
    for _, joker in ipairs(G.jokers.cards) do joker:calculate_joker({joker_main = true}) end
    hand_chips, mult = 10, 2
    G.GAME.last_hand_played = 'Pair'
end
G.FUNCS.get_poker_hand_info = function() return 'Pair', 'Pair', {}, {}, 'Pair' end
G.FUNCS.discard_cards_from_highlighted = no_operation
G.FUNCS.hand_text_UI_set = no_operation
G.FUNCS.hand_chip_total_UI_set = no_operation

dofile(preview_path)

G.GAME = {current_round = {hands_left = 4, discards_left = 3, hands_played = 0}, dollars = 4, blind = {name = 'Small Blind', config = {}}, round_scores = {}}
G.hand = new_area(8, 'hand')
G.play = new_area(5, 'play')
G.jokers = new_area(5, 'joker')
G.consumeables = new_area(2, 'joker')
G.deck = new_area(52, 'deck')
G.discard = new_area(500, 'discard')
G.playing_cards = {}
local function add_playing_card(area, rank_id)
    local playing_card = new_card({base = {id = rank_id, suit = 'Hearts', nominal = rank_id}, ability = {name = 'Default Base', effect = ''}, x = #area.cards + 1})
    area.cards[#area.cards + 1] = playing_card
    G.playing_cards[#G.playing_cards + 1] = playing_card
    return playing_card
end
for card_index = 1, 8 do add_playing_card(G.hand, card_index + 1) end
for card_index = 1, 10 do add_playing_card(G.deck, card_index + 1) end
local discarded_card = add_playing_card(G.discard, 10)
local real_deck = G.deck
local real_discard = G.discard
local top_deck_card = G.deck.cards[#G.deck.cards]
local second_deck_card = G.deck.cards[#G.deck.cards - 1]

local rage_candy_bar = new_card({ability = {name = 'rage_candy_bar', set = 'Joker', extra = {hands = 3}}, base = {}})
local discard_marker = new_card({ability = {name = 'discard_marker', set = 'Joker', extra = {}}, base = {}})
G.jokers.cards = {rage_candy_bar, discard_marker}

for selection_count = 1, 3 do
    PREVIEW.clear_cache()
    local selected_cards = {G.hand.cards[selection_count], G.hand.cards[selection_count + 1]}
    G.hand.highlighted = selected_cards
    local preview_result = PREVIEW.compute(selected_cards)
    expect(preview_result ~= nil, "preview ran for selection " .. selection_count .. " (" .. tostring(PREVIEW.last_error) .. ")")
end

for _, deck_card in ipairs({top_deck_card, second_deck_card}) do
    expect(deck_card.destroyed == nil, "real top deck card is not flagged destroyed (" .. tostring(deck_card.destroyed) .. ")")
    expect(deck_card.getting_sliced == nil, "real top deck card is not flagged getting_sliced (" .. tostring(deck_card.getting_sliced) .. ")")
    expect(deck_card.removed == nil, "real top deck card was not dissolved")
end
local flagged_count = 0
for _, playing_card in ipairs(G.playing_cards) do
    if playing_card.destroyed or playing_card.getting_sliced then flagged_count = flagged_count + 1 end
end
expect(flagged_count == 0, "no real playing card is flagged after previews (" .. flagged_count .. " flagged)")
expect(discarded_card.ability.marked_by_preview == nil, "real discarded card is untouched")
expect(rage_candy_bar.ability.extra.hands == 3, "the real Rage Candy Bar counter is untouched (" .. rage_candy_bar.ability.extra.hands .. ")")
expect(G.deck == real_deck and #G.deck.cards == 10, "real deck is restored with all 10 cards")
expect(G.discard == real_discard and #G.discard.cards == 1, "real discard pile is restored")
expect(G.deck.cards[#G.deck.cards] == top_deck_card, "real deck order is unchanged")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
