--!strict

-- Title Case for player-facing HUD copy, matching the artist's style ("Pick Up Fuel!").
-- Small words stay lowercase unless they start the text.

local SMALL_WORDS: { [string]: boolean } = {
	a = true,
	an = true,
	the = true,
	["and"] = true,
	["or"] = true,
	to = true,
	of = true,
	["in"] = true,
	on = true,
	at = true,
	["for"] = true,
}

local TitleCase = {}

function TitleCase.Convert(text: string): string
	local first = true
	local converted = string.gsub(string.lower(text), "[%w']+", function(word: string): string
		local isFirst = first
		first = false
		if not isFirst and SMALL_WORDS[word] then
			return word
		end
		return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
	end)
	return converted
end

return table.freeze(TitleCase)
