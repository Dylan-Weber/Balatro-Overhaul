-- Dropping a dragged card on its drag zone (Use, Select, Sell, Buy) by touch.
-- Patches the real engine/controller.lua with the real Overhaul late patches through the real
-- lovely engine, then runs the patched code that picks what a released card was dropped on.
-- Bug this guards: in a Tarot pack, dragging a card onto the big Use zone sometimes snapped it
-- back unused. The pick took the topmost node under the finger, and the dragged card's own Use
-- button (and other nodes drawn above the zone) sat on top of the zone, so the drop landed on
-- that node instead and nothing happened.
package.path = "assets/?.lua;" .. package.path

local fails, passes = 0, 0
local function ok(condition, message)
  if condition then passes = passes + 1 else fails = fails + 1; print("FAIL " .. message) end
end

local function read_disk_file(path)
  local handle = io.open(path, "rb")
  if not handle then return nil end
  local contents = handle:read("*a")
  handle:close()
  return contents
end

love = {filesystem = {
  read = function(path)
    local contents = read_disk_file(path)
    if contents then return contents, #contents end
    return nil, "missing"
  end,
  getInfo = function(path, kind)
    local handle = io.open(path, "rb")
    if not handle then return nil end
    handle:close()
    if kind and kind ~= "file" then return nil end
    return {type = "file"}
  end,
  getDirectoryItems = function() return {} end,
  getSaveDirectory = function() return "/save" end,
  createDirectory = function() return true end,
  write = function() return true end,
  remove = function() return true end,
}}

local Engine = require("modloader.lovely")
local late_patch_files = {}
for _, name in ipairs({"controller_auto", "controller", "card_auto", "node_auto", "moveable"}) do
  late_patch_files[#late_patch_files + 1] = "assets/overhaul/late/" .. name .. ".toml"
end
Engine.load("mods", {enabled = {}, late = late_patch_files})
local patched_controller = Engine.apply_patches("engine/controller.lua", read_disk_file("assets/engine/controller.lua"))

-- The pick is a local function of the patched controller; load it from the patched text so the
-- test runs the exact code the game runs.
local helpers_start = patched_controller:find("local function held_time", 1, true)
local helpers_end = patched_controller:find("local function touch_press", 1, true)
ok(helpers_start and helpers_end, "the patched controller has the release helpers")
local helpers_source = patched_controller:sub(helpers_start, helpers_end - 1) .. "\nreturn mark_release_target\n"
local mark_release_target = assert(loadstring(helpers_source, "=controller release helpers"))()

local function test_node(options)
  options = options or {}
  return {
    name = options.name,
    config = options.config,
    states = {
      hover = {can = options.hover_can ~= false},
      drag = {is = options.dragging or false},
      release_on = {can = options.release_on_can ~= false},
    },
  }
end

local function released_target(collision_list, dragged_card)
  local controller = {
    collision_list = collision_list,
    dragging = {prev_target = dragged_card},
    released_on = {target = nil, handled = true},
  }
  mark_release_target(controller)
  return controller.released_on.handled == false and controller.released_on.target or nil
end

local function use_zone_for(card, is_live)
  local zone_args = {card = card}
  local zone_config = {args = zone_args}
  -- check_drag_target_active sets release_func only while the zone's active_check passes
  if is_live then zone_config.release_func = function() end end
  return test_node({name = "use zone", config = zone_config})
end

local tarot_card = test_node({name = "tarot card", dragging = true})
local own_use_button = test_node({name = "card's Use button", config = {button = "use_card"}})
local hand_card = test_node({name = "hand card"})

-- the bug: the card's own Use button sits above the zone under the finger
do
  local live_zone = use_zone_for(tarot_card, true)
  local target = released_target({tarot_card, own_use_button, live_zone, hand_card}, tarot_card)
  ok(target == live_zone, "a drop over the Use zone lands on the zone even with the card's Use button on top (got " .. tostring(target and target.name) .. ")")
end

do
  local live_zone = use_zone_for(tarot_card, true)
  local target = released_target({tarot_card, hand_card, live_zone}, tarot_card)
  ok(target == live_zone, "a drop over the Use zone lands on the zone even with a hand card on top (got " .. tostring(target and target.name) .. ")")
end

do
  local live_zone = use_zone_for(tarot_card, true)
  local target = released_target({tarot_card, live_zone, hand_card}, tarot_card)
  ok(target == live_zone, "a drop with the zone on top still lands on the zone")
end

-- a zone that can't be used right now keeps the old behaviour: the drop goes to the topmost node
do
  local dead_zone = use_zone_for(tarot_card, false)
  local target = released_target({tarot_card, own_use_button, dead_zone}, tarot_card)
  ok(target == own_use_button, "an inactive zone does not take the drop (got " .. tostring(target and target.name) .. ")")
end

-- a zone left over from dragging another card is not this card's zone
do
  local other_card = test_node({name = "other card"})
  local stale_zone = use_zone_for(other_card, true)
  local target = released_target({tarot_card, own_use_button, stale_zone}, tarot_card)
  ok(target == own_use_button, "another card's zone does not take the drop (got " .. tostring(target and target.name) .. ")")
end

-- no zone under the finger: unchanged (drop on the first hoverable node that is not the card)
do
  local target = released_target({tarot_card, hand_card}, tarot_card)
  ok(target == hand_card, "with no zone the drop goes to the topmost other node")
  local unhoverable = test_node({name = "unhoverable", hover_can = false})
  local no_release = test_node({name = "no release", release_on_can = false})
  ok(released_target({tarot_card, unhoverable, no_release, hand_card}, tarot_card) == nil,
    "with no zone a topmost node that can't take drops still blocks the drop")
end

print(("drag_drop_zone_test: %d passed, %d failed"):format(passes, fails))
os.exit(fails == 0 and 0 or 1)
