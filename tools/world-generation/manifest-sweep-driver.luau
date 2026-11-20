-- Driver for the offline manifest sweep (manifest-sweep.mjs). Builds and validates real
-- manifests with the real builder and validator, then prints one JSON-like line per case.
-- `sweepInput` (seeds, party sizes, raid-direction offset, POI asset specs) is set by the runner.
local Vector2 = harness.Vector2
local CFrame = harness.CFrame
local require = harness.require

local GameConfig = require("GameConfig")
-- Time the Crashed Probe's placement (context and search) inside each build.
local probeSeconds = 0
local probeReport: any = nil
local probeDiagnosis: any = nil
-- Two searches in one build: the decor-first fallback ran (placed after the decor).
local probeFindCalls = 0
local okPlacement, realPlacement = pcall(require, "CrashedProbePlacement")
if okPlacement then
	harness.cache.CrashedProbePlacement = setmetatable({
		BuildContext = function(...)
			local startedAt = os.clock()
			local context = realPlacement.BuildContext(...)
			probeSeconds += os.clock() - startedAt
			return context
		end,
		Find = function(context, surface)
			local startedAt = os.clock()
			probeFindCalls += 1
			local site, report = realPlacement.Find(context, surface)
			probeSeconds += os.clock() - startedAt
			probeReport = report
			if sweepInput.diagnose then
				-- Which single rule alone blocks each candidate (diagnostics only, not timed).
				local soleBlockers = {}
				local passing = 0
				for _, candidate in
					realPlacement.GetCandidates(context.worldSeed, context.center, context.footprintRadius)
				do
					local failing = {}
					local routeDistance, route =
						realPlacement.GetRouteDistance(context.routes, candidate.x, candidate.z)
					if
						route ~= nil
						and routeDistance
							< context.footprintRadius + route.widthStuds * 0.5 + GameConfig.CRASHED_PROBE.PLACEMENT.ROUTE_MARGIN_STUDS
					then
						failing.RaidRoute = true
					end
					for _, entry in context.segments do
						local seg = entry.segment
						local dx, dz = seg.bx - seg.ax, seg.bz - seg.az
						local len2 = dx * dx + dz * dz
						local t = if len2 <= 0
							then 0
							else math.clamp(
								((candidate.x - seg.ax) * dx + (candidate.z - seg.az) * dz) / len2,
								0,
								1
							)
						local px, pz = seg.ax + dx * t, seg.az + dz * t
						if
							math.sqrt((candidate.x - px) ^ 2 + (candidate.z - pz) ^ 2)
							< context.footprintRadius + entry.clearance + (entry.margin or 0)
						then
							failing[seg.kind] = true
						end
					end
					for _, circle in context.circles do
						if
							math.sqrt((candidate.x - circle.x) ^ 2 + (candidate.z - circle.z) ^ 2)
							< circle.radius + context.footprintRadius
						then
							failing[circle.kind] = true
						end
					end
					local count, only = 0, nil
					for kind in failing do
						count += 1
						only = kind
					end
					if count == 0 then
						passing += 1
					elseif count == 1 then
						soleBlockers[only] = (soleBlockers[only] or 0) + 1
					end
				end
				probeDiagnosis = { passing = passing, soleBlockers = soleBlockers }
			end
			return site, report
		end,
	}, { __index = realPlacement })
end
local Builder = require("WorldManifestBuilderV3")
local Validator = require("MapGenerationValidator")
local POIContentValidator = require("POIContentValidator")
local TerrainHeightmap = require("TerrainHeightmap")
local POIS = GameConfig.POIS

local function makeAssets(): ({ [string]: { any } }, { [string]: any })
	local assetsByPOIId = {}
	for _, site in sweepInput.sites do
		local socketNamesByFolder = {}
		local socketLocalCFramesByFolder = {}
		for _, folderName in GameConfig.MAP_GENERATION.ASSETS.SOCKET_FOLDER_NAMES do
			socketNamesByFolder[folderName] = {}
			socketLocalCFramesByFolder[folderName] = {}
		end
		for folderName, sockets in site.sockets do
			if socketNamesByFolder[folderName] == nil then
				continue
			end
			for _, socket in sockets do
				table.insert(socketNamesByFolder[folderName], socket.name)
				socketLocalCFramesByFolder[folderName][socket.name] = CFrame.new(
					socket.position[1],
					socket.position[2],
					socket.position[3]
				) * CFrame.Angles(0, math.rad(socket.yawDegrees or 0), 0)
			end
			table.sort(socketNamesByFolder[folderName])
		end
		local footprintSize = Vector2.new(site.footprint[1], site.footprint[2])
		assetsByPOIId[site.poiId] = {
			{
				poiId = site.poiId,
				variantId = site.variantId,
				assetName = `{site.poiId}_{site.variantId}`,
				footprintSize = footprintSize,
				footprintRadius = footprintSize.Magnitude * 0.5,
				socketNamesByFolder = socketNamesByFolder,
				socketLocalCFramesByFolder = socketLocalCFramesByFolder,
			},
		}
	end
	if sweepInput.extraAssets ~= nil then
		for poiId, metadata in sweepInput.extraAssets() do
			assetsByPOIId[poiId] = { metadata }
		end
	end
	return assetsByPOIId, { assetsByPOIId = assetsByPOIId, templatesByAssetName = {} }
end

local function raidDirections(offsetDegrees: number): { any }
	local directions = {}
	for index = 0, GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT - 1 do
		local angle = math.rad(offsetDegrees + index * 360 / GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT)
		table.insert(directions, Vector2.new(math.cos(angle), math.sin(angle)))
	end
	-- MapGenerationValidator.ResolveWorld sorts markers by angle.
	table.sort(directions, function(a, b)
		return math.atan2(a.Y, a.X) < math.atan2(b.Y, b.X)
	end)
	return directions
end

local function jsonString(value: string): string
	local escaped = (string.gsub(value, "\\", "\\\\"))
	escaped = (string.gsub(escaped, '"', '\\"'))
	escaped = (string.gsub(escaped, "%c", " "))
	return '"' .. escaped .. '"'
end

Validator.ValidateConfig()
local assetsByPOIId, registry = makeAssets()
local center = Vector2.new(sweepInput.centerX or 0, sweepInput.centerZ or 0)
local directions = raidDirections(sweepInput.raidOffsetDegrees or 0)
for _, seed in sweepInput.seeds do
	for _, partySize in sweepInput.partySizes do
		local fields: { string } = { `"seed":{seed}`, `"partySize":{partySize}` }
		-- MapGenerationSystem shares base terrain across the builder and the validator.
		TerrainHeightmap.BeginBaseCache()
		probeSeconds = 0
		probeReport = nil
		probeDiagnosis = nil
		probeFindCalls = 0
		-- The builder's Crashed Probe test hook: its plan, allocation checks and decor builds.
		local probePlan = "none"
		local allocationChecks = 0
		local decorBuilds = 0
		local buildStartedAt = os.clock()
		local okBuild, manifestOrError = pcall(Builder.Build, {
			worldSeed = seed,
			center = center,
			assetsByPOIId = assetsByPOIId,
			raidDirections = directions,
			partySize = partySize,
			campRingObserver = function(event: string, detail: string?)
				if event == "Plan" then
					probePlan = detail or "none"
				elseif event == "AllocationChecks" then
					allocationChecks = tonumber(detail) or 0
				elseif event == "DecorBuild" then
					decorBuilds += 1
				end
			end,
		})
		table.insert(
			fields,
			`"probePlan":"{probePlan}","allocationChecks":{allocationChecks},"decorBuilds":{decorBuilds}`
		)
		table.insert(fields, `"buildSeconds":{os.clock() - buildStartedAt}`)
		if probeDiagnosis ~= nil then
			local parts = {}
			for kind, count in probeDiagnosis.soleBlockers do
				table.insert(parts, `"{kind}":{count}`)
			end
			table.insert(
				fields,
				`"probeGeometryPassing":{probeDiagnosis.passing},"probeSoleBlockers":\{{table.concat(parts, ",")}\}`
			)
		end
		if not okBuild then
			table.insert(fields, `"ok":false`)
			table.insert(fields, `"stage":"build"`)
			table.insert(fields, `"probeSearches":{probeFindCalls}`)
			if probeReport ~= nil then
				local parts = {}
				for reason, count in probeReport.rejections do
					table.insert(parts, `"{reason}":{count}`)
				end
				table.insert(fields, `"probeRejections":\{{table.concat(parts, ",")}\}`)
			end
			table.insert(fields, `"error":{jsonString(tostring(manifestOrError))}`)
		else
			local manifest = manifestOrError
			local probe = nil
			for _, poi in manifest.pois do
				if poi.poiId == "CrashedProbe" then
					probe = poi
				end
			end
			table.insert(fields, `"digest":"{manifest.digest}"`)
			table.insert(fields, `"poiCount":{#manifest.pois}`)
			table.insert(fields, `"resourceCount":{#manifest.resources}`)
			table.insert(fields, `"outcropCount":{#manifest.outcrops}`)
			if probe ~= nil then
				local distance = (Vector2.new(probe.x, probe.z) - center).Magnitude
				table.insert(
					fields,
					`"probe":\{"x":{probe.x},"z":{probe.z},"distance":{distance},"yaw":{probe.yawRadians}\}`
				)
			end
			-- The phase-2 sites: where they landed, on which host, and the smallest margin any cave
			-- operation keeps under SubsurfaceCarver's POI rule (operation radius + footprint radius
			-- + SUBSURFACE.POI_CLEARANCE_STUDS; the carver needs a margin of at least 0).
			local siteParts = {}
			for _, poi in manifest.pois do
				if poi.poiId == "LavaTube" or poi.poiId == "AlienNest" then
					local point = Vector2.new(poi.x, poi.z)
					local caveMargin = math.huge
					for _, cave in manifest.caves do
						for _, operation in cave.operations do
							-- The carver's box bound (conservative for a ball).
							local halfX, halfZ = operation.size.X * 0.5, operation.size.Z * 0.5
							local cosine = math.abs(math.cos(operation.yawRadians))
							local sine = math.abs(math.sin(operation.yawRadians))
							local extentX = halfX * cosine + halfZ * sine
							local extentZ = halfX * sine + halfZ * cosine
							local operationRadius = math.sqrt(extentX * extentX + extentZ * extentZ)
							local gap = (Vector2.new(operation.x, operation.z) - point).Magnitude
							caveMargin = math.min(
								caveMargin,
								gap
									- operationRadius
									- poi.footprintRadius
									- GameConfig.MAP_GENERATION.SUBSURFACE.POI_CLEARANCE_STUDS
							)
						end
					end
					local caveText = if caveMargin == math.huge then "null" else tostring(caveMargin)
					local distance = (point - center).Magnitude
					table.insert(
						siteParts,
						`"{poi.poiId}":\{"x":{poi.x},"z":{poi.z},"distance":{distance},"yaw":{poi.yawRadians},"formationId":"{poi.formationId}","caveMargin":{caveText}\}`
					)
				end
			end
			if #siteParts > 0 then
				table.insert(fields, `"sites":\{{table.concat(siteParts, ",")}\}`)
			end
			table.insert(fields, `"probeSeconds":{probeSeconds}`)
			table.insert(fields, `"probeSearches":{probeFindCalls}`)
			if probeReport ~= nil then
				table.insert(fields, `"probeRelaxed":{probeReport.relaxed == true}`)
			end
			if probeReport ~= nil then
				table.insert(
					fields,
					`"probeCandidates":{probeReport.candidates},"probeSurfaceChecks":{probeReport.surfaceChecks}`
				)
				local parts = {}
				for reason, count in probeReport.rejections do
					table.insert(parts, `"{reason}":{count}`)
				end
				table.insert(fields, `"probeRejections":\{{table.concat(parts, ",")}\}`)
			end
			local validateStartedAt = os.clock()
			local okValidate, validationError = pcall(function()
				POIContentValidator.ValidateManifest(manifest)
				local baseSampler = TerrainHeightmap.new(manifest, false, nil, false)
				local sampler = TerrainHeightmap.new(manifest, true)
				Validator.ValidateSampler(manifest, registry, baseSampler, sampler)
			end)
			table.insert(fields, `"validateSeconds":{os.clock() - validateStartedAt}`)
			table.insert(fields, `"ok":{okValidate}`)
			if not okValidate then
				table.insert(fields, `"stage":"validate"`)
				table.insert(fields, `"error":{jsonString(tostring(validationError))}`)
			end
		end
		TerrainHeightmap.EndBaseCache()
		print("CASE {" .. table.concat(fields, ",") .. "}")
	end
end
local _ = POIS
