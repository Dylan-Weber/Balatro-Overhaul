local FA = {}
local Hooks = require("overhaul.hooks")

FA.GOALS = {"win_runs", "reach_ante", "beat_blinds", "beat_bosses", "play_hands", "play_hand_type", "score_hand", "own_jokers", "sell_jokers", "use_consumables", "have_money", "reroll_shop", "skip_blinds"}
FA.PEAK = {reach_ante = true, score_hand = true, own_jokers = true, have_money = true}
FA.LABEL = {
  win_runs = "Win runs", reach_ante = "Reach an ante", beat_blinds = "Beat blinds", beat_bosses = "Beat Boss Blinds",
  play_hands = "Play hands", play_hand_type = "Play a poker hand", score_hand = "Score in one hand", own_jokers = "Own Jokers at once",
  sell_jokers = "Sell Jokers", use_consumables = "Use consumables", have_money = "Have money", reroll_shop = "Reroll the shop", skip_blinds = "Skip blinds",
}
FA.LINE = {
  win_runs = "Win %s runs", reach_ante = "Reach ante %s", beat_blinds = "Beat %s blinds", beat_bosses = "Beat %s Boss Blinds",
  play_hands = "Play %s hands", play_hand_type = "Play %s %s", score_hand = "Score %s chips in one hand", own_jokers = "Own %s Jokers at once",
  sell_jokers = "Sell %s Jokers", use_consumables = "Use %s consumables", have_money = "Have $%s", reroll_shop = "Reroll the shop %s times", skip_blinds = "Skip %s blinds",
}
FA.TIERS = {"Common", "Rare", "Epic", "Legendary"}

local function store() return JokerForge and JokerForge.store end
function FA.ach_id(id) return "forge_ach_" .. tostring(id) end

local function f(c) return type(c.fields) == "table" and c.fields or {} end

function FA.line(c)
  local fl = f(c)
  if not fl.goal and not (type(c.rules) == "table" and #c.rules > 0) then return mod_loc("Add a rule in the Rules tab") end
  local goal = fl.goal or "win_runs"
  local amt = tostring(math.floor(tonumber(fl.amount) or 1))
  local fmt = mod_loc(FA.LINE[goal] or FA.LINE.win_runs)
  if goal == "play_hand_type" then
    local hand = fl.hand or "Pair"
    local name = (localize and localize(hand, "poker_hands")) or hand
    if name == "ERROR" then name = hand end
    return string.format(fmt, amt, name)
  end
  return string.format(fmt, amt)
end

function FA.rule_line(c)
  local T = require("functions/forge/forge_text")
  local lang = G and G.SETTINGS and G.SETTINGS.language or "en-us"
  local key = (lang == "es_ES" or lang == "es_419") and "es" or (lang == "fr" and "fr" or "en")
  local W = T.W and (T.W[key] or T.W.en) or {}
  local S = T.S and (T.S[key] or T.S.en) or {}
  local parts = {}
  for i, r in ipairs(c.rules or {}) do
    local bit = W[r.when] or FA.WHEN_TEXT[key][r.when] or tostring(r.when)
    local onlys = {}
    for _, o in ipairs(r.only or {}) do
      local okt, t = pcall(T.only_text, o, key)
      if okt and t then onlys[#onlys + 1] = (o.neg and (mod_loc("not") .. " ") or "") .. t end
    end
    if #onlys > 0 then bit = bit .. ", " .. (S["if"] or "if") .. " " .. table.concat(onlys, " " .. mod_loc("and") .. " ") end
    parts[#parts + 1] = bit
  end
  local txt = table.concat(parts, "; ")
  txt = txt:gsub("{[^}]*}", "")
  local fl = f(c)
  local need = math.max(1, math.floor(tonumber(fl.amount) or 1))
  local scope = fl.scope or "all"
  local tail = need > 1 and string.format(mod_loc(scope == "run" and " (%s times in one run)" or scope == "round" and " (%s times in one round)" or " (%s times)"), tostring(need)) or ""
  return txt .. tail
end

function FA.items()
  local out = {}
  local S = store()
  for _, c in ipairs(S and S.live_items and S.live_items() or {}) do
    if c.kind == "achievement" then out[#out + 1] = c end
  end
  return out
end

function FA.register()
  if type(ACHIEVEMENT_DEFINITIONS) ~= "table" then return end
  for i = #ACHIEVEMENT_DEFINITIONS, 1, -1 do
    local a = ACHIEVEMENT_DEFINITIONS[i]
    if a and a.forge_made then table.remove(ACHIEVEMENT_DEFINITIONS, i) end
  end
  FA.by_goal = {}
  for i, c in ipairs(FA.items()) do
    local fl = f(c)
    local goal = fl.goal
    local def = {
      id = FA.ach_id(c.id), name = c.name or mod_loc("Achievement"), description = FA.line(c), category = "Forge",
      rarity = fl.tier or "Rare", order = 9000 + i, is_tracked = true, progress_required = math.max(1, math.floor(tonumber(fl.amount) or 1)),
      forge_made = true, forge_id = c.id, forge_goal = goal, forge_hand = fl.hand,

      is_secret = fl.secret == true or nil,
    }
    if type(c.rules) == "table" and #c.rules > 0 then
      def.forge_goal = nil
      def.description = FA.rule_line(c)
    end
    if type(c.text) == "table" and #c.text > 0 then def.description = table.concat(c.text, " ") end
    ACHIEVEMENT_DEFINITIONS[#ACHIEVEMENT_DEFINITIONS + 1] = def
    if def.forge_goal then
      FA.by_goal[goal] = FA.by_goal[goal] or {}
      table.insert(FA.by_goal[goal], def)
    end
  end
  local AM = rawget(_G, "AchievementManager")
  if AM and AM.initialized and AM.load_definitions then pcall(AM.load_definitions) end
end

function FA.bump(goal, value, hand)
  local AM = rawget(_G, "AchievementManager")
  local list = FA.by_goal and FA.by_goal[goal]
  if not (AM and list) then return end
  for _, def in ipairs(list) do
    if goal ~= "play_hand_type" or def.forge_hand == hand then
      if FA.PEAK[goal] then AM.update_progress(def.id, tonumber(value) or 0, false)
      else AM.update_progress(def.id, tonumber(value) or 1, true) end
    end
  end
end

function FA.earned(id)
  local AM = rawget(_G, "AchievementManager")
  return AM and AM.is_unlocked and AM.is_unlocked(FA.ach_id(id)) and true or false
end

local function wrap(name, make)
  Hooks.wrap("AchievementManager", name, make, {id = "forge_ach." .. name, allow_missing = false})
end

function FA.install()
  if FA.installed then return end
  FA.installed = true
  wrap("on_run_end", function(orig) return function(won, ...)
    local r = orig(won, ...)
    if won then pcall(FA.bump, "win_runs", 1) end
    return r
  end end)
  wrap("on_ante_progress", function(orig) return function(completed, reached, ...)
    local r = orig(completed, reached, ...)
    pcall(FA.bump, "reach_ante", tonumber(reached) or 0)
    return r
  end end)
  wrap("on_blind_complete", function(orig) return function(...)
    local r = orig(...)
    pcall(function()
      FA.bump("beat_blinds", 1)
      local b = G.GAME and G.GAME.blind
      if b and b.boss then FA.bump("beat_bosses", 1) end
    end)
    return r
  end end)
  wrap("on_hand_played", function(orig) return function(hand_data, ...)
    local r = orig(hand_data, ...)
    pcall(function()
      FA.bump("play_hands", 1)
      local name = type(hand_data) == "table" and hand_data.hand_name or (G.GAME and G.GAME.last_hand_played)
      if name and name ~= "" then FA.bump("play_hand_type", 1, name) end
      local chips = type(hand_data) == "table" and tonumber(hand_data.chips) or 0
      if chips > 0 then FA.bump("score_hand", chips) end
    end)
    return r
  end end)
  wrap("on_joker_added", function(orig) return function(...)
    local r = orig(...)
    pcall(function() FA.bump("own_jokers", G.jokers and #G.jokers.cards or 0) end)
    return r
  end end)
  wrap("on_joker_sold", function(orig) return function(...)
    local r = orig(...)
    pcall(FA.bump, "sell_jokers", 1)
    return r
  end end)
  wrap("on_consumable_used", function(orig) return function(...)
    local r = orig(...)
    pcall(FA.bump, "use_consumables", 1)
    return r
  end end)
  wrap("on_money_change", function(orig) return function(...)
    local r = orig(...)
    pcall(function() FA.bump("have_money", G.GAME and G.GAME.dollars or 0) end)
    return r
  end end)
  Hooks.wrap("G.FUNCS", "reroll_shop", function(orig) return function(...)
    local r = orig(...)
    pcall(FA.bump, "reroll_shop", 1)
    return r
  end end, {id = "forge_ach.reroll"})
  Hooks.wrap("G.FUNCS", "skip_blind", function(orig) return function(...)
    local r = orig(...)
    pcall(FA.bump, "skip_blinds", 1)
    return r
  end end, {id = "forge_ach.skip"})
end


FA.WHENS = {"hand_played", "discard", "blind_selected", "round_end", "boss_beaten", "blind_skipped", "shop_enter", "reroll", "ante_up",
  "money_earned", "money_spent", "joker_sold", "joker_added", "tag_added", "voucher_redeemed", "hand_leveled", "consumable_added", "run_won", "run_lost"}
FA.WHEN_TEXT = {
  en = {run_won = "When you win a run", run_lost = "When you lose a run"},
  fr = {run_won = "Quand vous gagnez une partie", run_lost = "Quand vous perdez une partie"},
  es = {run_won = "Cuando ganas una partida", run_lost = "Cuando pierdes una partida"},
}
FA.ONLY_TEXT = {
  en = {deck_is = "you play the {C:attention}%s{}", stake_min = "you play on {C:attention}%s{} or higher", own_joker = "you own {C:attention}%s{}", hand_score = "the hand scores %s {C:attention}%s{} chips"},
  fr = {deck_is = "vous jouez le {C:attention}%s{}", stake_min = "vous jouez en {C:attention}%s{} ou plus", own_joker = "vous avez {C:attention}%s{}", hand_score = "la main marque %s {C:attention}%s{} jetons"},
  es = {deck_is = "juegas con la {C:attention}%s{}", stake_min = "juegas en {C:attention}%s{} o más", own_joker = "tienes {C:attention}%s{}", hand_score = "la mano consigue %s {C:attention}%s{} fichas"},
}
FA.GIVE_TEXT = {en = "counts {C:attention}+%s{}", fr = "compte {C:attention}+%s{}", es = "cuenta {C:attention}+%s{}"}
FA.STAKES = {1, 2, 3, 4, 5, 6, 7, 8}

local function lang_of(lang)
  if lang == "es_ES" or lang == "es_419" or lang == "es" then return "es" end
  if lang == "fr" then return "fr" end
  return "en"
end

local function stake_name(n)
  local keys = {"stake_white", "stake_red", "stake_green", "stake_black", "stake_blue", "stake_purple", "stake_orange", "stake_gold"}
  local k = keys[tonumber(n) or 1]
  local name = k and localize and localize{type = "name_text", set = "Stake", key = k}
  if not name or name == "ERROR" then name = "Stake " .. tostring(n) end
  return name
end

local function back_name(key)
  local name = localize and localize{type = "name_text", set = "Back", key = key}
  if not name or name == "ERROR" then
    local c = G.P_CENTERS and G.P_CENTERS[key]
    name = c and c.name or tostring(key)
  end
  return name
end

function FA.rules()
  if FA.ruled then return end
  FA.ruled = true
  local R = require("functions/forge/forge_rules")
  local T = require("functions/forge/forge_text")
  R.HOST_OF.achievement = "run"
  R.KIND_WHEN.achievement = FA.WHENS
  for _, w in ipairs(FA.WHENS) do
    if not R.member(R.WHEN, w) then R.WHEN[#R.WHEN + 1] = w end
  end
  for l, t in pairs(FA.WHEN_TEXT) do
    if T.W and T.W[l] then for w, txt in pairs(t) do T.W[l][w] = T.W[l][w] or txt end end
  end
  if not R.member(R.GIVE, "ach_count") then R.GIVE[#R.GIVE + 1] = "ach_count" end
  R.HOST_GIVE.ach_count = {run = true}
  R.NUM.ach_count = {def = 1, lo = 1, hi = 1e6, step = 1, big = 10}
  R.DEFAULT_GIVE.ach_count = function() return {id = "ach_count", n = 1} end
  R.CLEAN_GIVE.ach_count = function(e) e.v = nil e.n = math.max(1, math.floor(tonumber(e.n) or 1)) end
  R.LABEL_GIVE.ach_count = "Counts toward the achievement"
  R.TEXT_GIVE.ach_count = function(g, s, lang) return string.format(FA.GIVE_TEXT[lang_of(lang)], T.fmt_n(tonumber(g.n) or 1)) end
  R.DOS.ach_count = function() end
  for _, id in ipairs({"deck_is", "stake_min", "own_joker", "hand_score"}) do
    if not R.member(R.ONLY, id) then R.ONLY[#R.ONLY + 1] = id end
  end
  R.LABEL_ONLY.deck_is = "Deck played"
  R.LABEL_ONLY.stake_min = "Stake played"
  R.LABEL_ONLY.own_joker = "Own a Joker"
  R.LABEL_ONLY.hand_score = "Hand score"
  R.NUM.hand_score = {def = 10000, lo = 1, hi = 1e15, step = 100, big = 1000}
  R.DEFAULT_ONLY.deck_is = function() return {id = "deck_is", v = "b_red"} end
  R.DEFAULT_ONLY.stake_min = function() return {id = "stake_min", v = 1} end
  R.DEFAULT_ONLY.own_joker = function() return {id = "own_joker", v = "j_joker"} end
  R.DEFAULT_ONLY.hand_score = function() return {id = "hand_score", op = "at_least", n = 10000} end
  R.CLEAN_ONLY.deck_is = function(c) if type(c.v) ~= "string" then c.v = "b_red" end c.op, c.n = nil, nil end
  R.CLEAN_ONLY.stake_min = function(c) c.v = math.max(1, math.min(8, math.floor(tonumber(c.v) or 1))) c.op, c.n = nil, nil end
  R.CLEAN_ONLY.own_joker = function(c) if type(c.v) ~= "string" then c.v = "j_joker" end c.op, c.n = nil, nil end
  R.CLEAN_ONLY.hand_score = function(c) c.v = nil c.op = c.op or "at_least" end
  R.FILTER_ONLY = R.FILTER_ONLY or {}
  R.CHECKS.deck_is = function(o)
    local b = G.GAME and G.GAME.selected_back and G.GAME.selected_back.effect and G.GAME.selected_back.effect.center
    return b ~= nil and b.key == o.v
  end
  R.CHECKS.stake_min = function(o) return (tonumber(G.GAME and G.GAME.stake) or 1) >= (tonumber(o.v) or 1) end
  R.CHECKS.own_joker = function(o)
    for _, j in ipairs(G.jokers and G.jokers.cards or {}) do
      if j.config and j.config.center and j.config.center.key == o.v then return true end
    end
    return false
  end
  R.CHECKS.hand_score = function(o, context)
    local sc = tonumber(context and context.forge_score) or 0
    return R.compare(o.op, sc, tonumber(o.n) or 0)
  end
  R.TEXT_ONLY.deck_is = function(o, s, lang) return string.format(FA.ONLY_TEXT[lang_of(lang)].deck_is, back_name(o.v)) end
  R.TEXT_ONLY.stake_min = function(o, s, lang) return string.format(FA.ONLY_TEXT[lang_of(lang)].stake_min, stake_name(o.v)) end
  R.TEXT_ONLY.own_joker = function(o, s, lang) return string.format(FA.ONLY_TEXT[lang_of(lang)].own_joker, R.card_label(o.v)) end
  R.TEXT_ONLY.hand_score = function(o, s, lang) return string.format(FA.ONLY_TEXT[lang_of(lang)].hand_score, s[o.op or "at_least"] or s.at_least, T.fmt_n(tonumber(o.n) or 0)) end
  R.VALUES_ONLY = R.VALUES_ONLY or {}
  R.VALUES_ONLY.deck_is = function()
    local out = {}
    for _, b in ipairs(G.P_CENTER_POOLS and G.P_CENTER_POOLS.Back or {}) do out[#out + 1] = {label = back_name(b.key), value = b.key} end
    return out
  end
  R.VALUES_ONLY.stake_min = function()
    local out = {}
    for _, n in ipairs(FA.STAKES) do out[#out + 1] = {label = stake_name(n), value = n} end
    return out
  end
  R.VALUES_ONLY.own_joker = function()
    local out = {}
    for _, v in ipairs(R.card_values("Joker")) do out[#out + 1] = {label = R.card_label(v), value = v} end
    return out
  end
  R.ONLY_WHEN = R.ONLY_WHEN or {}
  R.ONLY_WHEN.hand_score = {hand_played = true}
end

function FA.rule_items()
  local out = {}
  for _, c in ipairs(FA.items()) do
    if type(c.rules) == "table" and #c.rules > 0 then out[#out + 1] = c end
  end
  return out
end

function FA.count(c, n)
  local AM = rawget(_G, "AchievementManager")
  if not AM then return end
  local id = FA.ach_id(c.id)
  if AM.is_unlocked(id) then return end
  local fl = f(c)
  local need = math.max(1, math.floor(tonumber(fl.amount) or 1))
  local scope = fl.scope or "all"
  if scope == "all" then
    AM.update_progress(id, n, true)
    return
  end
  local g = G.GAME
  if not g then return end
  g.forge_ach = g.forge_ach or {}
  local key = c.id .. (scope == "round" and ("_r" .. tostring(g.round or 0)) or "")
  g.forge_ach[key] = (tonumber(g.forge_ach[key]) or 0) + n
  AM.update_progress(id, math.min(need, g.forge_ach[key]), false)
end

function FA.evaluate(when, ctx)
  if FA.busy then return end
  FA.busy = true
  pcall(function()
    local R = require("functions/forge/forge_rules")
    for _, c in ipairs(FA.rule_items()) do
      for _, r in ipairs(c.rules) do
        if r.when == when then
          local ok = true
          for _, o in ipairs(r.only or {}) do
            local hit = R.check(o, ctx or {}, nil, ctx and ctx.other_card, "forge_ach_" .. c.id)
            if o.neg then hit = not hit end
            if not hit then ok = false break end
          end
          if ok then
            local n = 0
            for _, g in ipairs(r.give or {}) do if g.id == "ach_count" then n = n + math.max(1, math.floor(tonumber(g.n) or 1)) end end
            if n == 0 then n = 1 end
            FA.count(c, n)
          end
        end
      end
    end
  end)
  FA.busy = false
end

function FA.listen()
  if FA.listening then return end
  FA.listening = true
  local Run = rawget(_G, "ForgeRun")
  if Run and Run.fire then
    local orig = Run.fire
    Run.fire = function(when, ctx, ...)
      local r = orig(when, ctx, ...)
      if when == "hand_played" then
        local c2 = ctx or (Run.ctx and Run.ctx()) or {}
        c2.forge_score = (tonumber(rawget(_G, "hand_chips")) or 0) * (tonumber(rawget(_G, "mult")) or 0)
        FA.evaluate(when, c2)
      else
        FA.evaluate(when, ctx or (Run.ctx and Run.ctx()))
      end
      return r
    end
  end
  local M = package.loaded["functions/forge/forge_moments"]
  if M and M.fire then
    local orig = M.fire
    M.fire = function(when, extra, ...)
      local r = orig(when, extra, ...)
      if (when == "money_earned" or when == "money_spent") and G.E_MANAGER then
        local ex = extra or {}
        G.E_MANAGER:add_event(Event({trigger = "after", delay = 0.1, blocking = false, func = function() FA.evaluate(when, ex) return true end}))
      else
        FA.evaluate(when, extra or {})
      end
      return r
    end
  end
  Hooks.wrap("AchievementManager", "on_run_end", function(orig) return function(won, ...)
    pcall(FA.evaluate, won and "run_won" or "run_lost", {})
    return orig(won, ...)
  end end, {id = "forge_ach.run_result"})
end

local function register_strings()
  if not mod_loc_register then return end
  local fr = {
    ["Achievement"] = "Succès", ["Achievements"] = "Succès", ["Goal"] = "Objectif", ["Amount"] = "Nombre", ["Tier"] = "Rang",
    ["Win runs"] = "Gagner des parties", ["Reach an ante"] = "Atteindre une mise", ["Beat blinds"] = "Battre des blindes", ["Beat Boss Blinds"] = "Battre des Blindes de Boss",
    ["Play hands"] = "Jouer des mains", ["Play a poker hand"] = "Jouer une main de poker", ["Score in one hand"] = "Marquer en une main", ["Own Jokers at once"] = "Avoir des Jokers en même temps",
    ["Sell Jokers"] = "Vendre des Jokers", ["Use consumables"] = "Utiliser des consommables", ["Have money"] = "Avoir de l'argent", ["Reroll the shop"] = "Relancer la boutique", ["Skip blinds"] = "Passer des blindes",
    ["Win %s runs"] = "Gagner %s parties", ["Reach ante %s"] = "Atteindre la mise %s", ["Beat %s blinds"] = "Battre %s blindes", ["Beat %s Boss Blinds"] = "Battre %s Blindes de Boss",
    ["Play %s hands"] = "Jouer %s mains", ["Play %s %s"] = "Jouer %s fois %s", ["Score %s chips in one hand"] = "Marquer %s jetons en une main", ["Own %s Jokers at once"] = "Avoir %s Jokers en même temps",
    ["Sell %s Jokers"] = "Vendre %s Jokers", ["Use %s consumables"] = "Utiliser %s consommables", ["Have $%s"] = "Avoir %s $", ["Reroll the shop %s times"] = "Relancer la boutique %s fois", ["Skip %s blinds"] = "Passer %s blindes",
    ["After one of your achievements"] = "Après un de vos succès", ["Add a rule in the Rules tab"] = "Ajoutez une règle dans l'onglet Règles", [" (%s times)"] = " (%s fois)", [" (%s times in one run)"] = " (%s fois en une partie)", [" (%s times in one round)"] = " (%s fois en une manche)", ["and"] = "et", ["not"] = "pas", ["Scope"] = "Portée", ["All runs"] = "Toutes les parties", ["In one run"] = "En une partie", ["In one round"] = "En une manche", ["Secret"] = "Secret", ["Deck played"] = "Jeu joué", ["Stake played"] = "Mise jouée", ["Own a Joker"] = "Avoir un Joker", ["Hand score"] = "Score de la main", ["Counts toward the achievement"] = "Compte pour le succès", ["Times needed"] = "Fois nécessaires", ["Make an Achievement in the Builder first"] = "Créez d'abord un succès dans le Builder", ["%s earned"] = "Succès obtenu : %s", ["Shows up after you earn {C:attention}%s{}"] = "Apparaît après avoir obtenu {C:attention}%s{}",
  }
  local es = {
    ["Achievement"] = "Logro", ["Achievements"] = "Logros", ["Goal"] = "Objetivo", ["Amount"] = "Cantidad", ["Tier"] = "Rango",
    ["Win runs"] = "Ganar partidas", ["Reach an ante"] = "Llegar a una apuesta inicial", ["Beat blinds"] = "Superar ciegas", ["Beat Boss Blinds"] = "Superar ciegas jefe",
    ["Play hands"] = "Jugar manos", ["Play a poker hand"] = "Jugar una mano de póker", ["Score in one hand"] = "Puntuar en una mano", ["Own Jokers at once"] = "Tener comodines a la vez",
    ["Sell Jokers"] = "Vender comodines", ["Use consumables"] = "Usar consumibles", ["Have money"] = "Tener dinero", ["Reroll the shop"] = "Renovar la tienda", ["Skip blinds"] = "Omitir ciegas",
    ["Win %s runs"] = "Gana %s partidas", ["Reach ante %s"] = "Llega a la apuesta inicial %s", ["Beat %s blinds"] = "Supera %s ciegas", ["Beat %s Boss Blinds"] = "Supera %s ciegas jefe",
    ["Play %s hands"] = "Juega %s manos", ["Play %s %s"] = "Juega %s veces %s", ["Score %s chips in one hand"] = "Consigue %s fichas en una mano", ["Own %s Jokers at once"] = "Ten %s comodines a la vez",
    ["Sell %s Jokers"] = "Vende %s comodines", ["Use %s consumables"] = "Usa %s consumibles", ["Have $%s"] = "Ten %s $", ["Reroll the shop %s times"] = "Renueva la tienda %s veces", ["Skip %s blinds"] = "Omite %s ciegas",
    ["After one of your achievements"] = "Tras uno de tus logros", ["Add a rule in the Rules tab"] = "Añade una regla en la pestaña Reglas", [" (%s times)"] = " (%s veces)", [" (%s times in one run)"] = " (%s veces en una partida)", [" (%s times in one round)"] = " (%s veces en una ronda)", ["and"] = "y", ["not"] = "no", ["Scope"] = "Alcance", ["All runs"] = "Todas las partidas", ["In one run"] = "En una partida", ["In one round"] = "En una ronda", ["Secret"] = "Secreto", ["Deck played"] = "Baraja jugada", ["Stake played"] = "Pozo jugado", ["Own a Joker"] = "Tener un comodín", ["Hand score"] = "Puntuación de la mano", ["Counts toward the achievement"] = "Cuenta para el logro", ["Times needed"] = "Veces necesarias", ["Make an Achievement in the Builder first"] = "Crea primero un logro en el Builder", ["%s earned"] = "Logro obtenido: %s", ["Shows up after you earn {C:attention}%s{}"] = "Sale tras obtener {C:attention}%s{}",
  }
  mod_loc_register{fr = fr, es = es}
end
register_strings()

return FA
