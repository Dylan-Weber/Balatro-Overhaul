local Store = JokerForge.store
P4B = {}
P4B.M = {glass_broken = 1, lucky_triggered = 2, joker_destroyed = 4, interest_paid = 8, card_enhanced = 16, seal_triggered = 32}
function P4B.setup()
  Store.ensure_dirs()
  local i = 0
  for w, n in pairs(P4B.M) do
    i = i + 1
    Store.put({id = "mg" .. i, kind = "joker", name = "M " .. i, mode = "advanced", rarity = 1, cost = 4, rules = {{when = w, only = {}, give = {{id = "interest_cap", n = n}}}}})
  end
  JokerForge.joker.register_all()
  P4B.keys = {}
  for k, v in pairs(G.P_CENTERS) do if type(v.forge_id) == "string" and v.forge_id:match("^mg%d$") then P4B.keys[#P4B.keys + 1] = k end end
end
function P4B.add_all()
  G.jokers.config.card_limit = 12
  for _, k in ipairs(P4B.keys) do local j = create_card("Joker", G.jokers, nil, nil, nil, nil, k) j:add_to_deck() G.jokers:emplace(j) end
  local x = create_card("Joker", G.jokers, nil, nil, nil, nil, "j_joker") x:add_to_deck() G.jokers:emplace(x) P4B.victim = x
end
function P4B.trigger()
  P4B.d0 = G.GAME.interest_cap or 25
  local c1 = G.hand.cards[1]
  c1:set_ability(G.P_CENTERS.m_glass, nil, true)
  c1:shatter()
  local c2 = G.hand.cards[2]
  c2:set_ability(G.P_CENTERS.m_lucky, nil, true)
  G.GAME.probabilities.normal = 1000
  c2:get_chip_mult()
  P4B.victim.getting_sliced = true
  P4B.victim:start_dissolve()
  require("functions/forge/forge_moments").fire("interest_paid", {forge_amount = 3})
  local c3 = G.hand.cards[3]
  c3:set_seal("Red", true, true)
  c3:calculate_seal({repetition = true, cardarea = G.play})
end
function P4B.effects()
  local R = require("functions/forge/forge_rules")
  local before_enh, before_ed = 0, 0
  R.DOS.held_enhance({v = "m_steel", n = 2})
  R.DOS.held_edition({v = "holo", n = 2})
  P4B.hand_n = #G.hand.cards
  R.DOS.held_destroy({n = 1})
  P4B.order = G.jokers.cards[1]
  local j1 = G.jokers.cards[1]
  R.DOS.swap_neighbour({v = "right"}, j1)
  P4B.swapped_from = j1
  R.DOS.give_pack({v = "p_arcana_normal_1"})
end
function P4B.report()
  local steel, holo = 0, 0
  for _, c in ipairs(G.hand.cards) do
    if c.config.center.key == "m_steel" then steel = steel + 1 end
    if c.edition and c.edition.holo then holo = holo + 1 end
  end
  local SP = package.loaded["functions/forge/forge_startpack"]
  HLOG("p4", "effects", "steel", steel, "holo", holo, "hand", P4B.hand_n, "->", #G.hand.cards, "swapped", tostring(G.jokers.cards[2] == P4B.swapped_from), "pack_queued", tostring(SP and SP.queued and #SP.queued or (G.GAME.forge_start_packs and #G.GAME.forge_start_packs) or "?"))
end
