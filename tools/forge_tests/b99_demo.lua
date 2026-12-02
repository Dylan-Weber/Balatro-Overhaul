B99 = {}
function B99.setup()
  local S = JokerForge.store
  S.ensure_dirs()
  S.put({id = "b99c", kind = "joker", name = "Glass Rain", mode = "advanced", rarity = 1, cost = 4, enabled = true,
    rules = {{when = "card_scored", only = {{id = "chance", n = 2}}, give = {{id = "change", v = "m_glass"}, {id = "debuff_card", n = 1}}}}})
  JokerForge.joker.register_all()
end
function B99.add()
  for key, center in pairs(G.P_CENTERS) do
    if center.forge_id == "b99c" then local j = create_card("Joker", G.jokers, nil, nil, nil, nil, key) j:add_to_deck() G.jokers:emplace(j) end
  end
  HLOG("b99", "jokers", #G.jokers.cards)
end
function B99.play()
  for _, c in ipairs(G.hand.cards) do c:set_ability(G.P_CENTERS.c_base, nil, true) end
  local hand = G.hand
  hand:unhighlight_all()
  B99.played = {}
  for i = 1, math.min(5, #G.hand.cards) do
    local c = G.hand.cards[i]
    if c.base.value ~= nil then G.hand:add_to_highlighted(c, true) B99.played[#B99.played + 1] = c end
  end
  G.FUNCS.play_cards_from_highlighted()
end
function B99.check(tag)
  local same, diff, glass = 0, 0, 0
  for _, c in ipairs(B99.played or {}) do
    local g = c.config.center.key == "m_glass"
    local d = false
    for k, v in pairs(c.ability) do if type(k) == "string" and k:find("debuff") and v then d = true end end
    if c.debuff then d = true end
    if g then glass = glass + 1 end
    if g == d then same = same + 1 else diff = diff + 1 end
  end
  HLOG("b99", "chance", tag, "cards", #(B99.played or {}), "glass", glass, "match", same, "mismatch", diff)
end
function B99.guards()
  local St = require("functions/forge/forge_stickers")
  local saved = St.any
  St.any = {}
  B99.sticker_saved = saved
  local ok1, e1 = pcall(function() return Card(0, 0, 1, 1, nil, nil) end)
  HLOG("b99", "nil_center", tostring(ok1), ok1 and tostring(e1.config.center and e1.config.center.key) or tostring(e1))
  if ok1 and e1 then e1:remove() end
  local j = G.jokers.cards[1]
  if j and j.children.center then j.children.center.atlas = nil end
end
function B99.guards_after()
  local St = require("functions/forge/forge_stickers")
  HLOG("b99", "survived_draw", "sticker_any_type", type(St.any), "atlas", tostring(G.jokers.cards[1] and G.jokers.cards[1].children.center.atlas ~= nil))
  St.any = B99.sticker_saved
end
function B99.tooltip()
  local j = G.jokers.cards[1]
  local real = j.config.center
  local fake = {}
  for k, v in pairs(real) do fake[k] = v end
  fake.key, fake.forge_id, fake.mod, fake.name = "j_fakemod_boom", nil, {id = "FakeMod"}, "Boom Joker"
  fake.loc_vars = function() error("boom from fake mod") end
  fake.generate_ui = function() error("boom from fake mod ui") end
  j.config.center = fake
  local gcu = generate_card_ui
  generate_card_ui = function() error("boom from fake mod ui") end
  local ok, r = pcall(function() return j:generate_UIBox_ability_table() end)
  generate_card_ui = gcu
  j.config.center = real
  HLOG("b99", "tooltip", tostring(ok), ok and type(r) == "table" and tostring(r.name and r.name[1] and r.name[1].config.text) or tostring(r))
end
function B99.preview_tap()
  G.SETTINGS.score_preview_enabled = true
  G.SETTINGS.score_preview_tap = true
  PREVIEW.reset()
  local hand = G.hand
  hand:unhighlight_all()
  for i = 1, 3 do G.hand:add_to_highlighted(G.hand.cards[i], true) end
  G.hand:parse_highlighted()
end
function B99.preview_log(tag)
  HLOG("b99", "preview", tag, "text", tostring(PREVIEW.text.value), "last", tostring(PREVIEW.last ~= nil), "waiting", tostring(PREVIEW.tap_waiting))
end
