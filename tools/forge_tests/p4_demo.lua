local Store = JokerForge.store
P4T = {}
function P4T.setup()
  Store.ensure_dirs()
  Store.put({id = "p4a", kind = "joker", name = "Leveller", mode = "advanced", rarity = 1, cost = 4, rules = {{when = "hand_played", only = {{id = "position", v = "leftmost"}}, give = {{id = "balance"}}}}})
  Store.put({id = "p4b", kind = "joker", name = "Quick Win", mode = "advanced", rarity = 1, cost = 4, rules = {{when = "one_hand_win", only = {}, give = {{id = "set_money", n = 77}}}}})
  Store.put({id = "p4c", kind = "joker", name = "Gilder", mode = "advanced", rarity = 1, cost = 4, rules = {{when = "hand_drawn", only = {}, give = {{id = "held_seal", v = "Gold", n = 1}}}}})
  Store.put({id = "p4d", kind = "joker", name = "Setup", mode = "advanced", rarity = 1, cost = 4, rules = {{when = "blind_selected", only = {}, give = {{id = "fill_consumables", v = "Planet"}, {id = "interest_cap", n = 10}, {id = "make_negative", v = "self"}, {id = "redeem_voucher", v = "any"}}}}})
  JokerForge.joker.register_all()
end
function P4T.add(id)
  local key
  for k, v in pairs(G.P_CENTERS) do if v.forge_id == id and v.set == "Joker" then key = k end end
  local j = create_card("Joker", G.jokers, nil, nil, nil, nil, key)
  j:add_to_deck()
  G.jokers:emplace(j)
  return j
end
function P4T.texts()
  local T = require("functions/forge/forge_text")
  for _, id in ipairs({"p4a", "p4b", "p4c", "p4d"}) do HLOG("p4", "text", id, table.concat(T.lines(Store.get(id), "en") or {}, " / ")) end
  local c = {id = "x", kind = "joker", rules = {{when = "glass_broken", only = {{id = "held_suit_count", v = "Spades", op = "at_least", n = 2}, {id = "own_voucher", v = "v_grabber"}}, give = {{id = "held_enhance", v = "m_steel", n = 2}}}}}
  HLOG("p4", "text_fr", table.concat(T.lines(c, "fr") or {}, " / "))
  HLOG("p4", "text_es", table.concat(T.lines(c, "es_ES") or {}, " / "))
end
function P4T.checks()
  local R = require("functions/forge/forge_rules")
  local j = G.jokers.cards[1]
  local out = {}
  local function t(o) out[#out + 1] = o.id .. "=" .. tostring(R.check(o, {scoring_hand = {1, 2, 3}}, j, nil, "x")) end
  t({id = "position", v = "leftmost"}) t({id = "position", v = "rightmost"})
  t({id = "empty_slots", op = "at_least", n = 1}) t({id = "scoring_cards", op = "exactly", n = 3})
  t({id = "hand_number", op = "exactly", n = 1}) t({id = "hand_size", op = "exactly", n = 8})
  t({id = "own_voucher", v = "v_grabber"}) t({id = "own_tag", v = "tag_double"}) t({id = "self_sell", op = "at_least", n = 1})
  t({id = "self_edition", v = "negative"}) t({id = "held_suit_count", v = "Hearts", op = "at_least", n = 1}) t({id = "spent_round", op = "at_least", n = 3})
  HLOG("p4", "checks", table.concat(out, " "))
end
