local Hooks = require("overhaul.hooks")
local CG = {}

CG.TEXT = {
    en = "Gameset",
    fr = "Style",
    es_ES = "Conjunto",
    es_419 = "Conjunto",
}

local function label()
    local lang = G.SETTINGS and G.SETTINGS.language or "en-us"
    return CG.TEXT[lang] or CG.TEXT[lang:sub(1, 2)] or CG.TEXT.en
end

local function ongoing()
    local C = rawget(_G, "Cryptid")
    if C and type(C.has_ongoing_run) == "function" then
        local ok, r = pcall(C.has_ongoing_run)
        return ok and r
    end
    return G.STAGE == G.STAGES.RUN
end

CG.SETS = {"modest", "mainline", "madness"}

local function current()
    local p = G.PROFILES and G.PROFILES[G.SETTINGS.profile]
    return p and p.cry_gameset or "mainline"
end

local function add_button(t)
    if type(t) ~= "table" or type(t.nodes) ~= "table" then return end
    local busy = ongoing()
    local cur = current()
    local row = {}
    for _, k in ipairs(CG.SETS) do
        local on = k == cur
        local name = localize("cry_gameset_" .. k)
        if name == "ERROR" then name = k end
        row[#row + 1] = UIBox_button({
            colour = (busy and not on) and G.C.UI.BACKGROUND_INACTIVE or (on and G.C.GREEN or G.C.BLUE),
            button = (busy or on) and "nil" or ("bo_cry_gameset_" .. k),
            label = {name},
            minw = 1.6,
            col = true,
        })
    end
    local block = {n = G.UIT.R, config = {align = "cm", padding = 0.05}, nodes = {
        {n = G.UIT.R, config = {align = "cm"}, nodes = {{n = G.UIT.T, config = {text = label(), scale = 0.35, colour = G.C.UI.TEXT_LIGHT}}}},
        {n = G.UIT.R, config = {align = "cm", padding = 0.1}, nodes = row},
    }}
    local at = #t.nodes + 1
    for i, n in ipairs(t.nodes) do
        local c = n and n.nodes and n.nodes[1] and n.nodes[1].config
        if type(c) == "table" and c.button == "reset_gameset_config" then at = i + 1 end
        if type(n) == "table" and n.config and n.config.button == "reset_gameset_config" then at = i + 1 end
    end
    table.insert(t.nodes, at, block)
end

local function has_reset(n, d)
    if type(n) ~= "table" or d > 6 then return false end
    if n.config and n.config.button == "reset_gameset_config" then return true end
    for _, c in ipairs(n.nodes or {}) do
        if has_reset(c, d + 1) then return true end
    end
    return false
end

Hooks.wrap("SMODS.Mods.Cryptid", "config_tab", function(orig) return function(...)
    local t = orig(...)
    if has_reset(t, 0) then pcall(add_button, t) end
    return t
end end, {id = "cryptid.gameset_switch"})

function CG.set(k)
    if ongoing() then return end
    local p = G.PROFILES and G.PROFILES[G.SETTINGS.profile]
    if not p or p.cry_gameset == k then return end
    p.cry_gameset = k
    p.cry_intro_complete = true
    local C = rawget(_G, "Cryptid")
    if C and type(C.update_obj_registry) == "function" then pcall(C.update_obj_registry) end
    G:save_progress()
    local M = rawget(_G, "SMODS") and SMODS.Mods and SMODS.Mods.Cryptid
    if M and G.OVERLAY_MENU and type(M.config_tab) == "function" then
        local open = G.FUNCS["openModUI_" .. (M.id or "Cryptid")]
        if open then pcall(open, {config = {}}) end
    end
end

for _, k in ipairs(CG.SETS) do
    G.FUNCS["bo_cry_gameset_" .. k] = function() CG.set(k) end
end

return CG
