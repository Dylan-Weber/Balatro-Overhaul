PHONE_TEXT = PHONE_TEXT or {}
local P = PHONE_TEXT

P.FLOOR = 0.028
P.POPUP_FLOOR = 0.034
P.MAX_K = 1.4
P.POPUP_MAX_K = 1.7

function P.on()
  return UIK and UIK.touch and UIK.touch() or false
end

function P.unit()
  local f = G.LANG and G.LANG.font
  if not (f and f.FONT and G.TILESCALE) then return nil end
  return f.FONT:getHeight() * f.FONTSCALE * (f.TEXT_HEIGHT_SCALE or 1) * G.TILESCALE / (G.MENU_ZOOM or 1)
end

function P.floor_px(f)
  local w, h = love.graphics.getDimensions()
  return math.min(w, h) * (f or P.FLOOR)
end

local function plain(str)
  return (tostring(str):gsub('{[^}]*}', ''))
end

local function width(str, scale)
  local f = G.LANG and G.LANG.font
  if not (f and f.FONT and G.TILESIZE) then return 0 end
  return f.FONT:getWidth(plain(str)) * (f.squish or 1) * scale * (f.FONTSCALE or 0.1) / G.TILESIZE
end

function P.wrap(str, scale, w, max)
  local lines, cur, open = {}, '', nil
  for word in tostring(str):gmatch('%S+') do
    local try = cur == '' and word or (cur .. ' ' .. word)
    if cur ~= '' and width(try, scale) > w then
      lines[#lines + 1] = open and (cur .. '{}') or cur
      cur = open and (open .. word) or word
    else
      cur = try
    end
    for tag in word:gmatch('{[^}]*}') do open = tag ~= '{}' and tag or nil end
  end
  if cur ~= '' then lines[#lines + 1] = cur end
  if max and #lines > max then return nil end
  return lines
end

function P.rewrap(lines, scale, w, max)
  if type(lines) ~= 'table' or #lines == 0 then return lines end
  local k = P.k(scale)
  if k <= 1.001 then return lines end
  local parts = {}
  for _, l in ipairs(lines) do parts[#parts + 1] = tostring(l) end
  max = math.max(#lines, max or #lines)
  local str = table.concat(parts, ' ')
  while k > 1.001 do
    local out = P.wrap(str, scale * k, w, max)
    if out and #out > 0 then return out end
    k = k - 0.05
  end
  return lines
end

function P.k(scale, unit, floor, cap)
  unit = unit or P.unit()
  if not (unit and type(scale) == 'number' and scale > 0) then return 1 end
  local px = scale * unit
  floor = floor or P.floor_px()
  if px >= floor then return 1 end
  return math.min(cap or P.MAX_K, floor / px)
end

function P.idle_zoom()
  if PORTRAIT and PORTRAIT.on() and PORTRAIT.idle_zoom and ui_size_fit then
    local w, h = love.graphics.getDimensions()
    return PORTRAIT.idle_zoom(w, h, ui_size_fit(w, h)) or 1
  end
  return 1
end

function P.menu_k(scale, cap)
  if not (P.on() and P.unit()) then return 1 end
  return P.k(scale, P.unit() * P.idle_zoom(), nil, cap or P.MAX_K)
end

local function is_dyna(o)
  return type(o) == 'table' and type(o.is) == 'function' and DynaText and o:is(DynaText)
end

function P.boost(n, unit, floor, cap, d)
  d = d or 0
  if type(n) ~= 'table' or d > 40 then return end
  local c = n.config
  if type(c) == 'table' and not c.pt_k then
    if n.n == G.UIT.T and type(c.scale) == 'number' then
      local k = P.k(c.scale, unit, floor, cap)
      c.pt_k = k
      if k > 1.001 then c.scale = c.scale * k end
    elseif n.n == G.UIT.O and is_dyna(c.object) then
      local o = c.object
      local k = P.k(o.scale, unit, floor, cap)
      c.pt_k = k
      if k > 1.001 then
        o.scale = o.scale * k
        if o.config.maxw then o.config.maxw = o.config.maxw * k end
        o.text_offset = {x = o.font.TEXT_OFFSET.x * o.scale + (o.config.x_offset or 0), y = o.font.TEXT_OFFSET.y * o.scale + (o.config.y_offset or 0)}
        local pin = o.config.pop_in
        o:update_text(true)
        local cap = o.config.pt_cap
        if cap and o.config.W > cap and o.config.W > 0 then
          o.scale = o.scale * (cap / o.config.W)
          o.text_offset = {x = o.font.TEXT_OFFSET.x * o.scale + (o.config.x_offset or 0), y = o.font.TEXT_OFFSET.y * o.scale + (o.config.y_offset or 0)}
          o:update_text(true)
        end
        if pin then o:pop_in(pin) end
      end
    end
  end
  for i = 1, table.maxn(n.nodes or {}) do P.boost(n.nodes[i], unit, floor, cap, d + 1) end
end

function P.wanted(args)
  if not P.on() or P.skip then return false end
  local cfg = args and args.config
  if P.popup or (cfg and cfg.instance_type == 'POPUP') then return true end
  return G.STAGE == G.STAGES.RUN and not G.OVERLAY_MENU
end

if UIBox and not P.hooked then
  P.hooked = true
  local raw_init = UIBox.init
  function UIBox:init(args, ...)
    if args and type(args.definition) == 'table' and P.wanted(args) then
      local pop = P.popup or (args.config and args.config.instance_type == 'POPUP')
      local ok, err = pcall(P.boost, args.definition, P.unit(), P.floor_px(pop and P.POPUP_FLOOR or nil), pop and P.POPUP_MAX_K or nil)
      if not ok then print('[PHONE_TEXT] ' .. tostring(err)) end
    end
    return raw_init(self, args, ...)
  end
  local raw_pop = G.UIDEF and G.UIDEF.card_h_popup
  if raw_pop then
    G.UIDEF.card_h_popup = function(...)
      local was = P.popup
      P.popup = P.on()
      local ok, r = pcall(raw_pop, ...)
      P.popup = was
      if not ok then error(r, 0) end
      return r
    end
  end
  local raw_overlay = G.FUNCS and G.FUNCS.overlay_menu
  if raw_overlay then
    G.FUNCS.overlay_menu = function(...)
      local was = P.skip
      P.skip = true
      local ok, r = pcall(raw_overlay, ...)
      P.skip = was
      if not ok then error(r, 0) end
      return r
    end
  end
end

P.OVERLAY_FLOOR = 0.031

function P.wrap_def(tbl, key, floor, cap)
  local raw = tbl and tbl[key]
  if type(raw) ~= 'function' then return end
  tbl[key] = function(...)
    local def = raw(...)
    if type(def) == 'table' and P.on() then
      local ok, err = pcall(P.boost, def, P.unit(), P.floor_px(floor), cap)
      if not ok then print('[PHONE_TEXT] ' .. tostring(err)) end
    end
    return def
  end
end

P.HUD_EXTRA = 0.3

function P.hud_blind_fit(def)
  local label = localize('ph_blind_score_at_least')
  local extra = P.HUD_EXTRA * (def.config and tonumber(def.config.hud_scale) or 1)
  local hit
  local function walk(n, parent, gp, d)
    if type(n) ~= 'table' or d > 40 then return end
    local c = n.config
    if n.n == G.UIT.T and c and c.text == label and parent and gp then hit = {parent, gp} end
    if c and c.func == 'HUD_blind_reward' and c.maxw then c.maxw = c.maxw + extra end
    for i = 1, table.maxn(n.nodes or {}) do walk(n.nodes[i], n, parent, d + 1) end
  end
  walk(def, nil, nil, 0)
  if not hit then return false end
  if hit[1].config.maxw then hit[1].config.maxw = hit[1].config.maxw + extra end
  if hit[2].config.minw then hit[2].config.minw = hit[2].config.minw + extra end
  return true
end

if UIBox and not P.eval_hooked then
  P.eval_hooked = true
  local raw_add = UIBox.add_child
  function UIBox:add_child(node, parent, ...)
    local id = type(node) == 'table' and node.config and node.config.id
    if self == G.round_eval and type(node) == 'table' and node.n ~= G.UIT.T and not (type(id) == 'string' and id:find('^dollar_row')) and P.on() and P.unit() then
      pcall(P.boost, node, P.unit(), P.floor_px())
    end
    return raw_add(self, node, parent, ...)
  end
end

if not P.hud_wrapped and create_UIBox_HUD_blind then
  P.hud_wrapped = true
  local raw_hud = create_UIBox_HUD_blind
  create_UIBox_HUD_blind = function(...)
    local def = raw_hud(...)
    if type(def) == 'table' and P.on() then
      local ok, hit = pcall(P.hud_blind_fit, def)
      local b = G.GAME and G.GAME.blind
      if ok and hit and b and b.T then b:change_dim(b.T.w * 0.8, b.T.h * 0.8) end
    end
    return def
  end
end

if not P.defs_wrapped then
  P.defs_wrapped = true
  P.wrap_def(_G, 'create_UIBox_game_over', P.OVERLAY_FLOOR)
  P.wrap_def(_G, 'create_UIBox_win', P.OVERLAY_FLOOR)
  P.wrap_def(G.UIDEF, 'speech_bubble', P.POPUP_FLOOR, P.POPUP_MAX_K)
end

P.BLIND_K = 1.08

function P.blind_k()
  if not P.on() then return 1 end
  local PT = rawget(_G, 'PORTRAIT')
  if PT and PT.on and PT.on() then return 1 end
  local w, h = love.graphics.getDimensions()
  local a = w / math.max(1, h)
  if a >= 2.1 then return P.BLIND_K end
  if a >= 1.9 then return 1.1 end
  return 1
end

function P.cap_dyna(n, k, d)
  if type(n) ~= 'table' or d > 30 then return end
  local o = n.n == G.UIT.O and n.config and n.config.object
  if is_dyna(o) and type(o.config.maxw) == 'number' and not o.config.pt_cap then
    o.config.pt_cap = o.config.maxw * math.max(1, k or 1)
  end
  for i = 1, table.maxn(n.nodes or {}) do P.cap_dyna(n.nodes[i], k, d + 1) end
end

local function widen(n, k, d)
  if type(n) ~= 'table' or d > 30 then return end
  local c = n.config
  if type(c) == 'table' then
    if type(c.minw) == 'number' and c.minw >= 1.8 then c.minw = c.minw * k end
    if type(c.maxw) == 'number' and c.maxw >= 1.8 then c.maxw = c.maxw * k end
  end
  for i = 1, table.maxn(n.nodes or {}) do widen(n.nodes[i], k, d + 1) end
end

function P.blind_lines()
  local PT = rawget(_G, 'PORTRAIT')
  if PT and PT.on and PT.on() then return 4 end
  return 3
end

local function var_text(v)
  if v == nil then return '0000' end
  local ok, r = pcall(format_ui_value, v)
  return ok and tostring(r) or tostring(v)
end

local function parsed_words(lines, vars)
  local words, cur = {}, nil
  local function flush()
    if cur then words[#words + 1] = cur end
    cur = nil
  end
  local function add(control, item, txt)
    cur = cur or {segs = {}, text = ''}
    local last = cur.segs[#cur.segs]
    if not (last and last.control == control) then
      last = {control = control, strings = {}}
      cur.segs[#cur.segs + 1] = last
    end
    last.strings[#last.strings + 1] = item
    cur.text = cur.text .. txt
  end
  for _, line in ipairs(lines) do
    if type(line) ~= 'table' then return nil end
    flush()
    for _, part in ipairs(line) do
      if type(part) ~= 'table' or type(part.strings) ~= 'table' or type(part.control) ~= 'table' or part.control.element then return nil end
      for _, sub in ipairs(part.strings) do
        if type(sub) == 'table' then
          add(part.control, sub, var_text(vars and vars[tonumber(sub[1])]))
        elseif type(sub) == 'string' then
          for piece, gap in sub:gmatch('([^%s]*)(%s*)') do
            if piece ~= '' then add(part.control, piece, piece) end
            if gap ~= '' then flush() end
          end
        else
          return nil
        end
      end
    end
  end
  flush()
  return words
end

local function parsed_wrap(words, scale, w, max)
  local space = width(' ', scale)
  local out, line, lw = {}, nil, 0
  local function close()
    if line then out[#out + 1] = line end
    line, lw = nil, 0
  end
  for _, wd in ipairs(words) do
    local ww = width(wd.text, scale)
    if line and lw + space + ww > w then close() end
    if line then
      local lp = line[#line]
      lp.strings[#lp.strings + 1] = ' '
      lw = lw + space
    end
    line = line or {}
    for _, seg in ipairs(wd.segs) do
      local lp = line[#line]
      if not (lp and lp.control == seg.control) then
        lp = {control = seg.control, strings = {}}
        line[#line + 1] = lp
      end
      for _, it in ipairs(seg.strings) do lp.strings[#lp.strings + 1] = it end
    end
    lw = lw + ww
  end
  close()
  if max and #out > max then return nil end
  return out
end

function P.rewrap_parsed(lines, scale, w, max, vars)
  if type(lines) ~= 'table' or #lines == 0 then return lines end
  local k = P.k(scale)
  if k <= 1.001 then return lines end
  local words = parsed_words(lines, vars)
  if not words or #words == 0 then return lines end
  max = math.max(#lines, max or #lines)
  while k > 1.001 do
    local out = parsed_wrap(words, scale * k, w, max)
    if out and #out > 0 then return out end
    k = k - 0.05
  end
  return lines
end

local function blind_vars(blind)
  local c = blind and blind.config
  if type(c) ~= 'table' then return nil end
  if c.name == 'The Ox' and G.GAME and G.GAME.current_round then
    return {localize(G.GAME.current_round.most_played_poker_hand, 'poker_hands')}
  end
  if type(c.loc_vars) == 'function' then
    local ok, res = pcall(c.loc_vars, c)
    if ok and type(res) == 'table' then return res.vars end
  end
  return c.vars
end

function P.blind_text(lines, run_info, blind)
  local max = not run_info and P.blind_lines() or nil
  local w = 2.8 * P.blind_k()
  if type(lines) == 'table' and type(lines[1]) == 'table' then
    return P.rewrap_parsed(lines, 0.32, w, max, blind_vars(blind))
  end
  local out = P.rewrap(lines, 0.32, w, max)
  local lead = type(lines) == 'table' and type(lines[1]) == 'string' and lines[1]:match('^%s+')
  if lead and type(out) == 'table' and type(out[1]) == 'string' and out ~= lines and not out[1]:find('^%s') then out[1] = lead .. out[1] end
  if type(out) ~= 'table' or #out <= 2 then return out end
  local tail = {}
  for i = 3, #out do tail[#tail + 1] = out[i] end
  P.blind_tail = {anchor = out[2], lines = tail}
  return {out[1], out[2]}
end

local function copy(t)
  local c = {}
  for k, v in pairs(t) do c[k] = v end
  return c
end

local function add_tail(n, tail, d)
  if type(n) ~= 'table' or type(n.nodes) ~= 'table' or d > 30 then return false end
  for i = 1, table.maxn(n.nodes) do
    local row = n.nodes[i]
    local tn = type(row) == 'table' and type(row.nodes) == 'table' and #row.nodes == 1 and row.nodes[1]
    if type(tn) == 'table' and tn.n == G.UIT.T and tn.config and tn.config.text == tail.anchor then
      for j = #tail.lines, 1, -1 do
        local tc = copy(tn.config)
        tc.text = tail.lines[j]
        table.insert(n.nodes, i + 1, {n = row.n, config = copy(row.config), nodes = {{n = G.UIT.T, config = tc}}})
      end
      return true
    end
    if add_tail(row, tail, d + 1) then return true end
  end
  return false
end

function P.mark_prefix(n, d)
  if type(n) ~= 'table' or d > 40 then return end
  local c = n.config
  if n.n == G.UIT.T and type(c) == 'table' and c.func == 'HUD_blind_debuff_prefix' and not c.pt_k and type(c.scale) == 'number' and c.scale > 0.321 then
    c.pt_k = c.scale / 0.32
  end
  for i = 1, table.maxn(n.nodes or {}) do P.mark_prefix(n.nodes[i], d + 1) end
end

if not P.blind_wrapped and rawget(_G, 'create_UIBox_blind_choice') then
  P.blind_wrapped = true
  local raw_bc = create_UIBox_blind_choice
  function create_UIBox_blind_choice(kind, run_info, ...)
    P.blind_tail = nil
    local t = raw_bc(kind, run_info, ...)
    local tail = P.blind_tail
    P.blind_tail = nil
    if tail and type(t) == 'table' then pcall(add_tail, t, tail, 0) end
    if type(t) == 'table' then pcall(P.mark_prefix, t, 0) end
    local k = P.blind_k()
    if k > 1 and not run_info and type(t) == 'table' then pcall(widen, t, k, 0) end
    if type(t) == 'table' then pcall(P.cap_dyna, t, k, 0) end
    return t
  end
end

if not P.prefix_wrapped and G.FUNCS and type(G.FUNCS.HUD_blind_debuff_prefix) == 'function' then
  P.prefix_wrapped = true
  local raw_prefix = G.FUNCS.HUD_blind_debuff_prefix
  G.FUNCS.HUD_blind_debuff_prefix = function(e, ...)
    local r = raw_prefix(e, ...)
    local c = e and e.config
    if c and c.pt_k and c.pt_k > 1.001 and type(c.scale) == 'number' and c.scale > 0 and c.scale < 0.32 * c.pt_k - 0.001 then
      c.scale = c.scale * c.pt_k
    end
    return r
  end
end
