-- Card collection boxes (SMODS.card_collection_UIBox) call a mod's modify_card(card, center, i, j)
-- with the card's place in its row (i) and its row (j). Mods such as Cryptid's ://VARIABLE rank
-- picker turn that back into a list position with the row width they asked for, (j - 1) * 5 + i.
-- In portrait and on wide phones Overhaul reflows those rows to fit the screen, so the same i and j
-- point at other list positions: ranks were skipped and the last cards got no rank at all.
-- keep_original_positions hands modify_card the place each card would have had in the rows the
-- mod asked for, so its arithmetic still lands on the right entry.
local collection_card_order = {}

local function cards_before_row(rows, row_index)
  local card_count = 0
  for earlier_row_index = 1, row_index - 1 do
    card_count = card_count + (rows[earlier_row_index] or 0)
  end
  return card_count
end

-- Returns the row place and row in original_rows of the card at row place card_index_in_row of
-- row row_index in reflowed_rows, or nil when original_rows has no slot that far along.
function collection_card_order.original_position(original_rows, reflowed_rows, card_index_in_row, row_index)
  local position_on_page = cards_before_row(reflowed_rows, row_index) + card_index_in_row
  local cards_in_earlier_rows = 0
  for original_row_index, original_row_size in ipairs(original_rows) do
    if position_on_page <= cards_in_earlier_rows + original_row_size then
      return position_on_page - cards_in_earlier_rows, original_row_index
    end
    cards_in_earlier_rows = cards_in_earlier_rows + original_row_size
  end
  return nil
end

-- Returns args unchanged when the rows were not reflowed or there is no modify_card, and otherwise
-- a copy of args whose modify_card sees positions in original_rows.
function collection_card_order.keep_original_positions(args, original_rows, reflowed_rows)
  if not args or not args.modify_card or original_rows == reflowed_rows then return args end
  local modify_card = args.modify_card
  local reflowed_args = {}
  for key, value in pairs(args) do reflowed_args[key] = value end
  reflowed_args.modify_card = function(card, center, card_index_in_row, row_index)
    local original_index_in_row, original_row_index =
      collection_card_order.original_position(original_rows, reflowed_rows, card_index_in_row, row_index)
    if not original_index_in_row then
      return modify_card(card, center, card_index_in_row, row_index)
    end
    return modify_card(card, center, original_index_in_row, original_row_index)
  end
  return reflowed_args
end

return collection_card_order
