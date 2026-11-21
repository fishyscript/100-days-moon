--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Caption = require(ReplicatedStorage.Shared.Modules.RunIntroCaption)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RunIntroCaptionTests] {message}`)
		count += 1
	end
	local colours = { CONTROL = { R = 120, G = 220, B = 255 } }

	local speaker, line = Caption.Split("CONTROL: Selene 12, respond.")
	expect(speaker == "CONTROL" and line == "Selene 12, respond.", "the speaker splits from the line")
	local none, whole = Caption.Split("No speaker here")
	expect(none == nil and whole == "No speaker here", "a line without a speaker is kept whole")

	local formatted = Caption.Format("CONTROL: Hi <there> & you", colours)
	expect(
		string.find(formatted.richText, '<font color="#78DCFF">CONTROL: </font>', 1, true) ~= nil,
		"the speaker is coloured"
	)
	expect(
		string.find(formatted.richText, "&lt;there&gt; &amp; you", 1, true) ~= nil,
		"the line is escaped for rich text"
	)
	expect(formatted.speakerGraphemes == 9, "the speaker and its colon count as shown at once")
	expect(formatted.totalGraphemes == 9 + 16, "the total counts what is drawn, not the tags")
	local plain = Caption.Format("PILOT: Good luck", colours)
	expect(string.find(plain.richText, "<font", 1, true) == nil, "a speaker without a colour isn't tagged")
	local dash = Caption.Format("PILOT: fast\u{2014}", colours)
	expect(dash.totalGraphemes == 7 + 5, "a dash counts as one grapheme")

	expect(Caption.GetVisibleGraphemes(formatted, 0, 40, false) == 9, "the speaker shows at once")
	expect(Caption.GetVisibleGraphemes(formatted, 0.25, 40, false) == 19, "the line types at the rate")
	expect(Caption.GetVisibleGraphemes(formatted, 99, 40, false) == formatted.totalGraphemes, "typing stops at the end")
	expect(Caption.GetVisibleGraphemes(formatted, -1, 40, false) == 9, "nothing types before the caption")
	expect(
		Caption.GetVisibleGraphemes(formatted, 0, 40, true) == formatted.totalGraphemes,
		"reduced motion shows it all"
	)
	expect(
		Caption.GetVisibleGraphemes(formatted, 0 / 0, 40, false) == formatted.totalGraphemes,
		"a NaN time shows it all"
	)
	expect(math.abs(Caption.GetRemainingSeconds(formatted, 9, 40) - 16 / 40) < 1e-9, "remaining time follows the rate")
	expect(Caption.GetRemainingSeconds(formatted, formatted.totalGraphemes, 40) == 0, "nothing left to type")

	-- Every real caption finishes typing with time left to read it.
	local intro = HUDConfig.RUN_INTRO
	for index, entry in intro.CAPTIONS do
		local real = Caption.Format(entry.text, intro.CAPTION_SPEAKER_COLORS)
		local typing = Caption.GetRemainingSeconds(real, real.speakerGraphemes, intro.CAPTION_TYPE_CHARS_PER_SECOND)
		local window = entry.endsAt - entry.startsAt
		-- The pilot's cut-off line ends mid-word by design, so it only has to finish typing.
		local spare = if string.sub(entry.text, -3) == "\u{2014}" then 0 else 1
		expect(typing + spare <= window, `caption {index} types in {math.floor(typing * 10) / 10} s of its {window} s`)
		local speakerName = Caption.Split(entry.text)
		expect(
			speakerName == nil or intro.CAPTION_SPEAKER_COLORS[speakerName] ~= nil,
			`caption {index}'s speaker has a colour`
		)
	end
	-- Infinite runs swap a line's text in the same window, so it has to fit that window too.
	for index, text in intro.INFINITE_CAPTION_TEXT do
		local entry = intro.CAPTIONS[index]
		expect(entry ~= nil, `infinite caption {index} replaces a real caption`)
		local real = Caption.Format(text, intro.CAPTION_SPEAKER_COLORS)
		local typing = Caption.GetRemainingSeconds(real, real.speakerGraphemes, intro.CAPTION_TYPE_CHARS_PER_SECOND)
		local window = entry.endsAt - entry.startsAt
		expect(
			typing + 1 <= window,
			`infinite caption {index} types in {math.floor(typing * 10) / 10} s of its {window} s`
		)
		local perSecond = utf8.len(text) :: number / window
		expect(perSecond <= 23, `infinite caption {index} reads at {math.floor(perSecond)} characters a second`)
		expect(Caption.Split(text) == Caption.Split(entry.text), `infinite caption {index} keeps its speaker`)
		expect(not string.find(text, "100", 1, true), `infinite caption {index} has no day 100`)
	end
	return { casesTested = count }
end
return Tests
