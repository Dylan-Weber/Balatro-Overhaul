local Store = JokerForge.store
local K = ForgeKinds
FAC = {}
function FAC.setup()
  Store.ensure_dirs()
  Store.items_list = {}
  Store.put_item({id = "ach1", kind = "achievement", name = "Pair Master", mode = "advanced", fields = {amount = 3, scope = "all", tier = "Epic"}, rules = {{when = "hand_played", only = {{id = "hand", v = "Pair", mode = "is"}}, give = {{id = "ach_count", n = 1}}}}})
  Store.put_item({id = "ach2", kind = "achievement", name = "Rich", mode = "advanced", fields = {amount = 1, scope = "all", tier = "Rare"}, rules = {{when = "money_earned", only = {{id = "money", op = "at_least", n = 20}}, give = {{id = "ach_count", n = 1}}}}})
  Store.put_item({id = "aj1", kind = "joker", name = "Reward Joker", mode = "advanced", requires = "ach:ach1", fields = {rarity = 1, cost = 4}, rules = {{when = "hand_played", only = {}, give = {{id = "mult", n = 10}}}}})
  K.register_all()
end
function FAC.state(tag)
  local FA = require("functions/forge/forge_achievements")
  local AM = AchievementManager
  local d1 = AM.get_achievement("forge_ach_ach1")
  HLOG("ac", tag, "def", tostring(d1 and d1.description), "cat", tostring(d1 and d1.category), "p1", tostring(AM.get_progress("forge_ach_ach1")), "u1", tostring(AM.is_unlocked("forge_ach_ach1")), "p2", tostring(AM.get_progress("forge_ach_ach2")), "u2", tostring(AM.is_unlocked("forge_ach_ach2")), "gate", tostring(require("functions/forge/forge_gates").now("ach:ach1")))
end
