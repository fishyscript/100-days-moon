--!strict

-- Fade the existing authored tree without changing its hierarchy or layout owner.
local OpeningHudReveal = {}

export type Fade = { SetAlpha: (number) -> () }

function OpeningHudReveal.Bind(root: GuiObject): Fade
	local values: { { instance: any, property: string, authored: number } } = {}
	local function capture(instance: Instance)
		local properties: { string } = {}
		if instance:IsA("GuiObject") then
			table.insert(properties, "BackgroundTransparency")
		end
		if instance:IsA("TextLabel") or instance:IsA("TextButton") then
			table.insert(properties, "TextTransparency")
			table.insert(properties, "TextStrokeTransparency")
		elseif instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
			table.insert(properties, "ImageTransparency")
		elseif instance:IsA("UIStroke") then
			table.insert(properties, "Transparency")
		end
		for _, property in properties do
			local object = instance :: any
			local key = `OpeningAuthored{property}`
			local authored = object:GetAttribute(key)
			if type(authored) ~= "number" then
				authored = object[property]
				object:SetAttribute(key, authored)
			end
			table.insert(values, { instance = object, property = property, authored = authored :: number })
		end
	end
	capture(root)
	for _, instance in root:GetDescendants() do
		capture(instance)
	end
	return {
		SetAlpha = function(alpha: number)
			for _, value in values do
				value.instance[value.property] = 1 - (1 - value.authored) * alpha
			end
		end,
	}
end

return table.freeze(OpeningHudReveal)
