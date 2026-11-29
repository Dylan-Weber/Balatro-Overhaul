local FM = {}
local Hooks = require("overhaul.hooks")

FM.TRACKS = {"music1", "music4", "music2", "music3", "music5"}
FM.TRACK_LABEL = {music1 = "Main theme", music2 = "Arcana pack theme", music3 = "Celestial pack theme", music4 = "Shop theme", music5 = "Boss theme"}

local function songs()
  local J = rawget(G, "JUKEBOX_STATE")
  return J and J.songs or {}
end

function FM.values()
  local out = {}
  for _, t in ipairs(FM.TRACKS) do out[#out + 1] = t end
  for _, s in ipairs(songs()) do
    if s.id and not s.broken then out[#out + 1] = "song:" .. s.id end
  end
  return out
end

function FM.label(v)
  if v == nil or v == "none" then return mod_loc("Game music as usual") end
  if FM.TRACK_LABEL[v] then return mod_loc(FM.TRACK_LABEL[v]) end
  local id = type(v) == "string" and v:match("^song:(.+)$")
  if id then
    for _, s in ipairs(songs()) do if s.id == id then return s.name end end
    return mod_loc("Missing song")
  end
  return tostring(v)
end

function FM.wanted()
  if not (G and G.GAME and G.STAGE == G.STAGES.RUN) then return nil end
  local Run = rawget(_G, "ForgeRun")
  if not (Run and Run.sources) then return nil end
  local ok, list = pcall(Run.sources)
  if not ok then return nil end
  local best, rank = nil, 0
  for _, s in ipairs(list or {}) do
    local f = type(s.c.fields) == "table" and s.c.fields or {}
    local m = f.music
    if m and m ~= "none" then
      local r = s.blind and 3 or (s.c.kind == "challenge" and 2) or (s.deck and 1) or 0
      if r > rank then best, rank = m, r end
    end
  end
  return best
end

local function stop_song()
  if FM.src then pcall(function() FM.src:stop() FM.src:release() end) end
  FM.src, FM.src_id = nil, nil
  if FM.owns_mg then G.MG_MUSIC = nil FM.owns_mg = nil end
end

local function vol()
  local S = G.SETTINGS and G.SETTINGS.SOUND or {}
  return (S.volume or 100) / 100 * (S.music_volume or 100) / 100
end

function FM.tick()
  local want = FM.wanted()
  if G.JUKEBOX_ACTIVE then want = nil end
  local track = want and FM.TRACK_LABEL[want] and want
  if track then
    if G.video_soundtrack ~= track then G.video_soundtrack = track FM.owns_track = true end
  elseif FM.owns_track then
    G.video_soundtrack = nil
    FM.owns_track = nil
  end
  local sid = want and type(want) == "string" and want:match("^song:(.+)$")
  if sid then
    if FM.src_id ~= sid then
      stop_song()
      for _, s in ipairs(songs()) do
        if s.id == sid and not s.broken then
          local ok, src = pcall(love.audio.newSource, s.path, "stream")
          if ok and src then
            src:setLooping(true)
            src:setVolume(vol())
            love.audio.play(src)
            FM.src, FM.src_id = src, sid
          end
          break
        end
      end
    end
    if FM.src then
      pcall(function() FM.src:setVolume(vol()) end)
      if not G.MG_MUSIC then G.MG_MUSIC = true FM.owns_mg = true end
    end
  elseif FM.src then
    stop_song()
  end
end

function FM.install()
  if FM.installed then return end
  FM.installed = true
  Hooks.wrap(love, "update", function(orig) return function(...)
    local r = orig(...)
    pcall(FM.tick)
    return r
  end end, {id = "forge_music.update"})
end

local function register_strings()
  if not mod_loc_register then return end
  mod_loc_register{
    fr = {["Music"] = "Musique", ["Game music as usual"] = "Musique du jeu habituelle", ["Main theme"] = "Thème principal", ["Arcana pack theme"] = "Thème des paquets d'arcanes",
      ["Celestial pack theme"] = "Thème des paquets célestes", ["Shop theme"] = "Thème de la boutique", ["Boss theme"] = "Thème du boss", ["Missing song"] = "Musique introuvable"},
    es = {["Music"] = "Música", ["Game music as usual"] = "Música del juego de siempre", ["Main theme"] = "Tema principal", ["Arcana pack theme"] = "Tema de los paquetes arcanos",
      ["Celestial pack theme"] = "Tema de los paquetes celestiales", ["Shop theme"] = "Tema de la tienda", ["Boss theme"] = "Tema del jefe", ["Missing song"] = "Canción no encontrada"},
  }
end
register_strings()

return FM
