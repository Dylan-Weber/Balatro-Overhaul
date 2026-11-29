local FS = {}
local Hooks = require("overhaul.hooks")

FS.ONLY = {"Joker", "Tarot", "Planet", "Spectral", "Base"}
FS.RATES = {Joker = "joker_rate", Tarot = "tarot_rate", Planet = "planet_rate", Spectral = "spectral_rate", Base = "playing_card_rate"}
FS.DEFAULT = {Joker = 20, Tarot = 4, Planet = 4, Spectral = 2, Base = 4}

local function store() return JokerForge and JokerForge.store end
local function f(c) return type(c.fields) == "table" and c.fields or {} end

function FS.items()
  local out = {}
  local S = store()
  for _, c in ipairs(S and S.live_items and S.live_items() or {}) do
    if c.kind == "shop" then out[#out + 1] = c end
  end
  return out
end

function FS.pick(n, ante)
  for _, c in ipairs(FS.items()) do
    local fl = f(c)
    local every = math.max(1, math.floor(tonumber(fl.every) or 3))
    local from = math.max(1, math.floor(tonumber(fl.from_ante) or 1))
    if n % every == 0 and ante >= from then return c end
  end
end

function FS.start()
  local g = G.GAME
  if not g or g.forge_special then return end
  g.forge_shop_n = (tonumber(g.forge_shop_n) or 0) + 1
  local c = FS.pick(g.forge_shop_n, g.round_resets and g.round_resets.ante or 1)
  if not c then return end
  local fl = f(c)
  local back = {discount_percent = g.discount_percent or 0, rates = {}, slots = 0}
  local price = tonumber(fl.price) or 0
  if price ~= 0 then g.discount_percent = (g.discount_percent or 0) - price end
  if fl.only and fl.only ~= "none" and FS.RATES[fl.only] then
    for k, key in pairs(FS.RATES) do
      back.rates[key] = g[key]
      g[key] = (k == fl.only) and math.max(tonumber(g[key]) or 0, FS.DEFAULT[k]) or 0
    end
  end
  local slots = math.floor(tonumber(fl.slots) or 0)
  if slots > 0 and change_shop_size then
    back.slots = slots
    change_shop_size(slots)
  end
  g.forge_special = {id = c.id, name = c.name, edition = fl.edition, only = fl.only, back = back}
end

function FS.stop()
  local g = G.GAME
  local sp = g and g.forge_special
  if not sp then return end
  local back = sp.back or {}
  g.discount_percent = back.discount_percent or 0
  for key, v in pairs(back.rates or {}) do g[key] = v end
  if (back.slots or 0) > 0 and change_shop_size then change_shop_size(-back.slots) end
  g.forge_special = nil
end

function FS.matches(card, want)
  local set = card and card.ability and card.ability.set
  if want == "Base" then return set == "Default" or set == "Enhanced" end
  return set == want
end

function FS.decorate(card)
  local sp = G.GAME and G.GAME.forge_special
  if not (sp and card and card.set_edition) then return end
  local ed = sp.edition
  if ed and ed ~= "none" then
    local R = require("functions/forge/forge_rules")
    local arg = R.edition_arg and R.edition_arg(ed)
    if arg then
      card:set_edition(arg, true, true)
      if card.set_cost then card:set_cost() end
    end
  end
end

function FS.announce()
  local sp = G.GAME and G.GAME.forge_special
  if not sp then return end
  local Q = rawget(_G, "QOL")
  local text = string.format(mod_loc("Special shop: %s"), sp.name or "")
  if Q and Q.toast then pcall(Q.toast, text, G.C.PURPLE) end
  pcall(play_sound, "gold_seal", 1.2, 0.5)
end

function FS.install()
  if FS.installed then return end
  FS.installed = true
  Hooks.wrap("G.FUNCS", "cash_out", function(orig) return function(...)
    pcall(FS.start)
    local r = orig(...)
    if G.GAME and G.GAME.forge_special then
      local t0 = nil
      G.E_MANAGER:add_event(Event({blocking = false, blockable = false, func = function()
        if not (G.GAME and G.GAME.forge_special) then return true end
        if not (G.STATE == G.STATES.SHOP and G.shop and G.shop_jokers and #G.shop_jokers.cards > 0) then return false end
        if G.shop.VT and G.shop.T and math.abs(G.shop.VT.y - G.shop.T.y) > 0.05 then t0 = nil return false end
        t0 = t0 or G.TIMERS.REAL
        if G.TIMERS.REAL - t0 < 0.3 then return false end
        pcall(FS.announce)
        return true
      end}))
    end
    return r
  end end, {id = "forge_shops.cash_out"})
  Hooks.wrap("G.FUNCS", "toggle_shop", function(orig) return function(...)
    pcall(FS.stop)
    return orig(...)
  end end, {id = "forge_shops.toggle"})
  Hooks.wrap(_G, "create_card_for_shop", function(orig) return function(...)
    local card = orig(...)
    local sp = G.GAME and G.GAME.forge_special
    local want = sp and sp.only
    if want and want ~= "none" then
      local tries = 0
      while card and tries < 10 and not FS.matches(card, want) do
        tries = tries + 1
        pcall(function() card:remove() end)
        card = orig(...)
      end
    end
    pcall(FS.decorate, card)
    return card
  end end, {id = "forge_shops.card"})
end

local function register_strings()
  if not mod_loc_register then return end
  mod_loc_register{
    fr = {["Special shop"] = "Boutique spéciale", ["Special shop: %s"] = "Boutique spéciale : %s", ["Special shops"] = "Boutiques spéciales", ["Every Nth shop"] = "Toutes les N boutiques", ["From ante"] = "Dès la mise",
      ["Price change"] = "Changement de prix", ["Edition on everything"] = "Édition sur tout", ["Only sells"] = "Vend seulement", ["Extra card slots"] = "Places en plus", ["Everything"] = "Tout",
      ["Every {C:attention}%s{} shops"] = "Toutes les {C:attention}%s{} boutiques", ["Prices {C:attention}%s{}"] = "Prix {C:attention}%s{}", ["Everything is {C:dark_edition}%s{}"] = "Tout est {C:dark_edition}%s{}",
      ["Only sells {C:attention}%s{}"] = "Vend seulement {C:attention}%s{}", ["{C:attention}+%s{} card slots"] = "{C:attention}+%s{} places", ["Playing cards"] = "Cartes à jouer"},
    es = {["Special shop"] = "Tienda especial", ["Special shop: %s"] = "Tienda especial: %s", ["Special shops"] = "Tiendas especiales", ["Every Nth shop"] = "Cada N tiendas", ["From ante"] = "Desde la apuesta",
      ["Price change"] = "Cambio de precio", ["Edition on everything"] = "Edición en todo", ["Only sells"] = "Solo vende", ["Extra card slots"] = "Espacios extra", ["Everything"] = "Todo",
      ["Every {C:attention}%s{} shops"] = "Cada {C:attention}%s{} tiendas", ["Prices {C:attention}%s{}"] = "Precios {C:attention}%s{}", ["Everything is {C:dark_edition}%s{}"] = "Todo es {C:dark_edition}%s{}",
      ["Only sells {C:attention}%s{}"] = "Solo vende {C:attention}%s{}", ["{C:attention}+%s{} card slots"] = "{C:attention}+%s{} espacios", ["Playing cards"] = "Cartas de juego"},
  }
end
register_strings()

return FS
