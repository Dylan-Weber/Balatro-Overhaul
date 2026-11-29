-- Cash Out total when a mod adds a line after the Cash Out row.
-- Runs the real patch engine (modloader/lovely.lua) on functions/state_events.lua with the
-- Overhaul late patches and a test mod that carries Amulet's patch: put
-- "Talisman.dollars = dollars" right after add_round_eval_row({name = 'bottom', ...}).
-- Amulet's "Disable Scoring Animations" then shows Cash Out: $<Talisman.dollars>.
-- Bug this guards: the late patch auto.state_events.058 added G.FUNCS.skip_vanilla_tutorial
-- straight after the Cash Out row, so Amulet's line landed inside skip_vanilla_tutorial,
-- evaluate_round never set Talisman.dollars and the button read "Cash Out: $nil".
local base = (arg and arg[0] and arg[0]:match("^(.*)/tools/ui_tests/") or ".")
local assets_dir = base .. "/assets"
package.path = assets_dir .. "/?.lua;" .. assets_dir .. "/?/init.lua;" .. package.path

local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end

local function shell_succeeded(result) return result == true or result == 0 end
local test_mods_dir = os.tmpname()
os.remove(test_mods_dir)
local test_mod_dir = test_mods_dir .. "/AmuletCashOutLine"
os.execute('mkdir -p "' .. test_mod_dir .. '"')
local test_mod_patch = io.open(test_mod_dir .. "/lovely.toml", "w")
test_mod_patch:write([=[
[manifest]
version = "1.0.0"
priority = 0

[[patches]]
[patches.pattern]
target = "functions/state_events.lua"
pattern = "add_round_eval_row({name = 'bottom', dollars = dollars})"
position = "after"
payload = "Talisman.dollars = dollars"
match_indent = true
]=])
test_mod_patch:close()

-- love.filesystem over assets/, with mods/ pointing at the test mod folder.
local function real_path(path)
  if path == "mods" then return test_mods_dir end
  if path:sub(1, 5) == "mods/" then return test_mods_dir .. "/" .. path:sub(6) end
  return assets_dir .. "/" .. path
end
local function is_directory(path) return shell_succeeded(os.execute('test -d "' .. path .. '"')) end
love = {filesystem = {}}
function love.filesystem.read(path)
  local handle = io.open(real_path(path), "rb")
  if not handle then return nil end
  local contents = handle:read("*a")
  handle:close()
  return contents
end
function love.filesystem.getInfo(path, kind)
  local resolved = real_path(path)
  if is_directory(resolved) then return (kind == nil or kind == "directory") and {type = "directory"} or nil end
  local handle = io.open(resolved, "rb")
  if handle then handle:close(); return (kind == nil or kind == "file") and {type = "file"} or nil end
  return nil
end
function love.filesystem.getDirectoryItems(path)
  local items = {}
  local listing = io.popen('ls -A "' .. real_path(path) .. '" 2>/dev/null')
  for line in listing:lines() do items[#items + 1] = line end
  listing:close()
  return items
end
function love.filesystem.getSaveDirectory() return test_mods_dir end
function love.filesystem.write() return true end
function love.filesystem.append() return true end
function love.filesystem.createDirectory() return true end
function love.filesystem.remove() return true end

local Engine = require("modloader.lovely")
local late_patch_files = {}
for _, file_name in ipairs(love.filesystem.getDirectoryItems("overhaul/late")) do
  if file_name:sub(-5) == ".toml" then late_patch_files[#late_patch_files + 1] = "overhaul/late/" .. file_name end
end
table.sort(late_patch_files)
local engine_warnings = {}
Engine.on_warn = function(message) engine_warnings[#engine_warnings + 1] = message end
Engine.load("mods", {enabled = {AmuletCashOutLine = true}, late = late_patch_files})
local patched_source = Engine.apply_patches("functions/state_events.lua", love.filesystem.read("functions/state_events.lua"))
os.execute('rm -rf "' .. test_mods_dir .. '"')

for _, message in ipairs(engine_warnings) do
  ok(not message:find("state_events", 1, true), "patch warning on state_events.lua: " .. message)
end
ok(patched_source:find("Talisman.dollars = dollars", 1, true) ~= nil, "test mod line was applied")

local function function_body(source, header)
  local start = source:find("\n" .. header, 1, true)
  if not start then return nil end
  local finish = source:find("\nG%.FUNCS%.[%w_]+ = function", start + 1) or #source
  return source:sub(start, finish)
end
local evaluate_round_body = function_body(patched_source, "G.FUNCS.evaluate_round = function()")
local skip_tutorial_body = function_body(patched_source, "G.FUNCS.skip_vanilla_tutorial = function(e)")
ok(evaluate_round_body and evaluate_round_body:find("Talisman.dollars = dollars", 1, true), "mod line sits in evaluate_round")
ok(skip_tutorial_body and not skip_tutorial_body:find("Talisman.dollars", 1, true), "mod line is not in skip_vanilla_tutorial")

-- Run the patched evaluate_round with a small game state and check the total it hands on.
local chunk, compile_error = loadstring(patched_source, "@functions/state_events.lua")
ok(chunk ~= nil, "patched state_events.lua compiles: " .. tostring(compile_error))
if chunk then
  local function ignore() end
  local cash_out_rows = {}
  G = setmetatable({FUNCS = {}, STATES = {}, STAGES = {}, C = {}}, {__index = function() return {} end})
  Talisman = {}
  Event = function(definition) return definition end
  delay, ease_background_colour_blind, check_for_unlock = ignore, ignore, ignore
  function add_round_eval_row(config) cash_out_rows[#cash_out_rows + 1] = config end
  local loaded, load_error = pcall(chunk)
  ok(loaded, "patched state_events.lua loads: " .. tostring(load_error))
  ok(type(G.FUNCS.skip_vanilla_tutorial) == "function", "skip_vanilla_tutorial still defined")
  ok(type(G.FUNCS.tutorial_controller) == "function", "tutorial_controller still defined")

  G.E_MANAGER = {add_event = ignore}
  G.GAME = {
    chips = 600, dollars = 25, interest_amount = 1, interest_cap = 25, modifiers = {},
    blind = {chips = 300, dollars = 5},
    current_round = {hands_left = 3, discards_left = 2},
    selected_back = {trigger_effect = ignore},
    tags = {},
  }
  G.jokers = {cards = {}}
  G.SETTINGS = {profile = 1}
  G.PROFILES = {{career_stats = {c_round_interest_cap_streak = 0}}}
  local evaluated, evaluate_error = pcall(G.FUNCS.evaluate_round)
  ok(evaluated, "evaluate_round runs: " .. tostring(evaluate_error))
  local expected_total = 5 + 3 + 5
  local bottom_row = cash_out_rows[#cash_out_rows]
  ok(bottom_row and bottom_row.name == "bottom" and bottom_row.dollars == expected_total, "Cash Out row total")
  ok(Talisman.dollars == expected_total, "mod sees the Cash Out total, got " .. tostring(Talisman.dollars))
end

print(string.format("cash_out_mod_line_test: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
