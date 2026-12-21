-- Drag select across a hand must stop at the hand's own selection limit,
-- not at a fixed 5, so effects like "Play Hand Up to 7" work with dragging.
local base = (arg and arg[0] and arg[0]:match("^(.*)/tools/ui_tests/") or ".")
local root = base .. "/assets/"
local fails = 0
local function check(name, cond, detail) if not cond then fails = fails + 1 print("FAIL " .. name .. " " .. tostring(detail or "")) else print("ok   " .. name) end end

Card = {}
Card.__index = Card
function play_sound() end

local card_width, card_height, card_count = 1, 1.4, 8

-- Same rule as the game's CardArea:add_to_highlighted for the hand: refuse past the limit.
local function make_hand(selection_limit)
    local hand = {cards = {}, highlighted = {}, config = {highlighted_limit = selection_limit},
        T = {x = 0, y = 5, w = card_width * card_count, h = card_height}}
    for card_index = 1, card_count do
        hand.cards[card_index] = setmetatable({rank = card_index, highlighted = false,
            T = {x = (card_index - 1) * card_width, y = 5, w = card_width, h = card_height}}, Card)
    end
    function hand:add_to_highlighted(card)
        if #self.highlighted >= self.config.highlighted_limit then return end
        self.highlighted[#self.highlighted + 1] = card
        card.highlighted = true
    end
    function hand:remove_from_highlighted(card)
        for highlighted_index, highlighted_card in ipairs(self.highlighted) do
            if highlighted_card == card then table.remove(self.highlighted, highlighted_index) break end
        end
        card.highlighted = false
    end
    return hand
end

local function cursor_at(x, y)
    G.CURSOR.T.x, G.CURSOR.T.y = x, y
    G.CONTROLLER.cursor_down.T = {x = x, y = y}
end

-- Touch drag: press on the first card, then slide across every card in the hand.
local function drag_across_hand(selection_limit)
    G = {
        STATE = 1, STATES = {SELECTING_HAND = 1}, SETTINGS = {}, ROOM = {T = {x = 0, y = 0}},
        CURSOR = {T = {x = 0, y = 0}},
        CONTROLLER = {HID = {touch = true}, is_cursor_down = false, cursor_down = {}, dragging = {}},
        hand = make_hand(selection_limit),
    }
    dofile(root .. "functions/drag_select.lua")
    local hand_y = G.hand.T.y + card_height / 2
    G.CONTROLLER.is_cursor_down = true
    G.CONTROLLER.cursor_down.target = G.hand.cards[1]
    cursor_at(card_width / 2, hand_y)
    DRAG_SELECT.update(1 / 60)
    for slide_step = 1, card_count do
        cursor_at((slide_step - 0.5) * card_width, hand_y)
        DRAG_SELECT.update(1 / 60)
    end
    G.CONTROLLER.is_cursor_down = false
    DRAG_SELECT.update(1 / 60)
    return G.hand
end

local default_hand = drag_across_hand(5)
check("default limit selects 5", #default_hand.highlighted == 5, #default_hand.highlighted)

local raised_hand = drag_across_hand(7)
check("raised limit selects 7", #raised_hand.highlighted == 7, #raised_hand.highlighted)
local picked_in_order = true
for card_index = 1, 7 do
    if raised_hand.highlighted[card_index] ~= raised_hand.cards[card_index] then picked_in_order = false end
end
check("raised limit picks the first 7 cards dragged over", picked_in_order)
check("raised limit leaves the 8th card", not raised_hand.cards[8].highlighted)

local whole_hand = drag_across_hand(card_count)
check("limit of the whole hand selects every card", #whole_hand.highlighted == card_count, #whole_hand.highlighted)

local lowered_hand = drag_across_hand(3)
check("lowered limit selects 3", #lowered_hand.highlighted == 3, #lowered_hand.highlighted)

G = {hand = {config = {}}}
dofile(root .. "functions/drag_select.lua")
check("no hand limit falls back to 5", DRAG_SELECT.selection_limit() == 5, DRAG_SELECT.selection_limit())

if fails > 0 then print(fails .. " failed") os.exit(1) end
print("all passed")
