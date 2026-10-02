--!strict

-- Captures only the prepared, untagged prototype's serializable visual contract.
local CaptureSnapshot = {}

local function encode(value: any): any
	local kind = typeof(value)
	if kind == "Vector3" then
		return { value.X, value.Y, value.Z }
	elseif kind == "Color3" then
		return { value.R, value.G, value.B }
	elseif kind == "Content" then
		assert(
			value.SourceType == Enum.ContentSourceType.None or value.SourceType == Enum.ContentSourceType.Uri,
			"Snapshot content must be an asset URI"
		)
		return value.Uri or ""
	elseif kind == "CFrame" then
		return { value:GetComponents() }
	elseif kind == "EnumItem" then
		return value.Name
	end
	assert(kind == "string" or kind == "number" or kind == "boolean", `Unsupported snapshot value {kind}`)
	return value
end

local function capture(instance: Instance): any
	local properties: any = { Archivable = instance.Archivable }
	local attributes: any = {}
	for name, value in instance:GetAttributes() do
		local kind = typeof(value)
		local tag = if kind == "string" then "String" elseif kind == "boolean" then "Bool" else "Float64"
		assert(kind == "string" or kind == "boolean" or kind == "number", `Unsupported attribute {name}`)
		attributes[name] = { [tag] = value }
	end
	if next(attributes) ~= nil then
		properties.Attributes = attributes
	end
	local names: { string } = {}
	if instance:IsA("Model") then
		properties.WorldPivot = encode(instance:GetPivot())
	elseif instance:IsA("BasePart") then
		names = {
			"Size",
			"CFrame",
			"PivotOffset",
			"Color",
			"Anchored",
			"CanCollide",
			"CanQuery",
			"CanTouch",
			"Transparency",
			"Material",
			"MaterialVariant",
			"Massless",
			"CastShadow",
			"CollisionGroup",
		}
		if instance:IsA("MeshPart") then
			local meshSize = instance.MeshSize
			assert(
				meshSize.X == meshSize.X
					and meshSize.Y == meshSize.Y
					and meshSize.Z == meshSize.Z
					and meshSize.X > 0
					and meshSize.Y > 0
					and meshSize.Z > 0
					and meshSize.X < math.huge
					and meshSize.Y < math.huge
					and meshSize.Z < math.huge,
				`{instance:GetFullName()} has invalid source MeshSize`
			)
			-- Rojo needs the imported mesh's original dimensions to preserve scale.
			properties.InitialSize = encode(meshSize)
			for _, name in { "MeshId", "TextureID", "DoubleSided", "RenderFidelity", "CollisionFidelity" } do
				table.insert(names, name)
			end
		else
			for _, name in { "Shape", "TopSurface", "BottomSurface" } do
				table.insert(names, name)
			end
		end
	elseif instance:IsA("SurfaceAppearance") then
		names = {
			"ColorMap",
			"NormalMap",
			"RoughnessMap",
			"MetalnessMap",
			"Color",
			"AlphaMode",
			"EmissiveMaskContent",
			"EmissiveStrength",
			"EmissiveTint",
		}
	else
		error(`Unexpected prototype instance {instance.ClassName}`)
	end
	for _, name in names do
		properties[name] = encode((instance :: any)[name])
	end
	local children = {}
	for _, child in instance:GetChildren() do
		table.insert(children, capture(child))
	end
	table.sort(children, function(a: any, b: any): boolean
		return a.Name < b.Name
	end)
	local result: any =
		{ Name = instance.Name, ClassName = instance.ClassName, Properties = properties, Children = children }
	if instance:IsA("Model") then
		assert(instance.PrimaryPart == instance:FindFirstChild("GameplayCollider"), "Wrong prototype primary part")
		result.primaryPartPath = "GameplayCollider"
	end
	return result
end

function CaptureSnapshot.Capture(folder: Folder, bundleSha256: string): any
	local entries = {}
	for _, model in folder:GetChildren() do
		assert(model:IsA("Model"), "Prepared folder contains a non-model")
		model:SetAttribute("LunarArtRevision", "organic-v4-prototype")
		model:SetAttribute("SourceBundleSha256", bundleSha256)
		table.insert(entries, { name = model.Name, instance = capture(model) })
	end
	table.sort(entries, function(a: any, b: any): boolean
		return a.name < b.name
	end)
	return { schemaVersion = 1, sourceBundleSha256 = bundleSha256, entries = entries }
end

return table.freeze(CaptureSnapshot)
