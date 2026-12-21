-- Score previews run the real scoring code, so anything outside the copied cards and
-- G.GAME that scoring code writes to must come back unchanged:
--   * profile and settings writers (unlock_card, set_joker_usage, G:save_progress ...)
--     do nothing, and direct writes to the profile or G.SETTINGS are undone;
--   * Steamodded's own state tables, each loaded mod's config and the mod's namespace
--     table (the global named after its id or prefix) are restored;
--   * objects G.GAME holds that have a class (the deck, Steamodded's scoring
--     calculation, tags) are copies inside the preview;
--   * data tables a mod keeps on a card beside ability (card.params, mod fields) are
--     copies;
--   * sprites and UI boxes created during the preview are dropped from the registries.
-- Usage: luajit tools/ui_tests/score_preview_global_state_test.lua <path to functions/score_preview.lua>
local preview_path = arg[1] or "assets/functions/score_preview.lua"
local failure_count, check_count = 0, 0
local function expect(condition, message)
    check_count = check_count + 1
    if not condition then failure_count = failure_count + 1; print("FAIL " .. message) end
end

local function no_operation() end

G = {FUNCS = {}, STATES = {SELECTING_HAND = 1}, STATE = 1, C = {}, E_MANAGER = {add_event = no_operation, queues = {base = {}}},
    I = {CARD = {}, CARDAREA = {}, NODE = {}, MOVEABLE = {}, SPRITE = {}, UIBOX = {}}, STAGE = 1, STAGE_OBJECTS = {{}}}
local save_progress_calls = 0
G.save_progress = function() save_progress_calls = save_progress_calls + 1 end
G.SETTINGS = {profile = 1, GAMESPEED = 4}
G.PROFILES = {{career_stats = {c_rounds = 3}, progress = {joker_stickers = {tally = 1}}, joker_usage = {j_joker = {count = 2}}}}

-- Vanilla profile writers: unlock_card marks the center and writes the profile.
local joker_center = {name = 'Joker', key = 'j_joker', unlocked = false}
function unlock_card(center)
    center.unlocked = true
    G.PROFILES[G.SETTINGS.profile].unlocked_count = (G.PROFILES[G.SETTINGS.profile].unlocked_count or 0) + 1
end
function set_joker_usage()
    G.PROFILES[G.SETTINGS.profile].joker_usage.j_joker.count = G.PROFILES[G.SETTINGS.profile].joker_usage.j_joker.count + 1
end

-- Steamodded with a state table and one loaded mod with a config and a namespace table.
SMODS = {Mods = {TestMod = {can_load = true, prefix = 'tm', config = {bonus_level = 1}}}, preview_state = {evaluations = 0}}
testmod = {cards_seen = 0, remembered = {}}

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

local Card = {}
Card.__index = Card
function Card:get_id() return self.base.id end
function Card:is_suit(suit) return self.base.suit == suit end
local function new_card(fields)
    fields.T = {x = fields.x or 0, y = 0}
    fields.config = fields.config or {center = {name = fields.ability.name}}
    fields.states = {}
    local card = setmetatable(fields, Card)
    G.I.CARD[#G.I.CARD + 1] = card
    return card
end

local Back, ScoringCalculation, Tag = {}, {}, {}
Back.__index, ScoringCalculation.__index, Tag.__index = Back, ScoringCalculation, Tag

-- The joker every case goes through.
local function global_writer_effect()
    unlock_card(joker_center)
    set_joker_usage()
    G:save_progress()
    G.PROFILES[G.SETTINGS.profile].career_stats.c_rounds = 99
    G.PROFILES[G.SETTINGS.profile].progress.joker_stickers.tally = 99
    G.SETTINGS.GAMESPEED = 1
    G.SETTINGS.added_by_preview = true
    SMODS.preview_state.evaluations = SMODS.preview_state.evaluations + 1
    SMODS.Mods.TestMod.config.bonus_level = 5
    testmod.cards_seen = testmod.cards_seen + 1
    testmod.remembered[#testmod.remembered + 1] = 'card'
    G.GAME.selected_back.effect.config.extra_hand_bonus = 9
    G.GAME.selected_back.triggered_this_hand = true
    G.GAME.current_scoring_calculation.used_formula = 'changed'
    G.GAME.tags[1].triggered = true
    G.GAME.tags[1].config.charges = 0
    local hand_card = G.hand.cards[#G.hand.cards]
    hand_card.params.bonus = 50
    hand_card.poke_data.level = 3
    local sprite = {atlas = 'new'}
    G.I.SPRITE[#G.I.SPRITE + 1] = sprite
    G.I.MOVEABLE[#G.I.MOVEABLE + 1] = sprite
    G.I.UIBOX[#G.I.UIBOX + 1] = {definition = 'popup'}
end
function Card:calculate_joker(context)
    if context.joker_main and self.ability.name == 'global_writer' then global_writer_effect() end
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

local real_back = setmetatable({name = 'Red Deck', effect = {config = {extra_hand_bonus = 1}}}, Back)
local real_scoring_calculation = setmetatable({key = 'multiply', used_formula = 'chips x mult'}, ScoringCalculation)
local real_tag = setmetatable({key = 'tag_double', triggered = false, config = {charges = 1}}, Tag)
G.GAME = {current_round = {hands_left = 4, discards_left = 3, hands_played = 0}, dollars = 4, blind = {name = 'Small Blind', config = {}},
    round_scores = {}, selected_back = real_back, current_scoring_calculation = real_scoring_calculation, tags = {real_tag}}
G.hand = new_area(8, 'hand')
G.play = new_area(5, 'play')
G.jokers = new_area(5, 'joker')
G.consumeables = new_area(2, 'joker')
G.deck = new_area(52, 'deck')
G.discard = new_area(500, 'discard')
G.playing_cards = {}
for card_index = 1, 8 do
    local playing_card = new_card({base = {id = card_index + 1, suit = 'Hearts', nominal = card_index + 1}, ability = {name = 'Default Base', effect = ''},
        params = {bonus = 1}, poke_data = {level = 1}, x = card_index})
    G.hand:emplace(playing_card)
    G.playing_cards[#G.playing_cards + 1] = playing_card
end
G.jokers:emplace(new_card({ability = {name = 'global_writer', set = 'Joker', extra = {}}, base = {}}))
local last_hand_card = G.hand.cards[8]
local sprite_count, moveable_count, uibox_count = #G.I.SPRITE, #G.I.MOVEABLE, #G.I.UIBOX

for selection_count = 1, 3 do
    PREVIEW.clear_cache()
    local selected_cards = {G.hand.cards[selection_count], G.hand.cards[selection_count + 1]}
    G.hand.highlighted = selected_cards
    local preview_result = PREVIEW.compute(selected_cards)
    expect(preview_result ~= nil, "preview ran for selection " .. selection_count .. " (" .. tostring(PREVIEW.last_error) .. ")")
end

local profile = G.PROFILES[1]
expect(joker_center.unlocked == false and profile.unlocked_count == nil, "unlock_card does nothing during a preview")
expect(profile.joker_usage.j_joker.count == 2, "set_joker_usage does nothing during a preview")
expect(save_progress_calls == 0, "G:save_progress does nothing during a preview")
expect(profile.career_stats.c_rounds == 3 and profile.progress.joker_stickers.tally == 1, "direct profile writes are undone")
expect(G.SETTINGS.GAMESPEED == 4 and G.SETTINGS.added_by_preview == nil, "direct settings writes are undone")
expect(SMODS.preview_state.evaluations == 0, "Steamodded state table is restored")
expect(SMODS.Mods.TestMod.config.bonus_level == 1, "mod config is restored")
expect(testmod.cards_seen == 0 and #testmod.remembered == 0, "mod namespace table is restored")
expect(real_back.effect.config.extra_hand_bonus == 1 and real_back.triggered_this_hand == nil, "the real deck (G.GAME.selected_back) is untouched")
expect(real_scoring_calculation.used_formula == 'chips x mult', "the real scoring calculation is untouched")
expect(real_tag.triggered == false and real_tag.config.charges == 1, "the real tag is untouched")
expect(G.GAME.selected_back == real_back and G.GAME.tags[1] == real_tag, "G.GAME keeps its real deck and tags")
expect(last_hand_card.params.bonus == 1, "card.params of a copied card is a copy")
expect(last_hand_card.poke_data.level == 1, "a mod's own data table on a copied card is a copy")
expect(#G.I.SPRITE == sprite_count and #G.I.MOVEABLE == moveable_count and #G.I.UIBOX == uibox_count, "sprites and UI boxes made during the preview are dropped")
expect(rawget(G, 'save_progress') ~= nil and unlock_card ~= no_operation, "the real save and unlock functions are back after the preview")

-- Outside a preview the writers work.
global_writer_effect()
expect(joker_center.unlocked == true and save_progress_calls == 1 and testmod.cards_seen == 1, "normal scoring still unlocks, saves and updates mod state")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
