local Store = JokerForge.store
local K = ForgeKinds
FMU = {}
function FMU.setup(music)
  Store.ensure_dirs()
  Store.items_list = {}
  Store.put_item({id = "md1", kind = "deck", name = "Shop Deck", mode = "advanced", fields = {music = music}, effects = {}})
  K.register_all()
end
function FMU.state(tag)
  local FM = require("functions/forge/forge_music")
  local J = G.JUKEBOX_STATE
  HLOG("mu", tag, "want", tostring(FM.wanted()), "video", tostring(G.video_soundtrack), "src", tostring(FM.src ~= nil), "mg", tostring(G.MG_MUSIC), "songs", J and #J.songs or -1, "first", J and J.songs[1] and J.songs[1].id or "-")
end
