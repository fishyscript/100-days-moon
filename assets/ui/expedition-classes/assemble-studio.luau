--!strict
-- Edit-mode instance assembly only; this file is not a runtime script.
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local Selection = game:GetService("Selection")
local History = game:GetService("ChangeHistoryService")
assert(game.PlaceId == 110046129315072, "This assembly targets UI for moon.")
local folder = workspace:FindFirstChild("LobbyInteractables")
assert(folder, "Expected LobbyInteractables")
assert(not folder:FindFirstChild("ExpeditionClassMenu"), "Class panel already exists; inspect before updating.")
assert(not StarterGui:FindFirstChild("ExpeditionClassesUI"), "Class GUI already exists; inspect before updating.")
local data = HttpService:JSONDecode([==[{"assets":{"panel_chrome":"rbxassetid://122991654070914","row_default":"rbxassetid://83093630779551","row_hover":"rbxassetid://91108385794258","row_selected":"rbxassetid://128943060585206","row_disabled":"rbxassetid://77482492758647","icon_astronaut":"rbxassetid://125816420876080","icon_medic":"rbxassetid://71862569603413","icon_prospector":"rbxassetid://71585335072653","icon_engineer":"rbxassetid://109029590135144","icon_scout":"rbxassetid://88027720770870","icon_security":"rbxassetid://94172988287886","icon_stardust":"rbxassetid://97717446329443","stat_empty":"rbxassetid://103026079292239","stat_fill":"rbxassetid://80731637072745","action":"rbxassetid://134362344739390","icon_medkit":"rbxassetid://71862569603413"},"nativeText":[{"nodeId":"4:22","name":"Eyebrow","text":"LUNAR OPERATIONS","x":68,"y":40,"width":135,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"4:23","name":"Title","text":"EXPEDITION CLASSES","x":68,"y":62,"width":413,"height":63,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":46,"lineHeight":{"unit":"PIXELS","value":63}},{"nodeId":"4:24","name":"Subtitle","text":"CHOOSE YOUR ROLE  /  SURVIVE TOGETHER","x":68,"y":128,"width":312,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"4:29","name":"Balance label","text":"YOUR RESOURCES","x":1008,"y":83,"width":181,"height":15,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":11,"lineHeight":{"unit":"PIXELS","value":15}},{"nodeId":"4:30","name":"Currency name","text":"StarDust","x":1008,"y":108,"width":85,"height":21,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":15,"lineHeight":{"unit":"PIXELS","value":21}},{"nodeId":"4:31","name":"Balance value","text":"1,250","x":1102,"y":104,"width":85,"height":29,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":21,"lineHeight":{"unit":"PIXELS","value":29}},{"nodeId":"4:32","name":"Close / tap target","text":"×","x":1223,"y":22,"width":38,"height":41,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":30,"lineHeight":{"unit":"PIXELS","value":41}},{"nodeId":"I7:3;6:10","name":"Class name","text":"ASTRONAUT","x":148,"y":291.5,"width":130,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:3;6:11","name":"Class role","text":"GENERAL OPERATIONS","x":148,"y":328.5,"width":141,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:3;6:12","name":"Class index","text":"01","x":418,"y":310.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"I7:20;6:36","name":"Class name","text":"MEDIC","x":148,"y":399.5,"width":67,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:20;6:37","name":"Class role","text":"FIELD SUPPORT","x":148,"y":436.5,"width":102,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:20;6:38","name":"Class index","text":"02","x":418,"y":418.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"I7:38;6:10","name":"Class name","text":"PROSPECTOR","x":148,"y":507.5,"width":140,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:38;6:11","name":"Class role","text":"RESOURCE SPECIALIST","x":148,"y":544.5,"width":149,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:38;6:12","name":"Class index","text":"03","x":418,"y":526.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"I7:52;6:10","name":"Class name","text":"ENGINEER","x":148,"y":615.5,"width":103,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:52;6:11","name":"Class role","text":"BASE CONSTRUCTION","x":148,"y":652.5,"width":133,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:52;6:12","name":"Class index","text":"04","x":418,"y":634.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"I7:66;6:10","name":"Class name","text":"SCOUT","x":148,"y":723.5,"width":71,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:66;6:11","name":"Class role","text":"RECONNAISSANCE","x":148,"y":760.5,"width":110,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:66;6:12","name":"Class index","text":"05","x":418,"y":742.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"I7:83;6:10","name":"Class name","text":"SECURITY","x":148,"y":831.5,"width":102,"height":34,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"I7:83;6:11","name":"Class role","text":"AREA DEFENSE","x":148,"y":868.5,"width":94,"height":18,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"I7:83;6:12","name":"Class index","text":"06","x":418,"y":850.5,"width":17,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"7:97","name":"Class list label","text":"AVAILABLE CLASSES","x":54,"y":229,"width":300,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"7:98","name":"Class count","text":"06","x":431,"y":229,"width":31,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"7:100","name":"Version","text":"OUTPOST SYSTEMS v1.0","x":50,"y":963,"width":145,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"7:101","name":"Registry","text":"CLASS REGISTRY  /  LUNAR OPERATIONS","x":50,"y":983,"width":253,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"9:79","name":"Section title","text":"CLASS DETAILS","x":532,"y":230,"width":220,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:81","name":"Selection label","text":"SELECTED","x":1093,"y":230,"width":130,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:88","name":"Class name","text":"MEDIC","x":650,"y":286,"width":91,"height":46,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":34,"lineHeight":{"unit":"PIXELS","value":46}},{"nodeId":"9:89","name":"Class role","text":"FIELD SUPPORT SPECIALIST","x":650,"y":337,"width":231,"height":22,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":16,"lineHeight":{"unit":"PIXELS","value":22}},{"nodeId":"9:90","name":"Class quote","text":"\"KEEP OTHERS ON THE SURFACE.\"","x":650,"y":364,"width":262,"height":21,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":15,"lineHeight":{"unit":"PIXELS","value":21}},{"nodeId":"9:91","name":"Description","text":"Trained in emergency response and life support. The Medic keeps the crew operational through critical situations, providing healing, stabilization, and medical supplies.","x":532,"y":405,"width":684,"height":75,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":18,"lineHeight":{"unit":"PIXELS","value":25}},{"nodeId":"9:92","name":"Attribute heading","text":"CLASS ATTRIBUTES","x":532,"y":523,"width":450,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:95","name":"Stat label","text":"SURVIVABILITY","x":575,"y":570,"width":230,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:121","name":"Stat value","text":"08","x":1180,"y":565,"width":42,"height":27,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":20,"lineHeight":{"unit":"PIXELS","value":27}},{"nodeId":"9:125","name":"Stat label","text":"MOBILITY","x":575,"y":613,"width":230,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:151","name":"Stat value","text":"06","x":1180,"y":608,"width":42,"height":27,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":20,"lineHeight":{"unit":"PIXELS","value":27}},{"nodeId":"9:155","name":"Stat label","text":"COMBAT","x":575,"y":656,"width":230,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:181","name":"Stat value","text":"04","x":1180,"y":651,"width":42,"height":27,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":20,"lineHeight":{"unit":"PIXELS","value":27}},{"nodeId":"9:185","name":"Stat label","text":"UTILITY","x":575,"y":699,"width":230,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:211","name":"Stat value","text":"08","x":1180,"y":694,"width":42,"height":27,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":20,"lineHeight":{"unit":"PIXELS","value":27}},{"nodeId":"9:215","name":"Stat label","text":"RESOURCE EFFICIENCY","x":575,"y":742,"width":230,"height":19,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":14,"lineHeight":{"unit":"PIXELS","value":19}},{"nodeId":"9:241","name":"Stat value","text":"06","x":1180,"y":737,"width":42,"height":27,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":20,"lineHeight":{"unit":"PIXELS","value":27}},{"nodeId":"9:245","name":"Starting item label","text":"STARTING ITEM","x":548,"y":803,"width":310,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"9:249","name":"Starting item name","text":"MED KIT","x":614,"y":831,"width":236,"height":25,"font":{"family":"Roboto","style":"Condensed Bold","variationSettings":{"wght":700,"wdth":75}},"fontSize":18,"lineHeight":{"unit":"PIXELS","value":25}},{"nodeId":"9:250","name":"Starting item description","text":"Restores health to you\nor nearby teammates.","x":614,"y":856,"width":262,"height":36,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":13,"lineHeight":{"unit":"PIXELS","value":18}},{"nodeId":"9:251","name":"Class status label","text":"CLASS STATUS","x":924,"y":803,"width":255,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"9:256","name":"Class price","text":"500","x":986,"y":831,"width":160,"height":34,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}},{"nodeId":"9:257","name":"Currency","text":"StarDust","x":986,"y":865,"width":160,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"9:258","name":"Status","text":"UNLOCK TO PLAY","x":986,"y":880,"width":196,"height":17,"font":{"family":"Roboto Mono","style":"Regular","variationSettings":{"wght":400}},"fontSize":12,"lineHeight":{"unit":"PIXELS","value":17}},{"nodeId":"9:264","name":"Button label","text":"UNLOCK CLASS","x":667,"y":928,"width":346,"height":37,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":27,"lineHeight":{"unit":"PIXELS","value":37}},{"nodeId":"9:270","name":"Button price","text":"500","x":1122,"y":929,"width":85,"height":34,"font":{"family":"Roboto Mono","style":"Medium","variationSettings":{"wght":500}},"fontSize":25,"lineHeight":{"unit":"PIXELS","value":34}}]}]==])
local images = data.assets
local cyan = Color3.fromRGB(69,229,255)
local ice = Color3.fromRGB(237,247,255)
local muted = Color3.fromRGB(162,194,214)
local model = Instance.new("Model")
model.Name = "ExpeditionClassMenu"
local gui = Instance.new("SurfaceGui")
gui.Name = "ExpeditionClassesUI"
local recording = History:TryBeginRecording("AssembleExpeditionClassMenu", "Create Expedition Classes PNG SurfaceGui")
local result
local ok, err = pcall(function()
 local panel = Instance.new("Part")
 panel.Name = "DisplayPlane"
 panel.Size = Vector3.new(20,16,0.2)
 local neighbor = folder.MaterialHologram.DisplayPlane
 panel.CFrame = neighbor.CFrame * CFrame.new(34,0,0)
 panel.Anchored = true
 panel.CanCollide = false
 panel.CanTouch = false
 panel.CanQuery = true -- SurfaceGui buttons require a queryable Adornee.
 panel.Transparency = 1
 panel.CastShadow = false
 panel.Parent = model
 model.PrimaryPart = panel
 model:SetAttribute("DesignCanvas", Vector2.new(1280,1024))
 model:SetAttribute("ArtworkVersion", "ExpeditionClasses_Desktop_v1")
 model:SetAttribute("DesignSource", "https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU?node-id=3-36")
 gui.Adornee = panel
 gui.Face = Enum.NormalId.Front
 gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
 gui.CanvasSize = Vector2.new(1280,1024)
 gui.LightInfluence = 0
 gui.AlwaysOnTop = false
 gui.Brightness = 1
 gui.MaxDistance = 90
 gui.Active = true
 gui.ResetOnSpawn = false
 gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
 gui.ClipsDescendants = true
 gui:SetAttribute("SelectedClassId", "Medic")
 gui:SetAttribute("SampleContent", true)
 gui:SetAttribute("ControllerWired", false)
 gui:SetAttribute("ParallaxWired", false)
 gui:SetAttribute("ArtworkVersion", "ExpeditionClasses_Desktop_v1")
 local function rect(class, name, parent, x,y,w,h,z)
  local n = Instance.new(class)
  n.Name = name
  n.BackgroundTransparency = 1
  n.BorderSizePixel = 0
  n.Position = UDim2.fromOffset(x,y)
  n.Size = UDim2.fromOffset(w,h)
  n.ZIndex = z or 2
  n.Parent = parent
  return n
 end
 local function picture(class, name, parent, key,x,y,w,h,z)
  local n = rect(class,name,parent,x,y,w,h,z)
  n.Image = assert(images[key], key)
  n.ImageColor3 = Color3.new(1,1,1)
  n.ScaleType = string.sub(key,1,5) == "icon_" and Enum.ScaleType.Fit or Enum.ScaleType.Stretch
  n:SetAttribute("AssetKey", key)
  if n:IsA("GuiButton") then n.AutoButtonColor = false; n.Active = true; n.Selectable = true end
  return n
 end
 local root = rect("Frame","Root",gui,0,0,1280,1024,1)
 root.ClipsDescendants = true
 picture("ImageLabel","PanelChrome",root,"panel_chrome",0,0,1280,1024,1)
 local header = rect("Frame","Header",root,0,0,1280,184,2)
 local classList = rect("Frame","ClassList",root,52,229,410,679,2)
 local details = rect("Frame","ClassDetails",root,532,230,690,672,2)
 local footer = rect("Frame","Footer",root,0,949,482,75,2)
 local startingItem = rect("Frame","StartingItem",details,0,562,360,110,2)
 local status = rect("Frame","ClassStatus",details,376,562,314,110,2)
 local action = picture("ImageButton","PrimaryAction",root,"action",532,910,690,72,2)
 action:SetAttribute("Action", "UnlockClass")
 action:SetAttribute("ClassId", "Medic")
 action:SetAttribute("DisplayedCost", 500)
 picture("ImageLabel","CurrencyIcon",header,"icon_stardust",949,92,40,40,3)
 local marker = rect("Frame","SelectedMarker",details,538,6,9,9,3)
 marker.BackgroundTransparency = 0; marker.BackgroundColor3 = cyan
 local tile = rect("Frame","HeroIconTile",details,0,56,94,94,3)
 tile.BackgroundTransparency = 0; tile.BackgroundColor3 = Color3.fromRGB(4,24,39)
 local stroke = Instance.new("UIStroke")
 stroke.Color = cyan; stroke.Thickness = 1; stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; stroke.Parent = tile
 picture("ImageLabel","ClassIcon",tile,"icon_medic",17,17,60,60,4)
 picture("ImageLabel","ItemIcon",startingItem,"icon_medkit",16,41,54,54,3)
 picture("ImageLabel","CurrencyIcon",status,"icon_stardust",17,44,46,46,3)
 picture("ImageLabel","CurrencyIcon",action,"icon_stardust",540,19,34,34,3)
 local separator = rect("Frame","PriceDivider",action,502,15,1,42,3)
 separator.BackgroundTransparency = 0; separator.BackgroundColor3 = cyan
 local ids = {"Astronaut","Medic","Prospector","Engineer","Scout","Security"}
 local rows = {}
 for i,id in ids do
  local selected = id == "Medic"
  local row = picture("ImageButton",id,classList,selected and "row_selected" or "row_default",0,43+(i-1)*108,410,96,3)
  row.LayoutOrder = i
  row.HoverImage = selected and images.row_selected or images.row_hover
  row.PressedImage = images.row_selected
  row:SetAttribute("ClassId",id)
  row:SetAttribute("VisualState",selected and "Selected" or "Default")
  row:SetAttribute("DefaultImage",images.row_default)
  row:SetAttribute("HoverImage",images.row_hover)
  row:SetAttribute("SelectedImage",images.row_selected)
  row:SetAttribute("DisabledImage",images.row_disabled)
  picture("ImageLabel","Icon",row,"icon_"..string.lower(id),16,16,64,64,4)
  rows[i] = row
 end
 local statNames = {"Survivability","Mobility","Combat","Utility","ResourceEfficiency"}
 local statValues = {8,6,4,8,6}
 local stats = {}
 for i,name in statNames do
  local stat = rect("Frame",name,details,0,335+(i-1)*43,690,43,2)
  stat:SetAttribute("Value",statValues[i]); stat:SetAttribute("Maximum",10)
  picture("ImageLabel","Track",stat,"stat_empty",286,11,330,14,3)
  local clip = rect("Frame","FillClip",stat,286,11,330*statValues[i]/10,14,4)
  clip.ClipsDescendants = true
  picture("ImageLabel","Fill",clip,"stat_fill",0,0,330,14,4)
  stats[i] = stat
 end
 local fontMono = Font.fromEnum(Enum.Font.RobotoMono).Family
 local fontCondensed = Font.fromEnum(Enum.Font.RobotoCondensed).Family
 local textCount = 0
 for _,t in data.nativeText do
  local parent, ox, oy = root, 0, 0
  local name = string.gsub(t.name, "[^%w]", "")
  local color = ice
  if t.y < 184 then parent,ox,oy = header,0,0
  elseif t.x < 500 and (t.name=="Class name" or t.name=="Class role" or t.name=="Class index") then
   local i = math.floor((t.y-272)/108)+1
   parent,ox,oy = rows[i],52,272+(i-1)*108
   if i == 2 and t.name ~= "Class role" then color = cyan end
  elseif t.x < 500 and t.y < 949 then parent,ox,oy=classList,52,229
  elseif t.x < 500 then parent,ox,oy=footer,0,949
  elseif t.name=="Button label" or t.name=="Button price" then parent,ox,oy=action,532,910
  elseif t.name=="Stat label" or t.name=="Stat value" then
   local i=math.floor((t.y-565)/43)+1
   parent,ox,oy=stats[i],532,565+(i-1)*43
  elseif string.sub(t.name,1,13)=="Starting item" then parent,ox,oy=startingItem,532,792
  elseif t.y>=792 and t.y<910 then parent,ox,oy=status,908,792
  else parent,ox,oy=details,532,230 end
  local mutedNames = {Subtitle=true,["Balance label"]=true,["Class role"]=true,["Class quote"]=true,["Class list label"]=true,["Class count"]=true,Version=true,Registry=true,["Attribute heading"]=true,["Stat label"]=true,["Starting item label"]=true,["Starting item description"]=true,["Class status label"]=true,Currency=true,Status=true}
  local cyanNames = {Eyebrow=true,["Balance value"]=true,["Selection label"]=true,["Class price"]=true,["Button label"]=true,["Button price"]=true}
  if mutedNames[t.name] then color=muted elseif cyanNames[t.name] then color=cyan end
  local close = t.name=="Close / tap target"
  local label = rect(close and "TextButton" or "TextLabel",close and "CloseButton" or name,parent,t.x-ox,t.y-oy,math.min(t.width+10,1280-t.x),t.height,5)
  label.Text = t.text
  label.TextColor3 = color
  -- Roblox fonts use different nominal size metrics than Figma's em size.
  label.TextSize = t.fontSize * (t.font.family == "Roboto Mono" and 1.26 or 1.16)
  label.TextScaled = false
  label.TextWrapped = t.name=="Description" or t.name=="Starting item description"
  label.TextTruncate = Enum.TextTruncate.None
  label.RichText = false
  label.TextXAlignment = Enum.TextXAlignment.Left
  label.TextYAlignment = Enum.TextYAlignment.Center
  label.FontFace = Font.new(t.font.family=="Roboto Mono" and fontMono or fontCondensed,t.font.style=="Condensed Bold" and Enum.FontWeight.Bold or t.font.style=="Medium" and Enum.FontWeight.Medium or Enum.FontWeight.Regular)
  label.LineHeight = t.lineHeight.value/label.TextSize
  label:SetAttribute("FigmaNodeId",t.nodeId)
  if close then
   label.Position=UDim2.fromOffset(1216,16); label.Size=UDim2.fromOffset(52,52)
   label.TextXAlignment=Enum.TextXAlignment.Center; label.AutoButtonColor=true
   label.Active=true; label.Selectable=true; label:SetAttribute("Action","Close")
  end
  textCount += 1
 end
 model.Parent = folder
 gui.Parent = StarterGui
 Selection:Set({model})
 local camera = workspace.CurrentCamera
 camera.CFrame = CFrame.lookAt(panel.Position + panel.CFrame.LookVector*15, panel.Position)
 camera.Focus = CFrame.new(panel.Position)
 result = {model=model:GetFullName(),part=panel:GetFullName(),gui=gui:GetFullName(),partSize={20,16,0.2},canvas={1280,1024},partCFrame={panel.CFrame:GetComponents()},nativeTextCount=textCount,totalGuiDescendants=#gui:GetDescendants(),scriptCount=0}
end)
if not ok then model:Destroy(); gui:Destroy(); if recording then History:FinishRecording(recording,Enum.FinishRecordingOperation.Cancel) end; error(err) end
if recording then History:FinishRecording(recording,Enum.FinishRecordingOperation.Commit) end
return HttpService:JSONEncode(result)
