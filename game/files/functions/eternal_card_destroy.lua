-- Steamodded marks a played card as destroyed as soon as something asks to destroy it (a
-- Glass shatter, Cryptid's Azure seal), and only later, in SMODS.destroy_cards, finds out the
-- card is eternal and keeps it. The marks stayed on the kept card: the game skips destroyed
-- cards when it moves the played hand to the discard pile, so an eternal card stayed in the
-- play area for good, and with a card in play nothing can be used, sold, played or discarded.
-- This clears those marks from every card SMODS.destroy_cards decided to keep.
local eternal_card_destroy = {}

-- the marks Steamodded and Cryptid put on a card that is about to be destroyed
eternal_card_destroy.destroy_marks = {"getting_sliced", "destroyed", "shattered", "will_shatter"}

function eternal_card_destroy.keep_spared_cards(cards_asked_to_destroy, cards_being_destroyed)
    local cards_being_destroyed_set = {}
    for _, card in ipairs(cards_being_destroyed or {}) do cards_being_destroyed_set[card] = true end
    for _, card in ipairs(cards_asked_to_destroy or {}) do
        if type(card) == "table" and not cards_being_destroyed_set[card] then
            for _, mark in ipairs(eternal_card_destroy.destroy_marks) do card[mark] = nil end
        end
    end
end

return eternal_card_destroy
