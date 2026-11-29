local Q = QOL
local M = Q.feature("hold_tips", {})

-- Card descriptions can name other things ({T:key} in the text, like the
-- numbered events in Cryptid's Chocolate Die), and the game only opens those
-- when a mouse hovers them. On touch, holding a card still for this long lays
-- all of them out at once.
M.HOLD_SECONDS = 1.0
M.MOVE_LIMIT = 0.3
M.PORTRAIT_COLUMNS = 2
M.LANDSCAPE_COLUMNS = 5

M.press = {start_time = nil, start_x = nil, start_y = nil, held_seconds = 0, done = false}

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

-- Every detailed tooltip in a UI tree, in reading order and without repeats.
-- Card description boxes keep their side tips in children (G.FUNCS.show_infotip).
function M.collect_tooltips(root, found_tooltips, seen_keys, depth)
    found_tooltips = found_tooltips or {}
    seen_keys = seen_keys or {}
    depth = depth or 0
    if type(root) ~= "table" or depth > 80 then return found_tooltips end
    local tooltip = root.config and root.config.detailed_tooltip
    if tooltip then
        local key = tooltip_key(tooltip)
        if not seen_keys[key] then
            seen_keys[key] = true
            found_tooltips[#found_tooltips + 1] = tooltip
        end
    end
    if root.UIRoot then M.collect_tooltips(root.UIRoot, found_tooltips, seen_keys, depth + 1) end
    if root.children then
        local child_keys = {}
        for child_key in pairs(root.children) do child_keys[#child_keys + 1] = child_key end
        table.sort(child_keys, function(first_key, second_key)
            local first_is_number, second_is_number = type(first_key) == "number", type(second_key) == "number"
            if first_is_number ~= second_is_number then return first_is_number end
            if first_is_number then return first_key < second_key end
            return tostring(first_key) < tostring(second_key)
        end)
        for _, child_key in ipairs(child_keys) do
            M.collect_tooltips(root.children[child_key], found_tooltips, seen_keys, depth + 1)
        end
    end
    return found_tooltips
end

function M.card_tooltips(card)
    if not (card and card.children and card.children.h_popup) then return {} end
    return M.collect_tooltips(card.children.h_popup)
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

function M.columns()
    return (UIK and UIK.portrait and UIK.portrait()) and M.PORTRAIT_COLUMNS or M.LANDSCAPE_COLUMNS
end

function M.def(card_name, tooltips)
    local column_count = M.columns()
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
    local room = G.ROOM and G.ROOM.T or {w = 20, h = 11.5}
    return {n = G.UIT.ROOT, config = {align = "cm", colour = G.C.CLEAR}, nodes = {
        {n = G.UIT.R, config = {id = "hold_tips_backdrop", align = "cm", minw = room.w, minh = room.h,
            colour = G.C.UI.TRANSPARENT_DARK, button = "hold_tips_close", hover = true}, nodes = {
            {n = G.UIT.C, config = {align = "cm", padding = 0.15, r = 0.15, colour = G.C.BLACK, emboss = 0.05}, nodes = content},
        }},
    }}, #rows
end

-- Taps on the tips themselves have to reach the backdrop so they close the box.
local function only_backdrop_collides(node, depth)
    depth = depth or 0
    if type(node) ~= "table" or depth > 80 then return end
    local is_backdrop = node.config and node.config.id == "hold_tips_backdrop"
    if node.states and not is_backdrop then
        if node.states.collide then node.states.collide.can = false end
        if node.states.hover then node.states.hover.can = false end
        if node.states.click then node.states.click.can = false end
    end
    if node.UIRoot then only_backdrop_collides(node.UIRoot, depth + 1) end
    if node.children then
        for _, child in pairs(node.children) do only_backdrop_collides(child, depth + 1) end
    end
end

-- The finger that opened the box is still down on the card: stop that drag
-- and forget the press, so lifting it doesn't move or select the card.
local function let_go_of(card)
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
    local definition, row_count = M.def(M.card_name(card), tooltips)
    if row_count == 0 then return false end
    let_go_of(card)
    M.box = UIBox{definition = definition, config = {align = "cm", offset = {x = 0, y = 0}, major = G.ROOM_ATTACH, bond = "Weak", instance_type = "ALERT"}}
    only_backdrop_collides(M.box)
    M.card = card
    pcall(play_sound, "paper1", 1.1, 0.5)
    return true
end

function M.close()
    if M.box then pcall(function() M.box:remove() end) end
    M.box = nil
    M.card = nil
end

local function cursor_position()
    local cursor = G.CURSOR and G.CURSOR.T
    if cursor then return cursor.x, cursor.y end
    return nil, nil
end

function M.reset_press()
    M.press.start_time = nil
    M.press.start_x, M.press.start_y = nil, nil
    M.press.held_seconds = 0
    M.press.done = false
end

function M.tick(dt)
    if M.box and (M.card == nil or M.card.REMOVED or not touch()) then M.close() end
    local controller = G and G.CONTROLLER
    if M.box or not (controller and touch() and controller.is_cursor_down) then
        return M.reset_press()
    end
    local press_start_time = controller.cursor_down and controller.cursor_down.time
    local cursor_x, cursor_y = cursor_position()
    if M.press.start_time ~= press_start_time then
        M.reset_press()
        M.press.start_time = press_start_time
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
    M.press.held_seconds = M.press.held_seconds + (dt or 0)
    if M.press.held_seconds < M.HOLD_SECONDS then return end
    M.press.done = true
    local card = M.press.card
    if not card or card.REMOVED then return end
    local tooltips = M.card_tooltips(card)
    if #tooltips > 0 then M.open(card, tooltips) end
end

function M.init()
    strings()
    G.FUNCS.hold_tips_close = function() M.close() end
    if not M._tick_wrapped and love and love.update then
        M._tick_wrapped = true
        local prev_update = love.update
        love.update = function(dt, ...)
            if prev_update then prev_update(dt, ...) end
            local ok, err = pcall(M.tick, dt)
            if not ok then print("[QoL] hold_tips: " .. tostring(err)) end
        end
    end
end

strings()

return M
