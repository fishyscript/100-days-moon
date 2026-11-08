--!strict
-- Global top-10 boards in the lobby (docs/specs/lobby-leaderboards.md). Every server
-- that holds a profile submits its saved stats (LeaderboardScores); the lobby reads and
-- draws them (LeaderboardSystem).

export type BoardSpec = {
	key: string,
	-- Field of PlayerDataService's ProfileSnapshot.
	statField: string,
	storeName: string,
	title: string,
	-- string.format pattern for the grouped value ("15,201").
	valueFormat: string,
	-- Mirrors PlayerDataService's clamp for the stat.
	maxValue: number,
}

local function board(
	key: string,
	statField: string,
	storeName: string,
	title: string,
	valueFormat: string,
	maxValue: number
): BoardSpec
	return table.freeze({
		key = key,
		statField = statField,
		storeName = storeName,
		title = title,
		valueFormat = valueFormat,
		maxValue = maxValue,
	})
end

return table.freeze({
	ENABLED = true,
	-- Left to right as players face the boards (the approved order, 2026-11-07).
	BOARDS = table.freeze({
		board("Wins", "wins", "HundredDaysMoon_LB_Wins_v1", "WINS", "%s", 4_000_000_000),
		board("BestDay", "bestDay", "HundredDaysMoon_LB_BestDay_v1", "BEST DAY", "Day %s", 65535),
		board("Kills", "totalEnemyKills", "HundredDaysMoon_LB_Kills_v1", "ALIENS DEFEATED", "%s", 4_000_000_000),
	} :: { BoardSpec }),
	-- Top 100 (human, chat, 2026-11-08: "it should show top 100"). The board template's
	-- RowsF scrolls, ten rows at a time. One GetSortedAsync page holds at most 100.
	ROWS = 100,
	REFRESH_SECONDS = 120,
	-- Gap between the three reads of one refresh.
	READ_SPACING_SECONDS = 2,
	-- How long a looked-up display name is reused before it's fetched again.
	NAME_CACHE_SECONDS = 1800,
	WRITE_ATTEMPTS = 3,
	WRITE_BACKOFF_SECONDS = 2,
	-- A Wins score above the snapshot's runsPlayed is impossible and isn't submitted.
	RUNS_PLAYED_FIELD = "runsPlayed",
	WINS_KEY = "Wins",
	BOARD = table.freeze({
		-- The boards are the models under Workspace.GameMap whose SURFACE_PART holds a
		-- SurfaceGui. An ATTRIBUTE naming a board key pins a model; without any, the
		-- boards take BOARDS order from left to right (+X).
		CONTAINER_NAME = "GameMap",
		SURFACE_PART_NAME = "Part",
		ATTRIBUTE = "Leaderboard",
	}),
	TEXT = table.freeze({
		LOADING = "Loading...",
		EMPTY = "No runs yet",
		UNKNOWN_NAME_FORMAT = "@%d",
		RANK_FORMAT = "#%d",
	}),
	THUMBNAIL_FORMAT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150",
	-- Each row of the artist's template gets this attribute (1 = top) to style the podium.
	RANK_ATTRIBUTE = "Rank",
	-- A board template may hold its own row for a position (Row1TemplateF for the top row,
	-- and so on) beside RowTemplateF, which every other row uses
	-- (tools/ui/build-leaderboard-ui.luau has gold, silver and bronze ones).
	RANK_TEMPLATE_FORMAT = "Row%dTemplateF",
	-- Studio only: a Workspace attribute that fills the boards with sample rows, so the
	-- layout can be checked without live data. Row values fall from the board's top value.
	STUDIO_FIXTURE = table.freeze({
		ATTRIBUTE = "StudioLeaderboardFixture",
		USER_ID = 1,
		NAME_FORMAT = "Sample Player %d",
		TOP_VALUES = table.freeze({ Wins = 48, BestDay = 162, Kills = 98765 } :: { [string]: number }),
	}),
	-- The plain layout code builds until the artist's board template ships
	-- (TitleT, RowsF.RowTemplateF with RankT, AvatarI, NameT, ValueT, and StatusT).
	STAND_IN = table.freeze({
		NAME = "LeaderboardStandIn",
		-- The stand-in doesn't scroll, so it draws only the first rows.
		MAX_ROWS = 10,
		PADDING_SCALE = 0.04,
		TITLE_HEIGHT_SCALE = 0.13,
		ROW_GAP_SCALE = 0.006,
		AVATAR_WIDTH_SCALE = 0.07,
		RANK_WIDTH_SCALE = 0.08,
		VALUE_WIDTH_SCALE = 0.26,
		TEXT_COLOR = Color3.fromRGB(240, 244, 250),
		STROKE_COLOR = Color3.fromRGB(10, 14, 22),
		STROKE_THICKNESS = 2,
		ROW_COLOR = Color3.fromRGB(255, 255, 255),
		ROW_TRANSPARENCY = 0.93,
		-- Ranks 1-3.
		PODIUM_COLORS = table.freeze({
			Color3.fromRGB(255, 205, 60),
			Color3.fromRGB(205, 215, 230),
			Color3.fromRGB(225, 150, 90),
		}),
		-- The placeholder sign's font.
		FONT_FAMILY = "rbxassetid://12187365364",
		FONT_WEIGHT = Enum.FontWeight.Bold,
		CORNER_SCALE = 0.2,
		-- Gap between the avatar and the name, as a share of the row width.
		NAME_GAP_SCALE = 0.02,
		STATUS_SIZE = table.freeze({ WIDTH_SCALE = 0.8, HEIGHT_SCALE = 0.12 }),
	}),
})
