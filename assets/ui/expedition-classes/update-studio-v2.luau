--!strict
-- Edit-mode UI instance changes only. No runtime script Source is created or edited.
local HttpService = game:GetService("HttpService")
local History = game:GetService("ChangeHistoryService")
local gui = game:GetService("StarterGui"):FindFirstChild("ExpeditionClassesUI")
assert(game.PlaceId == 110046129315072, "Target must be UI for moon.")
assert(gui and gui:IsA("SurfaceGui"), "Expected ExpeditionClassesUI SurfaceGui.")
assert((gui:GetAttribute("LayoutRevision") or 1) < 2, "Revision 2 is already applied; inspect before changing.")
local root = gui:FindFirstChild("Root")
assert(root and root:FindFirstChild("ClassList") and root:FindFirstChild("PrimaryAction"), "Unexpected UI structure.")
local originalParent = gui.Parent
local backup = gui:Clone()
local recording = History:TryBeginRecording("ExpeditionClassMenuRevision2", "Add class scrolling, native stat bars and button variants")
local cyan = Color3.fromRGB(69,229,255)
local ice = Color3.fromRGB(237,247,255)
local muted = Color3.fromRGB(162,194,214)
local function frame(name, parent, x, y, w, h, z)
 local n = Instance.new("Frame")
 n.Name = name
 n.Position = UDim2.fromOffset(x,y)
 n.Size = UDim2.fromOffset(w,h)
 n.BackgroundTransparency = 1
 n.BorderSizePixel = 0
 n.ZIndex = z or 2
 n.Parent = parent
 return n
end
local function outline(parent, color, thickness)
 local n = Instance.new("UIStroke")
 n.Name = "Border"
 n.Color = color
 n.Thickness = thickness
 n.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
 n.Parent = parent
 return n
end
local ok, err = pcall(function()
 local section = root.ClassList
 section.Name = "ClassListSection"
 local viewport = frame("ListViewport",section,0,43,422,636,3)
 local viewportLayout = Instance.new("UIListLayout")
 viewportLayout.Name = "ViewportLayout"
 viewportLayout.FillDirection = Enum.FillDirection.Vertical
 viewportLayout.VerticalFlex = Enum.UIFlexAlignment.Fill
 viewportLayout.SortOrder = Enum.SortOrder.LayoutOrder
 viewportLayout.Parent = viewport
 local scroll = Instance.new("ScrollingFrame")
 scroll.Name = "ClassList"
 scroll.BackgroundTransparency = 1
 scroll.BorderSizePixel = 0
 scroll.Position = UDim2.fromOffset(0,0)
 scroll.Size = UDim2.fromOffset(422,0)
 scroll.AutomaticSize = Enum.AutomaticSize.Y
 scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
 scroll.CanvasSize = UDim2.fromOffset(0,0)
 scroll.CanvasPosition = Vector2.zero
 scroll.ScrollingDirection = Enum.ScrollingDirection.Y
 scroll.ScrollingEnabled = true
 scroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
 scroll.ScrollBarThickness = 4
 scroll.ScrollBarImageColor3 = cyan
 scroll.ScrollBarImageTransparency = 0.2
 scroll.VerticalScrollBarInset = Enum.ScrollBarInset.Always
 scroll.HorizontalScrollBarInset = Enum.ScrollBarInset.None
 scroll.Active = true
 scroll.ClipsDescendants = true
 scroll.ZIndex = 3
 scroll:SetAttribute("RowHeight",96)
 scroll:SetAttribute("RowGap",12)
 scroll:SetAttribute("MaximumViewportHeight",636)
 scroll.Parent = viewport
 -- Size constraints also cap automatic canvas height in Studio; flex shrink
 -- caps only the viewport while allowing the content canvas to keep growing.
 local shrink = Instance.new("UIFlexItem")
 shrink.Name = "ViewportShrink"
 shrink.FlexMode = Enum.UIFlexMode.Shrink
 shrink.Parent = scroll
 local list = Instance.new("UIListLayout")
 list.Name = "RowLayout"
 list.FillDirection = Enum.FillDirection.Vertical
 list.SortOrder = Enum.SortOrder.LayoutOrder
 list.HorizontalAlignment = Enum.HorizontalAlignment.Left
 list.VerticalAlignment = Enum.VerticalAlignment.Top
 list.Padding = UDim.new(0,12)
 list.HorizontalFlex = Enum.UIFlexAlignment.None
 list.VerticalFlex = Enum.UIFlexAlignment.None
 list.Parent = scroll
 for _,row in section:GetChildren() do
  if row:IsA("ImageButton") then
   local selected = row:GetAttribute("ClassId") == gui:GetAttribute("SelectedClassId")
   local contents = row:GetChildren()
   row.Position = UDim2.fromOffset(0,0)
   row.Size = UDim2.fromOffset(410,96)
   row.AutomaticSize = Enum.AutomaticSize.None
   row.Image = ""
   row.HoverImage = ""
   row.PressedImage = ""
   row.AutoButtonColor = false
   row:SetAttribute("AssetKey",nil)
   row:SetAttribute("VisualState",selected and "Selected" or "Unselected")
   row:SetAttribute("UnselectedImage",row:GetAttribute("DefaultImage"))
   local variants = frame("Variants",row,0,0,410,96,3)
   for _,stateName in {"Unselected","Selected"} do
    local state = frame(stateName,variants,0,0,410,96,3)
    state.Visible = (stateName == "Selected") == selected
    local background = Instance.new("ImageLabel")
    background.Name = "Background"
    background.Size = UDim2.fromScale(1,1)
    background.BackgroundTransparency = 1
    background.Image = row:GetAttribute(stateName.."Image")
    background.ZIndex = 3
    background.Parent = state
    for _,child in contents do
     if child:IsA("GuiObject") then
      local copy = child:Clone()
      if child.Name == "Classname" then copy.Name = "ClassName"; copy.TextColor3 = stateName=="Selected" and cyan or ice
      elseif child.Name == "Classrole" then copy.Name = "Role"; copy.TextColor3 = muted
      elseif child.Name == "Classindex" then copy.Name = "Index"; copy.TextColor3 = stateName=="Selected" and cyan or muted end
      copy.Active = false
      copy.Selectable = false
      copy.Parent = state
     end
    end
   end
   for _,child in contents do child:Destroy() end
   row.Parent = scroll
  end
 end
 local details = root.ClassDetails
 local stats = frame("Attributes",details,0,335,690,215,2)
 local statNames = {"Survivability","Mobility","Combat","Utility","ResourceEfficiency"}
 for i,name in statNames do
  local stat = details[name]
  stat.Position = UDim2.fromOffset(0,(i-1)*43)
  stat:SetAttribute("StatId",name)
  stat.Parent = stats
  stat.Statlabel.Name = "Label"
  stat.Statvalue.Name = "ValueLabel"
  stat.Track:Destroy()
  stat.FillClip:Destroy()
  local track = frame("Track",stat,286,11,330,14,3)
  track.ClipsDescendants = true
  track:SetAttribute("SegmentCount",10)
  track:SetAttribute("SegmentWidth",29)
  track:SetAttribute("SegmentGap",4)
  for segment=1,10 do
   local cell = frame(string.format("Segment%02d",segment),track,(segment-1)*33,0,29,14,3)
   cell.BackgroundColor3 = Color3.fromRGB(34,81,108)
   cell.BackgroundTransparency = 0
  end
  local fillClip = frame("FillClip",track,0,0,0,14,4)
  fillClip.Size = UDim2.fromScale(math.clamp(stat:GetAttribute("Value")/stat:GetAttribute("Maximum"),0,1),1)
  fillClip.ClipsDescendants = true
  local fill = frame("Fill",fillClip,0,0,330,14,4)
  for segment=1,10 do
   local cell = frame(string.format("Segment%02d",segment),fill,(segment-1)*33,0,29,14,4)
   cell.BackgroundColor3 = cyan
   cell.BackgroundTransparency = 0
  end
 end
 local action = root.PrimaryAction
 local oldChildren = action:GetChildren()
 local oldImage = action.Image
 local slot = frame("ActionSlot",root,532,908,690,84,2)
 slot.ClipsDescendants = false
 slot:SetAttribute("VerticalPadding",12)
 action.Parent = slot
 action.AnchorPoint = Vector2.new(0.5,0.5)
 action.Position = UDim2.fromScale(0.5,0.5)
 action.Size = UDim2.fromOffset(690,60)
 action.ClipsDescendants = false
 action.Image = ""
 action.HoverImage = ""
 action.PressedImage = ""
 action.AutoButtonColor = false
 action:SetAttribute("AssetKey",nil)
 action:SetAttribute("VisualState","Affordable")
 local scale = Instance.new("UIScale")
 scale.Name = "ClickScale"
 scale.Scale = 1
 scale.Parent = action
 local actionVariants = frame("Variants",action,0,0,690,60,2)
 local affordable = frame("Affordable",actionVariants,0,0,690,60,2)
 local blue = Instance.new("ImageLabel")
 blue.Name = "Background"
 blue.BackgroundTransparency = 1
 blue.Size = UDim2.fromScale(1,1)
 blue.Image = oldImage
 blue.ZIndex = 2
 blue.Parent = affordable
 for _,child in oldChildren do
  if child:IsA("GuiObject") then
   child.Position = UDim2.fromOffset(child.Position.X.Offset,(60-child.Size.Y.Offset)/2)
   if child.Name == "Buttonlabel" then child.Name = "Label"
   elseif child.Name == "Buttonprice" then child.Name = "Price" end
   child.Parent = affordable
  end
 end
 local unavailable = frame("Unaffordable",actionVariants,0,0,690,60,2)
 unavailable.Visible = false
 unavailable.BackgroundTransparency = 0
 unavailable.BackgroundColor3 = Color3.fromRGB(42,47,53)
 unavailable:SetAttribute("InputEnabled",false)
 outline(unavailable,Color3.fromRGB(111,119,128),2)
 for _,child in affordable:GetChildren() do
  if child:IsA("TextLabel") or child.Name=="PriceDivider" then
   local copy = child:Clone()
   if copy:IsA("TextLabel") then copy.TextColor3=Color3.fromRGB(157,164,173)
   else copy.BackgroundColor3=Color3.fromRGB(111,119,128) end
   copy.Parent=unavailable
  end
 end
 local currency = frame("CurrencyIcon",unavailable,540,13,34,34,3)
 for _,diamond in {{22,2},{12,1.5}} do
  local d=frame(diamond[1]==22 and "OuterDiamond" or "InnerDiamond",currency,(34-diamond[1])/2,(34-diamond[1])/2,diamond[1],diamond[1],3)
  d.Rotation=45
  outline(d,Color3.fromRGB(157,164,173),diamond[2])
 end
 gui:SetAttribute("LayoutRevision",2)
 gui:SetAttribute("ControllerWired",false)
end)
if not ok then
 gui:Destroy()
 backup.Parent = originalParent
 if recording then History:FinishRecording(recording,Enum.FinishRecordingOperation.Cancel) end
 error(err)
end
backup:Destroy()
if recording then History:FinishRecording(recording,Enum.FinishRecordingOperation.Commit) end
return HttpService:JSONEncode({revision=2,scrollingFrame=root.ClassListSection.ListViewport.ClassList:GetFullName(),stats=root.ClassDetails.Attributes:GetFullName(),action=root.ActionSlot.PrimaryAction:GetFullName(),descendants=#gui:GetDescendants()})
