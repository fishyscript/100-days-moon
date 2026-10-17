--!strict

local Rules = {}

function Rules.ShouldShowGeneratorUI(ready: any, cinematicActive: any, constructionCameraActive: any): boolean
	return ready == true and cinematicActive ~= true and constructionCameraActive ~= true
end

return table.freeze(Rules)
