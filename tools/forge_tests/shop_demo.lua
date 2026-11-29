local Store = JokerForge.store
local K = ForgeKinds
FSH = {}
function FSH.setup()
  Store.ensure_dirs()
  Store.items_list = {}
  Store.put_item({id = "sh1", kind = "shop", name = "Black Market", mode = "advanced", fields = {every = 1, from_ante = 1, price = 100, edition = "negative", only = "Joker", slots = 1}})
  K.register_all()
end
function FSH.state(tag)
  local t = {}
  for _, c in ipairs(G.shop_jokers and G.shop_jokers.cards or {}) do
    t[#t + 1] = (c.ability and c.ability.set or "?") .. (c.edition and c.edition.negative and "(neg)" or "") .. "$" .. tostring(c.cost) .. "/base" .. tostring(c.base_cost)
  end
  HLOG("sh", tag, "special", tostring(G.GAME.forge_special and G.GAME.forge_special.name), "disc", tostring(G.GAME.discount_percent), "tarot_rate", tostring(G.GAME.tarot_rate), "slots", tostring(G.GAME.shop and G.GAME.shop.joker_max), "cards", table.concat(t, ","))
end
