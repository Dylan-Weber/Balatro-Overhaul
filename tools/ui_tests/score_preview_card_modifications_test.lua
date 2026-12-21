-- Every kind of change scoring code can make to a card during a score preview must be
-- gone afterwards, both on cards the preview copies (the hand) and on real cards it
-- can't copy (reached through a mod's own table): enhancement (set_ability), edition,
-- seal, stickers (eternal/perishable/rental/pinned and mod stickers), debuff, rank and
-- suit (change_base), Pokermon-style type stickers and energy, and the card's look
-- (sprites must not be changed or replaced).
-- Usage: luajit tools/ui_tests/score_preview_card_modifications_test.lua <path to functions/score_preview.lua>
local preview_path = arg[1] or "assets/functions/score_preview.lua"
local failure_count, check_count = 0, 0
local function expect(condition, message)
    check_count = check_count + 1
    if not condition then failure_count = failure_count + 1; print("FAIL " .. message) end
end

local function no_operation() end

G = {FUNCS = {}, STATES = {SELECTING_HAND = 1}, STATE = 1, C = {}, E_MANAGER = {add_event = no_operation, queues = {base = {}}},
    I = {CARD = {}, CARDAREA = {}, NODE = {}, MOVEABLE = {}, SPRITE = {}}, STAGE = 1, STAGE_OBJECTS = {{}}}

CardArea = {}
CardArea.__index = CardArea
function CardArea:parse_highlighted() end
function CardArea:emplace(card) self.cards[#self.cards + 1] = card; card.area = self end
function CardArea:remove_card(card) return card end
local function new_area(card_limit, area_type)
    local area = setmetatable({cards = {}, highlighted = {}, config = {card_limit = card_limit, type = area_type}, T = {x = 0, y = 0}, states = {}}, CardArea)
    G.I.CARDAREA[#G.I.CARDAREA + 1] = area
    return area
end

local function new_sprite(atlas, position)
    return {atlas = atlas, sprite_pos = {x = position, y = 0}}
end

-- Engine-like Card with the methods mods use to change a card.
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
    self.config = {center = {name = 'Default Base', key = 'c_base'}}
    self.children = {center = new_sprite('centers', 1), front = new_sprite('cards', self.base.id)}
    G.I.CARD[#G.I.CARD + 1] = self
end
function Card:set_sprites(center, front)
    if center then self.children.center = new_sprite('centers', center.position or 9) end
    if front then self.children.front = new_sprite('cards', front.id) end
    if center and center.floating then self.children.floating_sprite = new_sprite('floating', 1) end
end
function Card:set_ability(center)
    self.config.center = center
    self.ability = {name = center.name, effect = center.name, bonus = center.bonus}
    self:set_sprites(center)
end
function Card:set_edition(edition) self.edition = {type = edition, [edition] = true}; self:set_sprites(nil) end
function Card:set_seal(seal) self.seal = seal; self.children.seal_sprite = new_sprite('seals', 2) end
function Card:set_debuff(debuffed) self.debuff = debuffed end
function Card:get_id() return self.base.id end
function Card:is_suit(suit) return self.base.suit == suit end
function Card:remove() end
-- Steamodded's SMODS.change_base: new rank/suit and a new front sprite.
SMODS = {change_base = function(card, suit, rank_id)
    card.base.suit = suit or card.base.suit
    card.base.id = rank_id or card.base.id
    card.base.value = tostring(rank_id)
    card:set_sprites(nil, card.base)
    return card
end}
-- Pokermon's apply_type_sticker and energy.energize (functions/pokefunctions.lua,
-- functions/energyfunctions.lua): flags in ability and numbers in ability.extra.
local POKE_TYPES = {'Grass', 'Fire', 'Water'}
local function apply_type_sticker(card, sticker_type)
    card.ability[string.lower(sticker_type) .. '_sticker'] = true
    for _, poke_type in ipairs(POKE_TYPES) do
        if poke_type ~= sticker_type then card.ability[string.lower(poke_type) .. '_sticker'] = false end
    end
    if type(card.ability.extra) == 'table' and card.ability.extra.ptype then card.ability.extra.ptype = sticker_type end
end
local function energize(card)
    card.ability.extra.mult = card.ability.extra.mult + 3
    card.ability.extra.energy_count = (card.ability.extra.energy_count or 0) + 1
end

local seed_center = {name = 'Seed Card', key = 'm_poke_seed', position = 4, floating = true}
local function modify_card(card)
    card:set_ability(seed_center)
    card:set_edition('foil')
    card:set_seal('Red')
    card.ability.eternal = true
    card.ability.perishable = true
    card.ability.perish_tally = 5
    card.ability.rental = true
    card.pinned = true
    card.ability.cry_absolute = true
    card:set_debuff(true)
    SMODS.change_base(card, 'Spades', 14)
end

local ModState = {bench = new_area(5, 'bench')}
local function modifier_joker_effect()
    -- A card the preview copied (it is in the hand) and a real card it couldn't copy.
    modify_card(G.hand.cards[#G.hand.cards])
    modify_card(ModState.bench.cards[1])
    local poke_joker = ModState.bench.cards[2]
    apply_type_sticker(poke_joker, 'Fire')
    energize(poke_joker)
end
function Card:calculate_joker(context)
    if context.joker_main and self.ability.name == 'modifier_joker' then modifier_joker_effect() end
end

function mod_loc_register() end
function pseudorandom() return 0.5 end
function pseudoseed() return 0 end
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
for card_index = 1, 8 do
    local playing_card = Card({base = {id = card_index + 1, suit = 'Hearts', value = tostring(card_index + 1), nominal = card_index + 1}, ability = {name = 'Default Base', effect = ''}, x = card_index})
    G.hand:emplace(playing_card)
    G.playing_cards[#G.playing_cards + 1] = playing_card
end
ModState.bench:emplace(Card({base = {id = 10, suit = 'Hearts', value = '10', nominal = 10}, ability = {name = 'Default Base', effect = ''}}))
ModState.bench:emplace(Card({base = {}, ability = {name = 'charmander', set = 'Joker', fire_sticker = false, grass_sticker = true, extra = {ptype = 'Grass', mult = 4}}}))
G.jokers:emplace(Card({base = {}, ability = {name = 'modifier_joker', set = 'Joker', extra = {}}}))

-- Remember everything about the two playing cards and the Pokermon-style joker.
local function describe(card)
    local sprite_names = {}
    for sprite_name, sprite in pairs(card.children) do
        sprite_names[#sprite_names + 1] = sprite_name .. ':' .. tostring(sprite) .. ':' .. sprite.atlas .. ':' .. tostring(sprite.sprite_pos.x)
    end
    table.sort(sprite_names)
    local ability_entries = {}
    for key, value in pairs(card.ability) do
        if type(value) == 'table' then
            for inner_key, inner_value in pairs(value) do ability_entries[#ability_entries + 1] = key .. '.' .. inner_key .. '=' .. tostring(inner_value) end
        else
            ability_entries[#ability_entries + 1] = key .. '=' .. tostring(value)
        end
    end
    table.sort(ability_entries)
    return {
        center = card.config.center, ability = table.concat(ability_entries, ','), edition = tostring(card.edition),
        seal = tostring(card.seal), debuff = tostring(card.debuff), pinned = tostring(card.pinned),
        base = tostring(card.base.suit) .. ':' .. tostring(card.base.id) .. ':' .. tostring(card.base.value),
        sprites = table.concat(sprite_names, ','),
    }
end
local watched_cards = {copied_hand_card = G.hand.cards[8], real_bench_card = ModState.bench.cards[1], real_pokermon_joker = ModState.bench.cards[2]}
local descriptions_before = {}
for label, card in pairs(watched_cards) do descriptions_before[label] = describe(card) end

for selection_count = 1, 3 do
    PREVIEW.clear_cache()
    local selected_cards = {G.hand.cards[selection_count], G.hand.cards[selection_count + 1]}
    G.hand.highlighted = selected_cards
    local preview_result = PREVIEW.compute(selected_cards)
    expect(preview_result ~= nil, "preview ran for selection " .. selection_count .. " (" .. tostring(PREVIEW.last_error) .. ")")
end

local aspect_labels = {center = 'enhancement (set_ability)', ability = 'ability, stickers, Pokermon type and energy', edition = 'edition',
    seal = 'seal', debuff = 'debuff', pinned = 'pinned sticker', base = 'rank and suit (change_base)', sprites = 'sprites'}
for label, card in pairs(watched_cards) do
    local description_after = describe(card)
    for aspect, aspect_label in pairs(aspect_labels) do
        expect(description_after[aspect] == descriptions_before[label][aspect],
            label .. ": " .. aspect_label .. " unchanged (" .. tostring(descriptions_before[label][aspect]) .. " -> " .. tostring(description_after[aspect]) .. ")")
    end
end

-- Outside a preview the same changes happen.
modifier_joker_effect()
local real_bench_card = watched_cards.real_bench_card
expect(real_bench_card.config.center == seed_center and real_bench_card.edition.foil and real_bench_card.seal == 'Red' and real_bench_card.debuff == true,
    "normal scoring still changes enhancement, edition, seal and debuff")
expect(real_bench_card.base.id == 14 and real_bench_card.children.floating_sprite ~= nil, "normal scoring still changes rank and sprites")
expect(watched_cards.real_pokermon_joker.ability.fire_sticker == true and watched_cards.real_pokermon_joker.ability.extra.mult == 7,
    "normal scoring still changes Pokermon type and energy")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
