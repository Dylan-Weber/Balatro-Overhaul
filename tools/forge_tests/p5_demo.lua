local Store = JokerForge.store
P5 = {}
P5.M = {card_retriggered = 1, deck_empty = 2, joker_bought = 4, consumable_sold = 8, tag_triggered = 16, held_triggered = 32}
function P5.setup()
  Store.ensure_dirs()
  local i = 0
  for w, n in pairs(P5.M) do
    i = i + 1
    Store.put({id = "pf" .. i, kind = "joker", name = "P5 " .. i, mode = "advanced", rarity = 1, cost = 4, rules = {{when = w, only = {}, give = {{id = "interest_cap", n = n}}}}})
  end
  JokerForge.joker.register_all()
end
function P5.add_all()
  G.jokers.config.card_limit = 20
  for ck, v in pairs(G.P_CENTERS) do local k = ck
    if type(v.forge_id) == "string" and v.forge_id:match("^pf%d$") and v.set == "Joker" then local j = create_card("Joker", G.jokers, nil, nil, nil, nil, k) j:add_to_deck() G.jokers:emplace(j) end
  end
end
function P5.moments()
  P5.c0 = G.GAME.interest_cap or 25
  card_eval_status_text(G.hand.cards[1], "extra", nil, nil, nil, {message = localize("k_again_ex")})
  local t = create_card("Tarot", G.consumeables, nil, nil, nil, nil, "c_fool") t:add_to_deck() G.consumeables:emplace(t) t:sell_card()
  local tg = Tag("tag_economy") add_tag(tg) tg:apply_to_run({type = "immediate"})
  local c = G.hand.cards[2] c:set_ability(G.P_CENTERS.m_steel, nil, true) c:get_chip_h_x_mult()
  for i = #G.deck.cards, 1, -1 do local x = G.deck.cards[i] G.deck:remove_card(x) G.discard:emplace(x) end
  local F = G.FUNCS F.draw_from_deck_to_hand()
end
function P5.checks()
  local R = require("functions/forge/forge_rules")
  local Pm = require("functions/forge/forge_power5")
  local j = G.jokers.cards[3]
  local out = {}
  local function t(o, ctx) out[#out + 1] = o.id .. (o.v and (":" .. tostring(o.v)) or "") .. "=" .. tostring(R.check(o, ctx or {}, j, nil, "x")) end
  G.GAME.round = (G.GAME.round or 0) + 3
  t({id = "joker_age", op = "at_least", n = 3})
  t({id = "discarded_round", op = "exactly", n = 2})
  local h = G.hand.cards
  local sc = {}
  for _, c in ipairs(h) do sc[#sc + 1] = c end
  t({id = "suits_played", op = "at_least", n = 2}, {scoring_hand = sc})
  t({id = "ante_parity", v = "odd"}) t({id = "ante_parity", v = "even"})
  local tt = create_card("Tarot", G.consumeables, nil, nil, nil, nil, "c_fool") tt:add_to_deck() G.consumeables:emplace(tt)
  t({id = "consumables_of", v = "Tarot", op = "at_least", n = 1}) t({id = "consumables_of", v = "Planet", op = "at_least", n = 1})
  t({id = "jokers_side", v = "left", op = "exactly", n = 2})
  G.GAME.hands.Pair.played = 4
  t({id = "hand_times", op = "at_least", n = 4}, {scoring_name = "Pair"})
  t({id = "real_time", v = Pm.day() and "day" or "night"})
  HLOG("p5", "checks", table.concat(out, " "))
end
function P5.effects_before()
  local ids = {}
  for _, c in ipairs(G.hand.cards) do ids[#ids + 1] = c.base.id end
  P5.b = {ids = table.concat(ids, ","), jokers = #G.jokers.cards, deck = #G.playing_cards, hand = #G.hand.cards, reward = G.GAME.blind.dollars}
  local keys = {} for _, x in ipairs(G.jokers.cards) do keys[#keys + 1] = x.config.center.key end P5.b.jkeys = table.concat(keys, ",")
  local D = require("functions/forge/forge_rules").DOS
  D.rank_up_held({n = 2}) D.suit_held({v = "Spades", n = 2}) D.transform_joker({}, G.jokers.cards[1]) D.debuff_joker({}, G.jokers.cards[1])
  D.add_sealed_card({v = "Red"}) D.blind_reward({n = 5}) D.destroy_rank({v = 14}) D.dup_held({n = 1})
end
function P5.effects_after()
  local ids, spades, aces, red, deb = {}, 0, 0, 0, 0
  for _, c in ipairs(G.hand.cards) do ids[#ids + 1] = c.base.id if c.base.suit == "Spades" then spades = spades + 1 end end
  for _, c in ipairs(G.playing_cards) do if c.base.id == 14 and not c.destroyed then aces = aces + 1 end if c.seal == "Red" then red = red + 1 end end
  for _, x in ipairs(G.jokers.cards) do if x.debuff then deb = deb + 1 end end
  local keys = {} for _, x in ipairs(G.jokers.cards) do keys[#keys + 1] = x.config.center.key end
  HLOG("p5", "eff", "ids", P5.b.ids, "->", table.concat(ids, ","), "spades", spades, "jokers", P5.b.jokers, "->", #G.jokers.cards, "transformed", tostring(P5.b.jkeys ~= table.concat(keys, ",")), "debuffed", deb, "red_seal", red, "reward", P5.b.reward, "->", G.GAME.blind.dollars, "aces_left", aces, "hand", P5.b.hand, "->", #G.hand.cards)
end
