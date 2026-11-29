local Store = JokerForge.store
P6 = {}
P6.M = {blind_overkill = 1, pack_card_taken = 2, broke = 4, boss_rerolled = 8, seal_added = 16, edition_added = 32}
function P6.setup()
  Store.ensure_dirs()
  local i = 0
  for w, n in pairs(P6.M) do
    i = i + 1
    Store.put({id = "ps" .. i, kind = "joker", name = "P6 " .. i, mode = "advanced", rarity = 1, cost = 4, rules = {{when = w, only = {}, give = {{id = "interest_cap", n = n}}}}})
  end
  Store.put({id = "psm", kind = "joker", name = "P6 money", mode = "advanced", rarity = 1, cost = 4, rules = {{when = "hand_played", only = {}, give = {{id = "money_to_chips", n = 2}}}}})
  JokerForge.joker.register_all()
end
function P6.add_all()
  G.jokers.config.card_limit = 20
  for ck, v in pairs(G.P_CENTERS) do local k = ck
    if type(v.forge_id) == "string" and v.forge_id:match("^ps%w$") and v.set == "Joker" then local j = create_card("Joker", G.jokers, nil, nil, nil, nil, k) j:add_to_deck() G.jokers:emplace(j) end
  end
  P6.c0 = G.GAME.interest_cap or 25
end
function P6.bits() HLOG("p6", "bits", (G.GAME.interest_cap or 25) - P6.c0) end
function P6.round_moments()
  G.hand.cards[1]:set_seal("Red")
  local j for _, x in ipairs(G.jokers.cards) do if not x.edition then j = x break end end
  j:set_edition({foil = true})
  ease_dollars(-(G.GAME.dollars + 1))
end
function P6.checks()
  local R = require("functions/forge/forge_rules")
  local j = G.jokers.cards[1]
  local out = {}
  local function t(o, ctx) out[#out + 1] = o.id .. (o.v and (":" .. tostring(o.v)) or "") .. (o.n and ("/" .. tostring(o.n)) or "") .. "=" .. tostring(R.check(o, ctx or {}, j, nil, "x")) end
  G.GAME.dollars = 15
  t({id = "money_multiple", n = 5}) t({id = "money_multiple", n = 4})
  t({id = "colour_majority", v = "red"}) t({id = "colour_majority", v = "black"})
  t({id = "boss_disabled"})
  t({id = "blind_size", op = "at_least", n = 100}) t({id = "blind_size", op = "at_least", n = 1e9})
  G.GAME.skips = 2
  t({id = "skips", op = "at_least", n = 2}) t({id = "skips", op = "at_least", n = 3})
  G.GAME.used_vouchers.v_grabber = true
  t({id = "vouchers_count", op = "at_least", n = 1})
  t({id = "tags_count", op = "at_least", n = 0}) t({id = "tags_count", op = "at_least", n = 9})
  G.GAME.chips = 500
  t({id = "round_score", op = "at_least", n = 300}) t({id = "round_score", op = "at_least", n = 600})
  HLOG("p6", "checks", table.concat(out, " "))
end
function P6.effects_before()
  local D = require("functions/forge/forge_rules").DOS
  local c = G.playing_cards[1]
  local t = create_card("Tarot", G.consumeables, nil, nil, nil, nil, "c_fool") t:add_to_deck() G.consumeables:emplace(t)
  P6.b = {hs = G.hand.config.card_limit, perma = c.ability.perma_bonus or 0, dollars = G.GAME.dollars}
  local sell = 0 for _, x in ipairs(G.jokers.cards) do sell = sell + (x.sell_cost or 0) end
  P6.b.sell = sell
  D.hand_size_round({n = 2}) D.money_sell_total({}) D.deck_perma_chips({n = 3}) D.neg_consumable({}) D.rarity_shop({v = "Rare"}) D.shop_voucher_add({})
  local sc = {G.hand.cards[2], G.hand.cards[3]}
  D.seal_played({v = "Gold"}, nil, nil, {scoring_hand = sc})
  P6.sc = sc
end
function P6.effects_after()
  local c = G.playing_cards[1]
  local neg = 0 for _, x in ipairs(G.consumeables.cards) do if x.edition and x.edition.negative then neg = neg + 1 end end
  HLOG("p6", "eff", "hs", P6.b.hs, "->", G.hand.config.card_limit, "perma", P6.b.perma, "->", c.ability.perma_bonus, "dollars", P6.b.dollars, "->", G.GAME.dollars, "sell", P6.b.sell, "neg", neg, "gold", tostring(P6.sc[1].seal), tostring(P6.sc[2].seal), "pending", G.GAME.forge_voucher_pending, "rarity", G.GAME.forge_rarity_round and G.GAME.forge_rarity_round.v)
end
function P6.shop_count()
  local rares, n = 0, 0
  for _, c in ipairs(G.shop_jokers.cards) do if c.ability.set == "Joker" then n = n + 1 if c.config.center.rarity == 3 then rares = rares + 1 end end end
  HLOG("p6", "shop", "vouchers", #G.shop_vouchers.cards, "pending", G.GAME.forge_voucher_pending, "jokers", n, "rares", rares, "hs", G.hand.config.card_limit)
end
function P6.rarity_sample(on)
  G.GAME.forge_rarity_round = on and {v = "Rare", round = G.GAME.round} or nil
  local r = 0
  for i = 1, 60 do
    local c = create_card("Joker", G.shop_jokers, nil, nil, nil, nil, nil, "sho")
    if c.config.center.rarity == 3 then r = r + 1 end
    c:remove()
  end
  HLOG("p6", "rarity", tostring(on), r, "of 60")
end
function P6.amount() HLOG("p6", "amount", require("functions/forge/forge_rules").AMOUNT.money_to_chips({n = 2}), "dollars", G.GAME.dollars) end
function P6.texts()
  local T = require("functions/forge/forge_text")
  local R = require("functions/forge/forge_rules")
  local Pm = require("functions/forge/forge_power6")
  for _, lang in ipairs({"en", "fr", "es_ES"}) do
    local rules = {}
    for i, w in ipairs(Pm.WHEN) do
      rules[#rules + 1] = {when = w, only = {R.DEFAULT_ONLY[Pm.ONLY[i]]()}, give = {R.DEFAULT_GIVE[Pm.GIVE[i]]()}}
    end
    rules[#rules + 1] = {when = "hand_played", only = {R.DEFAULT_ONLY[Pm.ONLY[7]](), R.DEFAULT_ONLY[Pm.ONLY[8]]()}, give = {R.DEFAULT_GIVE[Pm.GIVE[7]](), R.DEFAULT_GIVE[Pm.GIVE[8]]()}}
    local ok, lines = pcall(T.rule_lines, {kind = "joker", mode = "advanced", rules = rules}, lang)
    HLOG("p6", "text", lang, tostring(ok), type(lines) == "table" and table.concat(lines, " // ") or tostring(lines))
  end
end
