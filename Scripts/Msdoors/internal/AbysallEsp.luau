--// ORIGINAL REPO: https://github.com/bocaj111004/ESPLibrary/blob/main/Library.lua
--// MADE BY FIREBACON(BOCAJ)
if getgenv and getgenv().ESPLibrary then
	pcall(function()
		getgenv().ESPLibrary:Unload()
	end)
end

local Library = {
	Font = Enum.Font.RobotoCondensed,
	Rainbow = false,
	Tracers = false,
	Unloaded = false,
	ShowDistance = false,
	MatchColors = true,
	Arrows = false,
	TextTransparency = 0,
	TracerOrigin = "Bottom",
	FillTransparency = 0.75,
	OutlineTransparency = 0,
	TextOutlineTransparency = 0,
	FadeTime = 0,
	RenderLimit = 240,
	TracerSize = 0.5,
	ArrowRadius = 200,
	TextSize = 20,
	DistanceSizeRatio = 1,
	OutlineColor = Color3.fromRGB(255, 255, 255),
	RainbowColor = Color3.fromRGB(255, 255, 255),

	ElementsEnabled = {},
	TransparencyEnabled = {},
	Highlights = {},
	Labels = {},
	Frames = {},
	Lines = {},
	ArrowsTable = {},
	ColorTable = {},
	TextTable = {},
	Tokens = {},
	Connections = {},
	Objects = {},
	TotalObjects = {},
}

local CloneReference = cloneref or function(O) return O end
local Players = CloneReference(game:GetService("Players"))
local Workspace = CloneReference(workspace)
local RunService = CloneReference(game:GetService("RunService"))
local TweenService = CloneReference(game:GetService("TweenService"))
local UserInputService = CloneReference(game:GetService("UserInputService"))
local LocalPlayer = Players.LocalPlayer
local CoreGui = getgenv and CloneReference(game:GetService("CoreGui")) or LocalPlayer.PlayerGui

local Characters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

function Library:GenerateRandomString()
	local Result = {}
	for Index = 1, 24 do
		local Position = math.random(1, #Characters)
		Result[Index] = Characters:sub(Position, Position)
	end
	return table.concat(Result)
end

local function Create(ClassName, Properties)
	local Instance_ = Instance.new(ClassName)
	Instance_.Name = Library:GenerateRandomString()
	local Parent = Properties.Parent
	Properties.Parent = nil
	for Property, Value in pairs(Properties) do
		Instance_[Property] = Value
	end
	Instance_.Parent = Parent
	return Instance_
end

local OwnedFolder
local HiddenUI

if gethui then
	HiddenUI = gethui()
else
	OwnedFolder = Create("Folder", { Parent = CoreGui })
	HiddenUI = OwnedFolder
end

local Camera = Workspace.CurrentCamera

local ScreenGui = Create("ScreenGui", { ResetOnSpawn = false, IgnoreGuiInset = true, Parent = HiddenUI })
local HighlightsFolder = Create("Folder", { Parent = ScreenGui })
local BillboardsFolder = Create("Folder", { Parent = ScreenGui })

local TracersFrame = Create("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = ScreenGui,
})

local ArrowsFrame = Create("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = ScreenGui,
})

local ArrowTemplate = Create("ImageLabel", {
	Image = "rbxassetid://16368985219",
	Size = UDim2.fromOffset(50, 50),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundTransparency = 1,
	ImageTransparency = 1,
	Visible = false,
})
Create("UIAspectRatioConstraint", { AspectRatio = 1, Parent = ArrowTemplate })

local function PlayTween(Target, Properties)
	local Tween = TweenService:Create(Target, TweenInfo.new(Library.FadeTime, Enum.EasingStyle.Quad), Properties)
	Tween:Play()
	return Tween
end

local function DestroyObjectData(Object)
	for _, Name in ipairs({ "Highlights", "Frames", "ArrowsTable" }) do
		local Item = Library[Name][Object]
		if Item then
			Item:Destroy()
			Library[Name][Object] = nil
		end
	end

	local LineData = Library.Lines[Object]
	if LineData then
		LineData[1]:Destroy()
		Library.Lines[Object] = nil
	end

	Library.Labels[Object] = nil
	Library.ColorTable[Object] = nil
	Library.TextTable[Object] = nil
	Library.Tokens[Object] = nil
	Library.ElementsEnabled[Object] = nil
	Library.TransparencyEnabled[Object] = nil
	Library.Objects[Object] = nil

	local Index = table.find(Library.TotalObjects, Object)
	if Index then
		table.remove(Library.TotalObjects, Index)
	end
end

function Library:AddESP(Parameters)
	if Library.Unloaded then return end

	local Object = Parameters.Object
	if not Object or Library.ElementsEnabled[Object] == true then return end
	if not Object:IsA("BasePart") and not Object:IsA("Model") then return end

	DestroyObjectData(Object)

	local Color = Parameters.Color or Color3.fromRGB(255, 255, 255)
	local Text = Parameters.Text or Object.Name
	local Token = {}

	local Highlight = Create("Highlight", {
		FillTransparency = 1,
		OutlineTransparency = 1,
		FillColor = Color,
		OutlineColor = Library.MatchColors and Color or Library.OutlineColor,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		Adornee = Object,
		Enabled = false,
		Parent = HighlightsFolder,
	})

	local Frame = Create("Frame", {
		Visible = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = BillboardsFolder,
	})

	local Label = Create("TextLabel", {
		BackgroundTransparency = 1,
		Text = Text,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Library.Font,
		TextSize = Library.TextSize,
		RichText = true,
		TextColor3 = Color,
		Parent = Frame,
	})

	local Line = Create("Frame", {
		Visible = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = TracersFrame,
	})

	local Stroke = Create("UIStroke", {
		Thickness = Library.TracerSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Transparency = 1,
		Parent = Line,
	})

	Library.ElementsEnabled[Object] = true
	Library.TransparencyEnabled[Object] = false
	Library.Highlights[Object] = Highlight
	Library.Frames[Object] = Frame
	Library.Labels[Object] = Label
	Library.Lines[Object] = { Line, Stroke }
	Library.ColorTable[Object] = Color
	Library.TextTable[Object] = Text
	Library.Tokens[Object] = Token
	Library.Objects[Object] = Object
	table.insert(Library.TotalObjects, Object)

	PlayTween(Highlight, { FillTransparency = Library.FillTransparency, OutlineTransparency = Library.OutlineTransparency })
	PlayTween(Label, { TextTransparency = Library.TextTransparency, TextStrokeTransparency = Library.TextOutlineTransparency })
	PlayTween(Line, { BackgroundTransparency = 0 })
	PlayTween(Stroke, { Transparency = 0 })

	task.delay(Library.FadeTime, function()
		if Library.Tokens[Object] == Token and Library.ElementsEnabled[Object] == true then
			Library.TransparencyEnabled[Object] = true
		end
	end)
end

function Library:RemoveESP(Object)
	if Library.Unloaded or Library.ElementsEnabled[Object] ~= true then return end
	Library.ElementsEnabled[Object] = false
	Library.TransparencyEnabled[Object] = false

	local Token = Library.Tokens[Object]
	local Highlight = Library.Highlights[Object]
	local Label = Library.Labels[Object]
	local LineData = Library.Lines[Object]
	local Arrow = Library.ArrowsTable[Object]

	if Highlight then PlayTween(Highlight, { FillTransparency = 1, OutlineTransparency = 1 }) end
	if Label then PlayTween(Label, { TextTransparency = 1, TextStrokeTransparency = 1 }) end
	if LineData then
		PlayTween(LineData[1], { BackgroundTransparency = 1 })
		PlayTween(LineData[2], { Transparency = 1 })
	end
	if Arrow then PlayTween(Arrow, { ImageTransparency = 1 }) end

	task.delay(Library.FadeTime + 0.05, function()
		if Library.Tokens[Object] == Token then
			DestroyObjectData(Object)
		end
	end)
end

local function GetTracerOrigin(ScreenSize)
	if Library.TracerOrigin == "Center" then
		return ScreenSize / 2
	elseif Library.TracerOrigin == "Top" then
		return Vector2.new(ScreenSize.X / 2, 0)
	elseif Library.TracerOrigin == "Mouse" then
		return UserInputService:GetMouseLocation()
	end
	return Vector2.new(ScreenSize.X / 2, ScreenSize.Y)
end

local function RenderArrow(Object, ScreenPoint, OnScreen, Color, ScreenSize)
	local Arrow = Library.ArrowsTable[Object]
	if not Arrow then
		Arrow = ArrowTemplate:Clone()
		Arrow.Name = Library:GenerateRandomString()
		Arrow.Parent = ArrowsFrame
		Library.ArrowsTable[Object] = Arrow
		PlayTween(Arrow, { ImageTransparency = 0 })
	end

	if OnScreen then
		Arrow.Visible = false
		return
	end

	local Center = ScreenSize / 2
	local Direction = Vector2.new(ScreenPoint.X, ScreenPoint.Y) - Center
	if ScreenPoint.Z < 0 then
		Direction = -Direction
	end
	if Direction.Magnitude < 0.001 then
		Direction = Vector2.new(0, 1)
	end

	local Radius = math.min(ScreenSize.X, ScreenSize.Y) / 2 - (400 - Library.ArrowRadius)
	local Position = Center + Direction.Unit * Radius

	Arrow.Position = UDim2.fromOffset(Position.X, Position.Y)
	Arrow.Rotation = math.deg(math.atan2(Direction.Y, Direction.X)) - 90
	Arrow.ImageColor3 = Color
	Arrow.Visible = true
end

local function RenderObject(Object)
	local Position = Object:GetPivot().Position
	local ScreenPoint, OnScreen = Camera:WorldToViewportPoint(Position)
	local Color = Library.Rainbow and Library.RainbowColor or Library.ColorTable[Object]

	local Highlight = Library.Highlights[Object]
	local Frame = Library.Frames[Object]
	local Label = Library.Labels[Object]
	local Line, Stroke = table.unpack(Library.Lines[Object])

	Highlight.Enabled = OnScreen
	Frame.Visible = OnScreen
	Line.Visible = OnScreen and Library.Tracers

	if Library.Arrows then
		RenderArrow(Object, ScreenPoint, OnScreen, Color, Camera.ViewportSize)
	end

	if not OnScreen then return end

	Frame.Position = UDim2.fromOffset(ScreenPoint.X, ScreenPoint.Y)

	local Text = Library.TextTable[Object]
	if Library.ShowDistance then
		local Distance = math.floor((Camera.CFrame.Position - Position).Magnitude)
		local Size = math.round(Library.TextSize * Library.DistanceSizeRatio)
		Text = `{Text}\n<font size="{Size}">[{Distance}]</font>`
	end

	if Label.Text ~= Text then
		Label.Text = Text
	end

	Label.TextColor3 = Color
	Highlight.FillColor = Color
	Highlight.OutlineColor = Library.MatchColors and Color or Library.OutlineColor

	if Library.TransparencyEnabled[Object] then
		Highlight.FillTransparency = Library.FillTransparency
		Highlight.OutlineTransparency = Library.OutlineTransparency
		Label.TextTransparency = Library.TextTransparency
		Label.TextStrokeTransparency = Library.TextOutlineTransparency
	end

	if Library.Tracers then
		local Origin = GetTracerOrigin(Camera.ViewportSize)
		local Destination = Vector2.new(ScreenPoint.X, ScreenPoint.Y)
		local Difference = Destination - Origin
		local Middle = (Origin + Destination) / 2

		Line.Position = UDim2.fromOffset(Middle.X, Middle.Y)
		Line.Size = UDim2.fromOffset(Difference.Magnitude, 1)
		Line.Rotation = math.deg(math.atan2(Difference.Y, Difference.X))
		Line.BackgroundColor3 = Color
		Stroke.Color = Color
		Stroke.Thickness = Library.TracerSize
	end
end

local Hue = 0
local HueElapsed = 0
local RenderElapsed = 0

table.insert(Library.Connections, RunService.RenderStepped:Connect(function(Delta)
	HueElapsed += Delta
	if HueElapsed >= 1 / 60 then
		HueElapsed = 0
		Hue = (Hue + 1 / 400) % 1
		Library.RainbowColor = Color3.fromHSV(Hue, 0.8, 1)
	end

	RenderElapsed += Delta
	if RenderElapsed < 1 / Library.RenderLimit then return end
	RenderElapsed = 0

	if not Camera then return end

	for Index = #Library.TotalObjects, 1, -1 do
		local Object = Library.TotalObjects[Index]
		if Object and Library.ElementsEnabled[Object] == true then
			if Object:IsDescendantOf(game) then
				RenderObject(Object)
			else
				Library:RemoveESP(Object)
			end
		end
	end
end))

table.insert(Library.Connections, Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	Camera = Workspace.CurrentCamera
end))

function Library:UpdateObjectText(Object, Text)
	if Library.TextTable[Object] ~= nil then
		Library.TextTable[Object] = Text
	end
end

function Library:UpdateObjectColor(Object, Color)
	if Library.ColorTable[Object] == nil then return end
	Library.ColorTable[Object] = Color
	if Library.Labels[Object] and not Library.Rainbow then
		Library.Labels[Object].TextColor3 = Color
	end
end

function Library:SetColorTable(Name, Color)
	Library.ColorTable[Name] = Color
end

function Library:SetFadeTime(Number)
	Library.FadeTime = Number
end

function Library:SetRenderLimit(Number)
	Library.RenderLimit = math.max(Number, 1)
end

function Library:SetTextTransparency(Number)
	Library.TextTransparency = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextTransparency = Number
	end
end

function Library:SetFillTransparency(Number)
	Library.FillTransparency = Number
	for _, Highlight in pairs(Library.Highlights) do
		Highlight.FillTransparency = Number
	end
end

function Library:SetOutlineTransparency(Number)
	Library.OutlineTransparency = Number
	for _, Highlight in pairs(Library.Highlights) do
		Highlight.OutlineTransparency = Number
	end
end

function Library:SetTextSize(Number)
	Library.TextSize = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextSize = Number
	end
end

function Library:SetTextOutlineTransparency(Number)
	Library.TextOutlineTransparency = Number
	for _, Label in pairs(Library.Labels) do
		Label.TextStrokeTransparency = Number
	end
end

function Library:SetFont(Font)
	Library.Font = Font
	for _, Label in pairs(Library.Labels) do
		Label.Font = Font
	end
end

function Library:SetOutlineColor(Color)
	Library.OutlineColor = Color
end

function Library:SetRainbow(Value)
	Library.Rainbow = Value
end

function Library:SetShowDistance(Value)
	Library.ShowDistance = Value
end

function Library:SetMatchColors(Value)
	Library.MatchColors = Value
end

function Library:SetTracers(Value)
	Library.Tracers = Value
	if not Library.Unloaded then
		TracersFrame.Visible = Value
	end
end

function Library:SetArrows(Value)
	Library.Arrows = Value
	if not Library.Unloaded then
		ArrowsFrame.Visible = Value
	end
end

function Library:SetArrowRadius(Value)
	Library.ArrowRadius = Value
end

function Library:SetTracerOrigin(Value)
	Library.TracerOrigin = Value
end

function Library:SetDistanceSizeRatio(Value)
	Library.DistanceSizeRatio = Value
end

function Library:SetTracerSize(Value)
	Library.TracerSize = 0.5 * Value
end

function Library:Unload()
	if Library.Unloaded then return end
	Library.Unloaded = true

	for _, Connection in ipairs(Library.Connections) do
		Connection:Disconnect()
	end

	for _, Object in ipairs(table.clone(Library.TotalObjects)) do
		DestroyObjectData(Object)
	end

	ScreenGui:Destroy()
	ArrowTemplate:Destroy()
	if OwnedFolder then
		OwnedFolder:Destroy()
	end

	for _, Value in pairs(Library) do
		if type(Value) == "table" then
			table.clear(Value)
		end
	end

	if getgenv and getgenv().ESPLibrary == Library then
		getgenv().ESPLibrary = nil
	end
end

if getgenv then
	getgenv().ESPLibrary = Library
end

return Library
