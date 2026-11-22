--!strict

-- Server-only dev panel allowlist (docs/specs/dev-panel.md "Who gets it"). This file lives in
-- ServerScriptService, so clients never receive it. Keys are Roblox UserIds, not names: a name can
-- change, an id can't. skardev21's id was looked up on 2026-11-22 with
-- Players:GetUserIdFromNameAsync in Studio.

return table.freeze({
	ALLOWED_USER_IDS = table.freeze({
		[9868189322] = "skardev21",
	}) :: { [number]: string },
})
