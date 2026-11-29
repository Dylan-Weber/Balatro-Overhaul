local Store = JokerForge.store
local K = ForgeKinds
SV = {}
function SV.setup()
  Store.ensure_dirs()
  Store.items_list = {}
  Store.put_item({id = "sv1", kind = "voucher", name = "Soul Seeker", mode = "advanced", fields = {cost = 10}, effects = {{id = "make_card", v = "c_soul", n = 1}}})
  Store.put_item({id = "sv2", kind = "voucher", name = "Soul Market", mode = "advanced", fields = {cost = 10, requires = "v_forge_sv1"}, effects = {{id = "legendary_shop"}}})
  Store.put_item({id = "sv3", kind = "voucher", name = "Copier", mode = "advanced", fields = {cost = 10}, effects = {{id = "joker_rarity", v = 3, n = 1}, {id = "copy_joker", n = 1}, {id = "copy_consumable", n = 1}}})
  K.register_all()
  HLOG("sv", "registered", tostring(G.P_CENTERS.v_forge_sv1 ~= nil), tostring(G.P_CENTERS.v_forge_sv2 ~= nil), "requires", G.P_CENTERS.v_forge_sv2 and G.P_CENTERS.v_forge_sv2.requires and G.P_CENTERS.v_forge_sv2.requires[1])
end
function SV.redeem(key)
  local c = Card(G.jokers.T.x, G.jokers.T.y, G.CARD_W, G.CARD_H, G.P_CARDS.empty, G.P_CENTERS[key], {bypass_discovery_center = true, bypass_discovery_ui = true})
  c.cost = 0
  c:redeem()
end
function SV.cons()
  local t = {}
  for _, c in ipairs(G.consumeables.cards) do t[#t + 1] = c.config.center.key end
  return table.concat(t, ",")
end
function SV.jokers()
  local t = {}
  for _, c in ipairs(G.jokers.cards) do t[#t + 1] = c.config.center.key .. ":" .. tostring(c.config.center.rarity) end
  return table.concat(t, ",")
end
function SV.legend_in_pool()
  local n = 0
  for r = 1, 3 do
    local pool = get_current_pool("Joker", ({0, 0.8, 0.99})[r])
    for _, k in ipairs(pool) do if G.P_CENTERS[k] and G.P_CENTERS[k].rarity == 4 then n = n + 1 end end
  end
  return n
end
