local Q = QOL
local M = Q.feature("hold_tips", {})

-- Card descriptions can name other things ({T:key} in the text, like the
-- numbered events in Cryptid's Chocolate Die), and the game only opens those
-- when a mouse hovers them. On touch, holding a card still for this long lays
-- all of them out at once.
M.HOLD_SECONDS = 1.0
M.MOVE_LIMIT = 0.3
M.MAX_COLUMNS = 5
M.SCREEN_FILL = 0.95
M.DIM_ALPHA = 0.6

M.press = {start_time = nil, start_clock = nil, start_x = nil, start_y = nil, held_seconds = 0, done = false}

local function L(s) return mod_loc and mod_loc(s) or s end

local function strings()
    if not mod_loc_register then return end
    mod_loc_register{
        fr = {["Tap anywhere to close"] = "Touchez n'importe où pour fermer"},
        es = {["Tap anywhere to close"] = "Toca en cualquier parte para cerrar"},
    }
end

local function touch()
    return UIK and UIK.thumb and UIK.thumb() or false
end

local function is_card(node)
    return type(node) == "table" and Card and type(node.is) == "function" and node:is(Card) or false
end

local function tooltip_key(tooltip)
    if type(tooltip) ~= "table" then return tostring(tooltip) end
    return tostring(tooltip.key or tooltip.name or tooltip)
end

local function sorted_child_keys(children)
    local child_keys = {}
    for child_key in pairs(children) do child_keys[#child_keys + 1] = child_key end
    table.sort(child_keys, function(first_key, second_key)
        local first_is_number, second_is_number = type(first_key) == "number", type(second_key) == "number"
        if first_is_number ~= second_is_number then return first_is_number end
        if first_is_number then return first_key < second_key end
        return tostring(first_key) < tostring(second_key)
    end)
    return child_keys
end

-- A definition's nodes, in order; card descriptions leave holes (a nil badge row),
-- which would stop ipairs early.
local function definition_nodes(nodes)
    local listed = {}
    if type(nodes) ~= "table" then return listed end
    for index, node in pairs(nodes) do
        if type(index) == "number" then listed[#listed + 1] = {index = index, node = node} end
    end
    table.sort(listed, function(first, second) return first.index < second.index end)
    for position, entry in ipairs(listed) do listed[position] = entry.node end
    return listed
end

-- Every detailed tooltip in a UI tree, in reading order and without repeats.
-- Works on built UIBoxes (children, UIRoot) and on UI definitions (nodes), where a
-- card description keeps its side tips in the show_infotip node's ref_table.
function M.collect_tooltips(root, found_tooltips, seen_keys, depth)
    found_tooltips = found_tooltips or {}
    seen_keys = seen_keys or {}
    depth = depth or 0
    if type(root) ~= "table" or depth > 80 then return found_tooltips end
    local config = type(root.config) == "table" and root.config or nil
    local tooltip = config and config.detailed_tooltip
    if tooltip then
        local key = tooltip_key(tooltip)
        if not seen_keys[key] then
            seen_keys[key] = true
            found_tooltips[#found_tooltips + 1] = tooltip
        end
    end
    for _, child in ipairs(definition_nodes(root.nodes)) do M.collect_tooltips(child, found_tooltips, seen_keys, depth + 1) end
    if config and config.func == "show_infotip" then
        for _, child in ipairs(definition_nodes(config.ref_table)) do M.collect_tooltips(child, found_tooltips, seen_keys, depth + 1) end
    end
    if root.UIRoot then M.collect_tooltips(root.UIRoot, found_tooltips, seen_keys, depth + 1) end
    if type(root.children) == "table" then
        for _, child_key in ipairs(sorted_child_keys(root.children)) do
            M.collect_tooltips(root.children[child_key], found_tooltips, seen_keys, depth + 1)
        end
    end
    return found_tooltips
end

-- The objects a UI definition made up front (card_h_popup's show_infotip Moveable,
-- the name and badge DynaTexts),
-- removed again since this definition is only read, never built.
local function remove_definition_objects(node, depth)
    depth = depth or 0
    if type(node) ~= "table" or depth > 80 then return end
    local object = type(node.config) == "table" and node.config.object
    if type(object) == "table" and type(object.remove) == "function" then pcall(function() object:remove() end) end
    for _, child in ipairs(definition_nodes(node.nodes)) do remove_definition_objects(child, depth + 1) end
    local config = type(node.config) == "table" and node.config
    if config and config.func == "show_infotip" then
        for _, child in ipairs(definition_nodes(config.ref_table)) do remove_definition_objects(child, depth + 1) end
    end
end

-- A held joker doesn't keep its tip built on touch, so read the description the
-- card's hover would show (Card:hover) instead of whatever is on screen.
function M.card_tooltips(card)
    if not (card and card.generate_UIBox_ability_table and G.UIDEF and G.UIDEF.card_h_popup) then return {} end
    local ok, definition = pcall(function()
        card.ability_UIBox_table = card:generate_UIBox_ability_table()
        return G.UIDEF.card_h_popup(card)
    end)
    if not ok then
        print("[QoL] hold_tips: " .. tostring(definition))
        return {}
    end
    local tooltips = M.collect_tooltips(definition)
    remove_definition_objects(definition)
    return tooltips
end

function M.card_name(card)
    local center = card and card.config and card.config.center
    if not (center and center.key and localize) then return nil end
    local ok, name = pcall(localize, {type = "name_text", key = center.key, set = center.set})
    if ok and type(name) == "string" and name ~= "ERROR" then return name end
    return nil
end

local function tooltip_node(tooltip)
    local ok, box = pcall(create_UIBox_detailed_tooltip, tooltip)
    if not (ok and box and box.nodes and box.nodes[1]) then return nil end
    return {n = G.UIT.C, config = {align = "tm", padding = 0.05}, nodes = {box.nodes[1]}}
end

function M.def(card_name, tooltips, column_count)
    local rows = {}
    local current_row
    for _, tooltip in ipairs(tooltips) do
        local node = tooltip_node(tooltip)
        if node then
            if not current_row or #current_row.nodes >= column_count then
                current_row = {n = G.UIT.R, config = {align = "cm"}, nodes = {}}
                rows[#rows + 1] = current_row
            end
            current_row.nodes[#current_row.nodes + 1] = node
        end
    end
    local content = {}
    if card_name then
        content[#content + 1] = {n = G.UIT.R, config = {align = "cm", padding = 0.08}, nodes = {
            {n = G.UIT.T, config = {text = card_name, scale = 0.55, colour = G.C.WHITE, shadow = true}},
        }}
    end
    for _, row in ipairs(rows) do content[#content + 1] = row end
    content[#content + 1] = {n = G.UIT.R, config = {align = "cm", padding = 0.1}, nodes = {
        {n = G.UIT.T, config = {text = L("Tap anywhere to close"), scale = 0.4, colour = G.C.UI.TEXT_INACTIVE, shadow = true}},
    }}
    return {n = G.UIT.ROOT, config = {align = "cm", colour = G.C.CLEAR}, nodes = {
        {n = G.UIT.C, config = {id = "hold_tips_panel", align = "cm", padding = 0.15, r = 0.15, colour = G.C.BLACK, emboss = 0.05}, nodes = content},
    }}, #rows
end

local function build_box(definition)
    return UIBox{definition = definition, config = {align = "cm", offset = {x = 0, y = 0}, major = G.ROOM_ATTACH, bond = "Weak", instance_type = "ALERT"}}
end

-- How much the panel has to shrink to fit the screen.
function M.fit_scale(box)
    local panel = box:get_UIE_by_ID("hold_tips_panel")
    local room = G.ROOM and G.ROOM.T
    if not (panel and room and panel.T.w > 0 and panel.T.h > 0) then return 1 end
    return math.min(1, room.w * M.SCREEN_FILL / panel.T.w, room.h * M.SCREEN_FILL / panel.T.h)
end

-- Tips are several units wide, so a fixed grid either runs off a portrait screen or
-- leaves a landscape one half empty: try each column count and keep the one that
-- needs the least shrinking.
function M.build(card_name, tooltips)
    local best_box, best_scale
    for column_count = 1, M.MAX_COLUMNS do
        local definition, row_count = M.def(card_name, tooltips, column_count)
        if row_count == 0 then return nil end
        local box = build_box(definition)
        local scale = M.fit_scale(box)
        if not best_box or scale > best_scale + 0.001 then
            if best_box then best_box:remove() end
            best_box, best_scale = box, scale
        else
            box:remove()
        end
        if row_count == 1 then break end
    end
    return best_box, best_scale
end

-- Dims the whole screen, then draws the panel shrunk around its centre.
function M.draw(box)
    local tile_pixels = G.TILESCALE * G.TILESIZE
    love.graphics.push()
    love.graphics.setColor(0, 0, 0, M.DIM_ALPHA)
    love.graphics.rectangle("fill", -100 * tile_pixels, -100 * tile_pixels, 300 * tile_pixels, 300 * tile_pixels)
    local panel = box:get_UIE_by_ID("hold_tips_panel")
    local scale = box.hold_tips_scale or 1
    if panel and scale < 1 then
        local centre_x = (panel.VT.x + panel.VT.w / 2) * tile_pixels
        local centre_y = (panel.VT.y + panel.VT.h / 2) * tile_pixels
        love.graphics.translate(centre_x, centre_y)
        love.graphics.scale(scale, scale)
        love.graphics.translate(-centre_x, -centre_y)
    end
    UIBox.draw(box)
    love.graphics.pop()
end

-- The box is only looked at: taps go to M.tick, which closes it, so none of its
-- nodes may catch them (the tips' own hover tooltips are mouse-only anyway).
local function stop_collisions(node, depth)
    depth = depth or 0
    if type(node) ~= "table" or depth > 80 then return end
    if node.states then
        if node.states.collide then node.states.collide.can = false end
        if node.states.hover then node.states.hover.can = false end
        if node.states.click then node.states.click.can = false end
    end
    if node.UIRoot then stop_collisions(node.UIRoot, depth + 1) end
    if node.children then
        for _, child in pairs(node.children) do stop_collisions(child, depth + 1) end
    end
end

-- Stop the drag a press started and forget the press, so lifting the finger
-- doesn't move, select or click whatever it went down on.
local function forget_press()
    local controller = G.CONTROLLER
    if controller then
        local dragged = controller.dragging and controller.dragging.target
        if dragged then
            pcall(function() dragged:stop_drag() end)
            if dragged.states and dragged.states.drag then dragged.states.drag.is = false end
            controller.dragging.target = nil
        end
        if controller.cursor_down then
            controller.cursor_down.target = nil
            controller.cursor_down.handled = true
        end
    end
end

-- The finger that opened the box is still down on the card.
local function let_go_of(card)
    forget_press()
    pcall(function()
        if card.stop_hover then card:stop_hover() end
        if card.children.h_popup then
            card.children.h_popup:remove()
            card.children.h_popup = nil
        end
        if card.states and card.states.hover then card.states.hover.is = false end
    end)
end

function M.open(card, tooltips)
    M.close()
    local box, scale = M.build(M.card_name(card), tooltips)
    if not box then return false end
    let_go_of(card)
    M.box = box
    box.hold_tips_scale = scale
    box.draw = M.draw
    stop_collisions(box)
    M.card = card
    M.opening_press_time = G.CONTROLLER and G.CONTROLLER.cursor_down and G.CONTROLLER.cursor_down.time
    pcall(play_sound, "paper1", 1.1, 0.5)
    return true
end

function M.close()
    if M.box then pcall(function() M.box:remove() end) end
    M.box = nil
    M.card = nil
    M.opening_press_time = nil
end

local function cursor_position()
    local cursor = G.CURSOR and G.CURSOR.T
    if cursor then return cursor.x, cursor.y end
    return nil, nil
end

function M.reset_press()
    M.press.start_time = nil
    M.press.start_clock = nil
    M.press.start_x, M.press.start_y = nil, nil
    M.press.held_seconds = 0
    M.press.done = false
end

function M.tick()
    if M.box and (M.card == nil or M.card.REMOVED or not touch()) then M.close() end
    local controller = G and G.CONTROLLER
    if not (controller and touch() and controller.is_cursor_down) then
        return M.reset_press()
    end
    local press_start_time = controller.cursor_down and controller.cursor_down.time
    if M.box then
        -- any new tap closes the box and does nothing else
        if press_start_time ~= M.opening_press_time then
            forget_press()
            M.close()
            M.press.start_time = press_start_time
            M.press.done = true
        end
        return
    end
    local cursor_x, cursor_y = cursor_position()
    if M.press.start_time ~= press_start_time then
        M.reset_press()
        M.press.start_time = press_start_time
        M.press.start_clock = love.timer.getTime()
        M.press.start_x, M.press.start_y = cursor_x, cursor_y
        local pressed = controller.cursor_down.target
        M.press.card = is_card(pressed) and pressed or nil
        M.press.done = M.press.card == nil
    end
    if M.press.done then return end
    if cursor_x and M.press.start_x then
        local moved_x, moved_y = cursor_x - M.press.start_x, cursor_y - M.press.start_y
        if moved_x * moved_x + moved_y * moved_y > M.MOVE_LIMIT * M.MOVE_LIMIT then
            M.press.done = true
            return
        end
    end
    -- wall-clock time: the game caps dt, so slow frames would stretch the hold
    M.press.held_seconds = love.timer.getTime() - M.press.start_clock
    if M.press.held_seconds < M.HOLD_SECONDS then return end
    M.press.done = true
    local card = M.press.card
    if not card or card.REMOVED then return end
    local tooltips = M.card_tooltips(card)
    if #tooltips > 0 then M.open(card, tooltips) end
end

function M.init()
    strings()
    if not M._tick_wrapped and love and love.update then
        M._tick_wrapped = true
        local prev_update = love.update
        love.update = function(dt, ...)
            if prev_update then prev_update(dt, ...) end
            local ok, err = pcall(M.tick)
            if not ok then print("[QoL] hold_tips: " .. tostring(err)) end
        end
    end
end

strings()

return M
