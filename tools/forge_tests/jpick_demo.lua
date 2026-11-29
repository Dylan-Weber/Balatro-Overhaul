local Store = JokerForge.store
local K = ForgeKinds
JP = {}
function JP.setup()
  Store.ensure_dirs()
  Store.items_list = {}
  Store.put_item({id = "jp1", kind = "tarot", name = "Void Ink", mode = "advanced", fields = {cost = 3, select = 1, pick_jokers = true}, effects = {{id = "jk_edition", v = "negative"}}})
  Store.put_item({id = "jp2", kind = "spectral", name = "Pawn Shop", mode = "advanced", fields = {cost = 4, select = 1, pick_jokers = true}, effects = {{id = "jk_destroy", n = 3}}})
  Store.put_item({id = "jp3", kind = "tarot", name = "Twin", mode = "advanced", fields = {cost = 3, select = 1, pick_jokers = true}, effects = {{id = "jk_copy", n = 1}, {id = "jk_sell", n = 5}}})
  K.register_all()
end
function JP.give(key)
  local c = create_card("Tarot", G.consumeables, nil, nil, nil, nil, key)
  c:add_to_deck()
  G.consumeables:emplace(c)
  return c
end
function JP.joker(key)
  local j = create_card("Joker", G.jokers, nil, nil, nil, nil, key)
  j:add_to_deck()
  G.jokers:emplace(j)
  return j
end
function JP.state()
  local t = {}
  for _, j in ipairs(G.jokers.cards) do t[#t + 1] = j.config.center.key .. (j.edition and j.edition.negative and "(neg)" or "") .. "$" .. tostring(j.sell_cost) end
  return table.concat(t, ",") .. " dollars=" .. tostring(G.GAME.dollars)
end
function JP.use(key)
  local c = JP.give(key)
  local J = G.jokers J:unhighlight_all()
  G.jokers:add_to_highlighted(G.jokers.cards[1])
  JP.can = K.can_use(c)
  G.FUNCS.use_card({config = {ref_table = c}})
end
