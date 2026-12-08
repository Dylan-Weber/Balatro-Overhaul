-- Overhaul's multiplayer decks keep their rules in G.GAME.modifiers. A deck
-- that mixes several decks into one (Lost Edition's Neapolitan Deck, the
-- Multiplayer mod's Cocktail Deck, any other mod's) copies the config of the
-- decks it mixes in. Each multiplayer deck carries its rules in that config
-- (mp_rules), so the rules must reach the run through any such mixer.
-- Run from the repo root: luajit tools/ui_tests/neapolitan_mp_decks_test.lua
local root = (arg and arg[0] and arg[0]:match("^(.*)/tools/ui_tests/") or ".") .. "/assets/"
package.path = root .. "?.lua;" .. package.path

local failures = 0
local function check(name, condition, detail)
    if condition then
        print("ok   " .. name)
    else
        failures = failures + 1
        print("FAIL " .. name .. " " .. tostring(detail))
    end
end

G = {
    SETTINGS = { language = 'en-us' },
    FUNCS = { toggle_shop = function() end },
    P_CENTERS = {
        b_red = { key = 'b_red', name = 'Red Deck', set = 'Back', config = { discards = 1 } },
        b_blue = { key = 'b_blue', name = 'Blue Deck', set = 'Back', config = { hands = 1 } },
        b_any_mixer = { key = 'b_any_mixer', name = 'Mixer Deck', set = 'Back', config = {} },
    },
}
mp_log = { info = function() end, warn = function() end }
localize = function(args) return type(args) == 'table' and args.key or args end
Event = function(event_definition) return event_definition end

-- Merges deck configs the way Lost Edition's Neapolitan does: numbers add up,
-- tables merge key by key, anything else is copied over.
local function merge_configs(target_config, source_config)
    for config_key, config_value in pairs(source_config or {}) do
        if type(config_value) == 'number' and type(target_config[config_key]) == 'number' then
            target_config[config_key] = target_config[config_key] + config_value
        elseif type(config_value) == 'table' then
            target_config[config_key] = merge_configs(type(target_config[config_key]) == 'table' and target_config[config_key] or {}, config_value)
        else
            target_config[config_key] = config_value
        end
    end
    return target_config
end

-- Stands in for the vanilla Back:apply_to_run with SMODS' deck apply: a mixer
-- deck swaps in the merged config of the decks it mixes in. It saves its list
-- under a name Overhaul has never heard of.
local mixed_in_by_deck = {}
Back = {
    apply_to_run = function(self)
        local mixed_in_list = mixed_in_by_deck[self.effect.center.key]
        if mixed_in_list then
            local merged_config = {}
            for _, deck_key in ipairs(mixed_in_list) do merge_configs(merged_config, G.P_CENTERS[deck_key].config) end
            self.effect.config = merged_config
            G.GAME.modifiers.some_other_mods_deck_list = mixed_in_list
        end
    end,
}
Card = {
    set_cost = function(self) self.cost = self.base_cost end,
    open = function() G.GAME.pack_choices = 1 end,
}

local decks = dofile(root .. "multiplayer/bom_decks.lua")
bom_decks = decks
decks.init()

local function copy_config(config)
    local copied = {}
    for config_key, config_value in pairs(config or {}) do
        copied[config_key] = type(config_value) == 'table' and copy_config(config_value) or config_value
    end
    return copied
end

local function new_back(deck_key)
    -- Back:init copies the center's config, as the game does.
    return { effect = { center = G.P_CENTERS[deck_key], config = copy_config(G.P_CENTERS[deck_key].config) } }
end

local function start_run(deck_key, mixed_in_list)
    G.GAME = { modifiers = {}, round_resets = { ante = 1 } }
    mixed_in_by_deck[deck_key] = mixed_in_list
    G.GAME.selected_back = new_back(deck_key)
    Back.apply_to_run(G.GAME.selected_back)
    return G.GAME.modifiers
end

local expected_rules = {
    b_mp_lilac = { mp_lilac = true },
    b_mp_seer = { mp_money_cap = 40 },
    b_mp_cobalt = { mp_cobalt = true },
    b_mp_gemini = { mp_gemini = true },
    b_mp_random = { mp_random = true },
}

check("multiplayer decks are registered as decks", G.P_CENTERS.b_mp_lilac and G.P_CENTERS.b_mp_lilac.mp_deck == true)
for deck_key, rules in pairs(expected_rules) do
    local config_rules = G.P_CENTERS[deck_key].config.mp_rules or {}
    for rule_key, rule_value in pairs(rules) do
        check(deck_key .. " config carries rule " .. rule_key, config_rules[rule_key] == rule_value, config_rules[rule_key])
    end
end
check("Tangerine Deck has no rules to carry", G.P_CENTERS.b_mp_tangerine.config.mp_rules == nil)
check("Seer Deck keeps its voucher and Medium in config", G.P_CENTERS.b_mp_seer.config.voucher == 'v_clearance_sale' and G.P_CENTERS.b_mp_seer.config.consumables[1] == 'c_medium')

decks.init()
local registered_again = G.P_CENTERS.b_mp_cobalt.config.mp_rules
decks.ensure_registered()
check("registering again keeps the same rules table", G.P_CENTERS.b_mp_cobalt.config.mp_rules == registered_again)

-- A multiplayer deck picked on its own still sets its rules.
local cobalt_alone = start_run('b_mp_cobalt')
check("Cobalt Deck on its own sets its rule", cobalt_alone.mp_cobalt == true)
check("Cobalt Deck on its own is the run's multiplayer deck", G.GAME.mp_deck == 'b_mp_cobalt')

-- Every multiplayer deck with a rule keeps it inside a mixer Overhaul knows nothing about.
for deck_key, rules in pairs(expected_rules) do
    local modifiers = start_run('b_any_mixer', { 'b_red', deck_key })
    for rule_key, rule_value in pairs(rules) do
        check(deck_key .. " rule " .. rule_key .. " applies inside a mixed deck", modifiers[rule_key] == rule_value, modifiers[rule_key])
    end
end

local three_decks = start_run('b_any_mixer', { 'b_mp_lilac', 'b_mp_cobalt', 'b_mp_seer' })
check("three mixed-in multiplayer decks all apply", three_decks.mp_lilac and three_decks.mp_cobalt and three_decks.mp_money_cap == 40)
check("the mixer does not become a multiplayer deck", G.GAME.mp_deck == nil, G.GAME.mp_deck)
check("the mixer still merges plain stats", G.GAME.selected_back.effect.config.voucher == 'v_clearance_sale')

local vanilla_only = start_run('b_any_mixer', { 'b_red', 'b_blue' })
check("a mix without multiplayer decks adds no multiplayer rule",
    not (vanilla_only.mp_lilac or vanilla_only.mp_cobalt or vanilla_only.mp_gemini or vanilla_only.mp_random or vanilla_only.mp_money_cap))

-- The rules now change the game: Cobalt adds a pack choice, Lilac discounts vouchers.
start_run('b_any_mixer', { 'b_mp_cobalt', 'b_mp_lilac', 'b_red' })
local booster = { ability = { set = 'Booster' }, base_cost = 4 }
Card.open(booster)
check("Cobalt inside a mixed deck gives +1 pack choice", G.GAME.pack_choices == 2, G.GAME.pack_choices)
Card.set_cost(booster)
check("Cobalt inside a mixed deck makes packs cost $2 more", booster.cost == 6, booster.cost)
local voucher = { ability = { set = 'Voucher' }, base_cost = 10 }
Card.set_cost(voucher)
check("Lilac inside a mixed deck halves voucher prices in Ante 1", voucher.cost == 5, voucher.cost)

check("a config without rules changes nothing", decks.apply_config_rules({ hands = 1 }) == false)

print(failures == 0 and "ALL OK" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
