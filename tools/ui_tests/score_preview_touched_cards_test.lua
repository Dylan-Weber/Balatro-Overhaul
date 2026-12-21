-- The score preview swaps the game's card areas for copies, but a mod can still reach
-- real cards through references the sandbox can't swap: a CardArea or a list of cards
-- kept in the mod's own table instead of on G. Whatever scoring code does to those
-- real cards during a preview must be undone afterwards:
--   * changes to a real card (set_ability, flags such as destroyed, ability fields,
--     new fields) are restored in place;
--   * a real card removed during the preview (card:remove()) is still in its area, in
--     G.I.CARD and keeps its sprites;
--   * a card created directly with Card() during the preview, and added to a real area,
--     is gone afterwards;
--   * create_card still aborts the preview without adding anything.
-- Outside a preview the same code must still change the real cards.
-- Usage: luajit tools/ui_tests/score_preview_touched_cards_test.lua <path to functions/score_preview.lua>
local preview_path = arg[1] or "assets/functions/score_preview.lua"
local failure_count, check_count = 0, 0
local function expect(condition, message)
    check_count = check_count + 1
    if not condition then failure_count = failure_count + 1; print("FAIL " .. message) end
end

local function no_operation() end

-- Object registries, like the engine's G.I (Node/Moveable/Card:init insert into them).
G = {FUNCS = {}, STATES = {SELECTING_HAND = 1}, STATE = 1, C = {}, E_MANAGER = {add_event = no_operation, queues = {base = {}}},
    I = {CARD = {}, CARDAREA = {}, NODE = {}, MOVEABLE = {}, SPRITE = {}}, STAGE = 1, STAGE_OBJECTS = {{}}}

local function remove_from_list(list, item)
    for index = #list, 1, -1 do
        if list[index] == item then table.remove(list, index) return end
    end
end

CardArea = {}
CardArea.__index = CardArea
function CardArea:parse_highlighted() end
function CardArea:emplace(card) self.cards[#self.cards + 1] = card; card.area = self end
function CardArea:remove_card(card) remove_from_list(self.cards, card); card.area = nil; return card end
local function new_area(card_limit, area_type)
    local area = setmetatable({cards = {}, highlighted = {}, config = {card_limit = card_limit, type = area_type}, T = {x = 0, y = 0}, states = {}}, CardArea)
    G.I.CARDAREA[#G.I.CARDAREA + 1] = area
    return area
end

-- Engine-like Card class: Card(...) calls init, which registers the card and makes its
-- sprite; remove() takes it out of its area and the registries and frees the sprite.
Card = {}
Card.__index = Card
setmetatable(Card, {__call = function(card_class, ...)
    local new_object = setmetatable({}, card_class)
    new_object:init(...)
    return new_object
end})
function Card:init(fields)
    for key, value in pairs(fields) do self[key] = value end
    self.T = {x = fields.x or 0, y = 0}
    self.states = {}
    self.config = self.config or {center = {name = self.ability.name}}
    self.children = {center = {atlas = 'cards', freed = false}}
    G.I.CARD[#G.I.CARD + 1] = self
    G.I.NODE[#G.I.NODE + 1] = self
    table.insert(G.STAGE_OBJECTS[G.STAGE], self)
end
function Card:remove()
    if self.area then self.area:remove_card(self) end
    self.children.center.freed = true
    remove_from_list(G.I.CARD, self)
    remove_from_list(G.I.NODE, self)
    remove_from_list(G.STAGE_OBJECTS[G.STAGE], self)
    self.removed = true
end
function Card:set_sprites() self.children.center.atlas = 'changed' end
function Card:set_ability(center)
    self.config.center = center
    self.ability = {name = center.name, effect = ''}
    self:set_sprites()
end
function Card:start_dissolve() self.dissolving = true end
function Card:get_id() return self.base.id end
function Card:is_suit(suit) return self.base.suit == suit end

-- A mod keeps its own CardArea and card list outside G.
local ModState = {bench = new_area(5, 'bench'), favourite_cards = {}}
local seed_center = {name = 'Seed Card', key = 'm_seed'}

-- The joker the mod adds: when scoring, it changes, removes and adds real cards it
-- reaches through the mod's own table.
local function bench_joker_effect()
    local bench_cards = ModState.bench.cards
    local changed_card, removed_card = bench_cards[1], bench_cards[2]
    changed_card:set_ability(seed_center)
    changed_card.destroyed = true
    changed_card.getting_sliced = true
    changed_card.added_by_effect = 'yes'
    ModState.favourite_cards[1].ability.perma_bonus = (ModState.favourite_cards[1].ability.perma_bonus or 0) + 20
    removed_card:remove()
    local created_card = Card({base = {id = 14, suit = 'Spades', nominal = 11}, ability = {name = 'Default Base', effect = ''}})
    ModState.bench:emplace(created_card)
    ModState.created_card = created_card
end
function Card:calculate_joker(context)
    if not context.joker_main then return end
    if self.ability.name == 'bench_joker' then bench_joker_effect() end
    if self.ability.name == 'card_maker' then create_card('Joker') end
end

function mod_loc_register() end
function pseudorandom() return 0.5 end
function pseudoseed() return 0 end
function create_card() return Card({base = {}, ability = {name = 'Joker', set = 'Joker'}}) end
Event = function(event) return event end
love = {timer = {getTime = function() return 0 end}}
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
local function new_playing_card(area, rank_id)
    local playing_card = Card({base = {id = rank_id, suit = 'Hearts', nominal = rank_id}, ability = {name = 'Default Base', effect = ''}, x = #area.cards + 1})
    area:emplace(playing_card)
    G.playing_cards[#G.playing_cards + 1] = playing_card
    return playing_card
end
for card_index = 1, 8 do new_playing_card(G.hand, card_index + 1) end
for card_index = 1, 5 do new_playing_card(G.deck, card_index + 1) end
local changed_card = new_playing_card(ModState.bench, 10)
local removed_card = new_playing_card(ModState.bench, 11)
ModState.favourite_cards[1] = G.deck.cards[2]
local favourite_ability = ModState.favourite_cards[1].ability
local changed_card_ability = changed_card.ability
local changed_card_center = changed_card.config.center

local bench_joker = Card({ability = {name = 'bench_joker', set = 'Joker', extra = {}}, base = {}})
G.jokers:emplace(bench_joker)
local card_registry_size = #G.I.CARD
local node_registry_size = #G.I.NODE
local stage_object_count = #G.STAGE_OBJECTS[G.STAGE]
local playing_card_count = #G.playing_cards
local real_card_methods = {init = Card.init, remove = Card.remove, set_sprites = Card.set_sprites, start_dissolve = Card.start_dissolve}

for selection_count = 1, 3 do
    PREVIEW.clear_cache()
    local selected_cards = {G.hand.cards[selection_count], G.hand.cards[selection_count + 1]}
    G.hand.highlighted = selected_cards
    local preview_result = PREVIEW.compute(selected_cards)
    expect(preview_result ~= nil, "preview ran for selection " .. selection_count .. " (" .. tostring(PREVIEW.last_error) .. ")")
end

-- Changes to a real card reached through the mod's area.
expect(changed_card.ability == changed_card_ability and changed_card.ability.name == 'Default Base', "real card keeps its ability table and enhancement")
expect(changed_card.config.center == changed_card_center, "real card keeps its center (" .. tostring(changed_card.config.center.name) .. ")")
expect(changed_card.destroyed == nil and changed_card.getting_sliced == nil, "real card is not flagged destroyed")
expect(changed_card.added_by_effect == nil, "field added to a real card is removed")
expect(changed_card.children.center.atlas == 'cards', "real card's sprite is unchanged")
expect(favourite_ability.perma_bonus == nil, "real card kept in a mod's list keeps its chips (" .. tostring(favourite_ability.perma_bonus) .. ")")
-- Removal of a real card.
expect(ModState.bench.cards[2] == removed_card and removed_card.area == ModState.bench, "real card removed during the preview is back in its area at the same place")
expect(removed_card.removed == nil and not removed_card.children.center.freed, "real card removed during the preview is not removed and keeps its sprite")
expect(#G.I.CARD == card_registry_size and #G.I.NODE == node_registry_size, "card and node registries are back to their size")
expect(#G.STAGE_OBJECTS[G.STAGE] == stage_object_count, "stage objects are back to their count")
expect(#G.playing_cards == playing_card_count, "G.playing_cards is unchanged")
-- Card created with Card() during the preview.
expect(#ModState.bench.cards == 2, "card created during the preview is not left in the real area (" .. #ModState.bench.cards .. " cards)")
local created_card_registered = false
for _, registered_card in ipairs(G.I.CARD) do if registered_card == ModState.created_card then created_card_registered = true end end
expect(ModState.created_card ~= nil and not created_card_registered, "card created during the preview is not registered in G.I.CARD")
-- The Card class is back to normal.
for method_name, real_method in pairs(real_card_methods) do
    expect(rawget(Card, method_name) == real_method, "Card." .. method_name .. " is restored after the preview")
end

-- create_card still aborts the preview without adding anything.
local card_maker = Card({ability = {name = 'card_maker', set = 'Joker', extra = {}}, base = {}})
G.jokers.cards = {card_maker}
card_registry_size = #G.I.CARD
PREVIEW.clear_cache()
local aborted_result = PREVIEW.compute({G.hand.cards[1], G.hand.cards[2]})
expect(aborted_result == nil, "a joker calling create_card stops the preview")
expect(#G.I.CARD == card_registry_size, "a stopped preview leaves no new card registered")
G.jokers.cards = {bench_joker}

-- Outside a preview the same effect changes the real cards.
bench_joker_effect()
expect(changed_card.config.center == seed_center and changed_card.destroyed == true, "normal scoring still changes the real card")
expect(removed_card.removed == true and ModState.bench.cards[1] == changed_card and ModState.bench.cards[2] == ModState.created_card, "normal scoring still removes and adds cards")
expect(favourite_ability.perma_bonus == 20, "normal scoring still adds chips")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
