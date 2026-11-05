--!strict

-- Run intro captions: "SPEAKER: line" becomes rich text with a coloured speaker, typed out
-- after the speaker at a steady rate. Pure, so the controller and overlay agree on what is
-- visible at any scene time.

export type Caption = {
	richText: string,
	-- Graphemes shown at once (the speaker and its colon), and in total.
	speakerGraphemes: number,
	totalGraphemes: number,
}

export type Rgb = { R: number, G: number, B: number }

local Caption = {}

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

-- Code points stand in for graphemes: the script is plain text and dashes, one code point a
-- grapheme, and utf8.graphemes isn't available to the offline rules runner.
local function graphemes(text: string): number
	return utf8.len(text) or #text
end

local function hex(colour: Rgb): string
	return string.format("#%02X%02X%02X", colour.R, colour.G, colour.B)
end

-- The speaker is the leading run of capitals before a colon, as the script writes it.
function Caption.Split(text: string): (string?, string)
	local speaker, line = string.match(text, "^(%u+):%s*(.*)$")
	if speaker then
		return speaker, line :: string
	end
	return nil, text
end

function Caption.Format(text: string, speakerColours: { [string]: Rgb }): Caption
	local speaker, line = Caption.Split(text)
	if speaker == nil then
		return { richText = escape(line), speakerGraphemes = 0, totalGraphemes = graphemes(line) }
	end
	local label = `{speaker}: `
	local colour = speakerColours[speaker]
	local prefix = if colour then `<font color="{hex(colour)}">{escape(label)}</font>` else escape(label)
	return {
		richText = prefix .. escape(line),
		speakerGraphemes = graphemes(label),
		totalGraphemes = graphemes(label) + graphemes(line),
	}
end

-- Graphemes visible `seconds` after the caption appeared.
function Caption.GetVisibleGraphemes(
	caption: Caption,
	seconds: number,
	charsPerSecond: number,
	reducedMotion: boolean
): number
	if reducedMotion or charsPerSecond <= 0 or seconds ~= seconds then
		return caption.totalGraphemes
	end
	local typed = math.floor(math.max(0, seconds) * charsPerSecond)
	return math.min(caption.totalGraphemes, caption.speakerGraphemes + typed)
end

-- How long the rest of the line takes to type from `visible`.
function Caption.GetRemainingSeconds(caption: Caption, visible: number, charsPerSecond: number): number
	if charsPerSecond <= 0 then
		return 0
	end
	return math.max(0, caption.totalGraphemes - visible) / charsPerSecond
end

return table.freeze(Caption)
