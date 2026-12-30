if getgenv().msaddons then
    return getgenv().msaddons
end

if not getgenv().Linoria then
    getgenv().Linoria = {
        Toggles = shared.Toggles,
        Options = shared.Options,
    }
else
    if not getgenv().Linoria.Toggles then getgenv().Linoria.Toggles = shared.Toggles end
    if not getgenv().Linoria.Options then getgenv().Linoria.Options = shared.Options end
end

getgenv().lib = getgenv().Linoria or getgenv().Library

local AddonsAPI = {}
local AddonTab = nil
local LastGroupSide = "Right"

local _realenv = getfenv(0)

local function checkFileSystem()
    if shared and shared.testexecutor and shared.testexecutor.supportFileSystem ~= nil then
        return shared.testexecutor.supportFileSystem == true
    end
    return type(isfolder) == "function" and type(listfiles) == "function" and type(readfile) == "function"
end

local function waitForLoaded()
    if shared and shared.loaded ~= nil then
        repeat task.wait() until shared.loaded == true
        return
    end
    repeat task.wait() until getgenv().mspaint_loaded == true
end

local function validateGame(addon, fileName)
    local gameField = addon.Game
    if not gameField then return true end
    if type(gameField) == "string" then return true end

    local currentPlaceId = game.PlaceId

    if type(gameField) == "number" then
        if gameField == currentPlaceId then return true end
        warn("[msdoors] Addon '" .. fileName .. "' didn't load: Wrong game.")
        return false
    end

    if type(gameField) == "table" then
        local hasNumber = false
        for _, v in pairs(gameField) do
            if type(v) == "number" then
                hasNumber = true
                if v == currentPlaceId then return true end
            end
        end
        if not hasNumber then return true end
        warn("[msdoors] Addon '" .. fileName .. "' didn't load: Wrong game.")
        return false
    end

    return true
end

local function addElement(container, addonName, element)
    if type(element) ~= "table" or not element.Type then return nil end

    local elemType = element.Type
    if elemType:sub(1, 3) == "Add" then elemType = elemType:sub(4) end

    local args = element.Arguments or {}
    local name = element.Name and (addonName .. "_" .. element.Name) or nil

    if elemType == "Divider" then
        return container:AddDivider(args.Text)
    end

    if elemType == "DependencyBox" then
        return container:AddDependencyBox()
    end

    if elemType == "Label" then
        if type(args) == "table" and not args.Text then
            return container:AddLabel(table.unpack(args))
        end
        return container:AddLabel(args.Text or "Label", args.DoesWrap)
    end

    if elemType == "Paragraph" then
        return container:AddLabel(args.Text or "", true)
    end

    if elemType == "Button" then
        return container:AddButton({
            Text = args.Text or "Button",
            Func = args.Func or args.Callback,
            DoubleClick = args.DoubleClick,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Risky = args.Risky,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if not name then
        warn("[msdoors] Element '" .. tostring(element.Name) .. " (" .. tostring(elemType) .. ")' didn't load: Invalid name.")
        return nil
    end

    if elemType == "Toggle" then
        return container:AddToggle(name, {
            Text = args.Text or "Toggle",
            Default = args.Default,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Risky = args.Risky,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if elemType == "Checkbox" then
        return container:AddCheckbox(name, {
            Text = args.Text or "Checkbox",
            Default = args.Default,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Risky = args.Risky,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if elemType == "Slider" then
        return container:AddSlider(name, {
            Text = args.Text or "Slider",
            Min = args.Min or 0,
            Max = args.Max or 100,
            Default = args.Default or 0,
            Rounding = args.Rounding or 0,
            Prefix = args.Prefix,
            Suffix = args.Suffix,
            Compact = args.Compact,
            HideMax = args.HideMax,
            FormatDisplayValue = args.FormatDisplayValue,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if elemType == "Input" then
        return container:AddInput(name, {
            Text = args.Text or "Input",
            Default = args.Default or "",
            Numeric = args.Numeric,
            Finished = args.Finished,
            ClearTextOnFocus = args.ClearTextOnFocus,
            ClearTextOnBlur = args.ClearTextOnBlur,
            Placeholder = args.Placeholder,
            AllowEmpty = args.AllowEmpty,
            EmptyReset = args.EmptyReset,
            MaxLength = args.MaxLength,
            VerifyValue = args.VerifyValue,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if elemType == "Dropdown" then
        return container:AddDropdown(name, {
            Text = args.Text,
            Values = args.Values or {},
            DisabledValues = args.DisabledValues or {},
            Default = args.Default,
            Multi = args.Multi,
            AllowNull = args.AllowNull,
            Searchable = args.Searchable,
            MaxVisibleDropdownItems = args.MaxVisibleDropdownItems,
            SpecialType = args.SpecialType,
            ExcludeLocalPlayer = args.ExcludeLocalPlayer,
            EnablePlayerImages = args.EnablePlayerImages,
            FormatDisplayValue = args.FormatDisplayValue,
            FormatListValue = args.FormatListValue,
            ValueImages = args.ValueImages,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Disabled = args.Disabled,
            Visible = args.Visible,
        })
    end

    if elemType == "ColorPicker" then
        return container:AddColorPicker(name, {
            Default = args.Default or Color3.new(1, 1, 1),
            Title = args.Title,
            Transparency = args.Transparency,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            Visible = args.Visible,
        })
    end

    if elemType == "KeyPicker" then
        return container:AddKeyPicker(name, {
            Text = args.Text,
            Default = args.Default or "None",
            DefaultModifiers = args.DefaultModifiers or {},
            Mode = args.Mode or "Toggle",
            Modes = args.Modes or {"Always", "Toggle", "Hold"},
            SyncToggleState = args.SyncToggleState,
            WaitForCallback = args.WaitForCallback,
            Blacklist = args.Blacklist or args.Blacklisted,
            Whitelisted = args.Whitelisted,
            BlacklistModifiers = args.BlacklistModifiers or args.BlacklistedModifiers,
            WhitelistedModifiers = args.WhitelistedModifiers,
            NoUI = args.NoUI,
            Tooltip = args.Tooltip,
            DisabledTooltip = args.DisabledTooltip,
            Callback = args.Callback or args.Changed,
            ChangedCallback = args.ChangedCallback,
            Clicked = args.Clicked,
            Visible = args.Visible,
        })
    end

    if elemType == "Viewport" then
        return container:AddViewport({
            Object = args.Object,
            Camera = args.Camera,
            Clone = args.Clone,
            AutoFocus = args.AutoFocus,
            Interactive = args.Interactive,
            Height = args.Height or 200,
            Visible = args.Visible,
        })
    end

    if elemType == "Image" then
        return container:AddImage({
            Image = args.Image,
            Transparency = args.Transparency or 0,
            BackgroundTransparency = args.BackgroundTransparency or 0,
            Color = args.Color or Color3.new(1, 1, 1),
            RectOffset = args.RectOffset or Vector2.zero,
            RectSize = args.RectSize or Vector2.zero,
            ScaleType = args.ScaleType or Enum.ScaleType.Fit,
            Height = args.Height or 200,
            Visible = args.Visible,
        })
    end

    if elemType == "Video" then
        return container:AddVideo({
            Video = args.Video,
            Looped = args.Looped,
            Playing = args.Playing,
            Volume = args.Volume or 1,
            Height = args.Height or 200,
            Visible = args.Visible,
        })
    end

    if elemType == "UIPassthrough" then
        return container:AddUIPassthrough({
            Instance = args.Instance,
            Height = args.Height or 24,
            Visible = args.Visible,
        })
    end

    warn("[msdoors] Element '" .. tostring(element.Name) .. " (" .. tostring(elemType) .. ")' didn't load: Invalid element type.")
    return nil
end

local function loadElements(container, addonName, elements)
    if not elements or type(elements) ~= "table" then return end
    for _, element in pairs(elements) do
        local ok, err = pcall(function()
            local created = addElement(container, addonName, element)
            if created then
                loadElements(created, addonName, element.Elements)
            end
        end)
        if not ok then
            warn("[msdoors] Element error in '" .. addonName .. "': " .. tostring(err))
        end
    end
end

local function createErrorUI(addonName, errorMsg, red)
    local groupbox
    if LastGroupSide == "Right" then
        groupbox = AddonTab:AddLeftGroupbox("❌ " .. addonName)
        LastGroupSide = "Left"
    else
        groupbox = AddonTab:AddRightGroupbox("❌ " .. addonName)
        LastGroupSide = "Right"
    end
    pcall(function()
        local text = tostring(errorMsg)
        if red then
            text = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
            text = '<font color="rgb(255,80,80)">' .. text .. "</font>"
        end
        groupbox:AddLabel(text, true)
        groupbox:AddDivider()
        groupbox:AddButton({
            Text = "Copy Error",
            Func = function()
                if setclipboard then
                    setclipboard(tostring(errorMsg))
                end
            end,
        })
    end)
    return groupbox
end

local function resolveGroupboxSide(addonSide)
    local side = type(addonSide) == "string" and addonSide:lower() or nil
    if side == "left" then return "Left" end
    if side == "right" then return "Right" end
    if LastGroupSide == "Right" then
        LastGroupSide = "Left"
        return "Left"
    else
        LastGroupSide = "Right"
        return "Right"
    end
end

local function buildAddonEnv(extras)
    local env = setmetatable(extras or {}, {
        __index = function(_, k)
            local v = rawget(_realenv, k)
            if v ~= nil then return v end
            return _realenv[k]
        end,
    })
    return env
end

local function getAddonLibrary()
    return getgenv().Library or getgenv().lib
end

local function newAddonGroupbox(side)
    if resolveGroupboxSide(side) == "Left" then
        return AddonTab:AddLeftGroupbox("")
    end
    return AddonTab:AddRightGroupbox("")
end

local function loadNativeAddon(addon, fileName)
    if type(addon) ~= "table" then
        warn("[msdoors] Addon '" .. fileName .. "' didn't load: Invalid return type.")
        return
    end
    if type(addon.Name) ~= "string" or type(addon.Elements) ~= "table" then
        warn("[msdoors] Addon '" .. fileName .. "' didn't load: Invalid Name/Elements.")
        return
    end
    if not validateGame(addon, fileName) then
        return
    end

    addon.Name = addon.Name:gsub("%s+", "")
    if type(addon.Title) ~= "string" then
        addon.Title = addon.Name
    end

    local groupbox = newAddonGroupbox(addon.Side)
    groupbox:AddLabel(addon.Title)
    if type(addon.Description) == "string" then
        groupbox:AddLabel(addon.Description, true)
    end
    if addon.Author ~= nil then
        local authors = type(addon.Author) == "table" and table.concat(addon.Author, ", ") or tostring(addon.Author)
        groupbox:AddLabel("By: " .. authors)
    end
    if type(addon.Version) == "string" then
        groupbox:AddLabel("v" .. addon.Version)
    end
    if addon.Description or addon.Author or addon.Version then
        groupbox:AddDivider()
    end

    loadElements(groupbox, addon.Name, addon.Elements)
end

local WRONG_GAME = {}

local realOf = setmetatable({}, { __mode = "k" })

local function unwrap(value)
    if type(value) == "table" and realOf[value] then
        return realOf[value]
    end
    return value
end

local function setVisible(object, visible)
    object = unwrap(object)
    if type(object) ~= "table" then return end
    if type(object.SetVisible) == "function" then
        object:SetVisible(visible)
        return
    end
    local frame = object.BoxHolder or object.Holder
    if frame then frame.Visible = visible end
end

local function destroyBox(box)
    if pcall(function() box:Destroy() end) then return end
    pcall(function() (box.BoxHolder or box.Holder):Destroy() end)
end

local ID_METHODS = {
    AddToggle = true, AddCheckbox = true, AddSlider = true, AddInput = true,
    AddDropdown = true, AddKeyPicker = true, AddColorPicker = true,
}

local function wrap(object, state)
    local proxy = {}

    setmetatable(proxy, {
        __index = function(_, key)
            if key == "Hide" then
                return function() setVisible(object, false) end
            end
            if key == "Show" then
                return function() setVisible(object, true) end
            end

            local member = object[key]
            if type(member) ~= "function" then return member end

            return function(first, ...)
                local args = table.pack(...)
                for i = 1, args.n do
                    args[i] = unwrap(args[i])
                end

                local isToggle = key == "AddToggle" or key == "AddCheckbox"
                if ID_METHODS[key] and type(args[1]) == "string" then
                    args[1] = state.Prefix() .. args[1]
                    if type(args[2]) == "table" then
                        local options = table.clone(args[2])
                        options.Callback = options.Callback or options.Func or options.Changed
                        args[2] = options
                    end
                    if isToggle then
                        table.insert(state.ToggleIds, args[1])
                    end
                end

                local results = table.pack(member(unwrap(first), table.unpack(args, 1, args.n)))
                if type(key) == "string" and key:sub(1, 3) == "Add" and type(results[1]) == "table" then
                    results[1] = wrap(results[1], state)
                end
                return table.unpack(results, 1, results.n)
            end
        end,
        __newindex = function(_, key, value)
            object[key] = value
        end,
    })

    realOf[proxy] = object
    return proxy
end

local function scopedRegistry(field, state)
    local function source()
        local Library = getAddonLibrary()
        return (Library and Library[field]) or shared[field] or {}
    end
    return setmetatable({}, {
        __index = function(_, key)
            local registry = source()
            if type(key) == "string" then
                local own = registry[state.Prefix() .. key]
                if own ~= nil then return own end
            end
            return registry[key]
        end,
        __newindex = function(_, key, value)
            source()[key] = value
        end,
        __iter = function()
            return next, source()
        end,
    })
end

local function cleanupAddon(state)
    local Library = getAddonLibrary()
    local toggles = (Library and Library.Toggles) or shared.Toggles or {}
    for _, id in ipairs(state.ToggleIds) do
        pcall(function() toggles[id]:SetValue(false) end)
    end
    for _, connection in ipairs(state.Connections) do
        pcall(function() connection:Disconnect() end)
    end
    for _, box in ipairs(state.Boxes) do
        destroyBox(box)
    end
    table.clear(state.ToggleIds)
    table.clear(state.Connections)
    table.clear(state.Boxes)
    state.Groupbox = nil
end

local function createCheesyProxy(state, fileName, getGroupbox)
    local api = {}

    local function addBox(method, title, tab)
        tab = unwrap(tab) or AddonTab
        local box = tab[method](tab, title or "")
        table.insert(state.Boxes, box)
        return wrap(box, state)
    end

    function api:AddLeftGroupbox(title, tab)
        return addBox("AddLeftGroupbox", title, tab)
    end

    function api:AddRightGroupbox(title, tab)
        return addBox("AddRightGroupbox", title, tab)
    end

    function api:AddTab(name, icon)
        local tab = AddonsAPI.ExtraTabs[name]
        if not tab then
            tab = AddonsAPI.Window:AddTab({ Name = name, Icon = icon })
            AddonsAPI.ExtraTabs[name] = tab
        end
        return wrap(tab, state)
    end

    function api:SetGroupboxVisible(box, visible)
        setVisible(box, visible)
    end

    function api:SetTabVisible(tab, visible)
        setVisible(tab, visible)
    end

    function api:Track(connection)
        table.insert(state.Connections, connection)
        return connection
    end
    api.Connect = api.Track

    function api:Notify(...)
        local Library = getAddonLibrary()
        if Library then return Library:Notify(...) end
    end

    local toggles = scopedRegistry("Toggles", state)
    local options = scopedRegistry("Options", state)
    local groupbox

    return setmetatable({}, {
        __index = function(_, key)
            state.IsCheesy = true
            if key == "AddonInfo" then return state.Info end
            if key == "Groupbox" then
                local real = getGroupbox()
                if not groupbox or realOf[groupbox] ~= real then
                    groupbox = wrap(real, state)
                end
                return groupbox
            end
            if key == "Toggles" then return toggles end
            if key == "Options" then return options end
            if key == "Library" then return getAddonLibrary() end
            if api[key] ~= nil then return api[key] end
            return state.Fields[key]
        end,
        __newindex = function(_, key, value)
            state.IsCheesy = true
            if key == "AddonInfo" then
                if type(value) ~= "table" or type(value.Name) ~= "string" then
                    error("cheesy.AddonInfo is invalid (Name must be a string).", 2)
                end
                if not validateGame(value, fileName) then
                    error(WRONG_GAME, 0)
                end
                value.Name = value.Name:gsub("%s+", "")
                state.Info = value
                return
            end
            state.Fields[key] = value
        end,
    }), toggles, options
end

local function tryLoadAddon(file, fileName)
    local fileContent = readfile(file)

    local addonFunc, loadErr = loadstring(fileContent, "=" .. fileName)
    if not addonFunc then
        error("Syntax error: " .. tostring(loadErr))
    end

    local state = {
        IsMspaint = false,
        Info = nil,
        Groupbox = nil,
        Fields = {},
        IsCheesy = false,
        ToggleIds = {},
        Connections = {},
        Boxes = {},
    }

    state.Prefix = function()
        return (state.Info and state.Info.Name or fileName) .. "_"
    end

    local function reloadAddon()
        cleanupAddon(state)
        local ok, err = pcall(tryLoadAddon, file, fileName)
        if not ok then
            createErrorUI(fileName, tostring(err))
        end
    end

    local function getGroupbox()
        if state.Groupbox then
            return state.Groupbox
        end
        local info = state.Info or { Name = fileName }
        local title = type(info.Title) == "string" and info.Title or tostring(info.Name or fileName)

        local groupbox = newAddonGroupbox(info.Side)
        groupbox:AddButton({
            Text = "Reload Addon",
            Func = reloadAddon,
        })
        groupbox:AddLabel(title)
        if type(info.Description) == "string" then
            groupbox:AddLabel(info.Description, true)
        end

        if type(groupbox.Tab) ~= "table" then
            groupbox.Tab = AddonTab
        end
        if type(groupbox.Tab) == "table" and groupbox.Tab.Window == nil then
            groupbox.Tab.Window = AddonsAPI.Window
        end

        state.Groupbox = groupbox
        table.insert(state.Boxes, groupbox)
        return groupbox
    end

    local mspaintProxy = setmetatable({}, {
        __index = function(_, key)
            if key == "AddonInfo" then
                return state.Info
            end
            if key == "Groupbox" then
                state.IsMspaint = true
                return getGroupbox()
            end
            return state.Fields[key]
        end,
        __newindex = function(_, key, value)
            if key == "AddonInfo" then
                state.IsMspaint = true
                if type(value) ~= "table" or type(value.Name) ~= "string" then
                    error("mspaint.AddonInfo is invalid (Name must be a string).", 2)
                end
                if not validateGame(value, fileName) then
                    error(WRONG_GAME, 0)
                end
                value.Name = value.Name:gsub("%s+", "")
                state.Info = value
                return
            end
            state.Fields[key] = value
        end,
    })

    local cheesyProxy, cheesyToggles, cheesyOptions = createCheesyProxy(state, fileName, getGroupbox)
    local isCheesyFile = fileContent:find("cheesy%s*[%.:]") ~= nil

    local Library = getAddonLibrary()
    local env = buildAddonEnv({
        mspaint = mspaintProxy,
        cheesy = cheesyProxy,
        Library = Library,
        Toggles = (Library and Library.Toggles) or shared.Toggles or {},
        Options = (Library and Library.Options) or shared.Options or {},
    })
    if isCheesyFile then
        env.Toggles = cheesyToggles
        env.Options = cheesyOptions
    end

    if Library and Library.OnUnload then
        Library:OnUnload(function()
            for _, connection in ipairs(state.Connections) do
                pcall(function() connection:Disconnect() end)
            end
        end)
    end

    task.spawn(function()
        local ok, result = pcall(setfenv(addonFunc, env))
        if not ok then
            if result ~= WRONG_GAME then
                if isCheesyFile or state.IsCheesy then
                    local box = createErrorUI(fileName .. " error", tostring(result), true)
                    table.insert(state.Boxes, box)
                elseif state.IsMspaint then
                    createErrorUI(state.Info and state.Info.Name or fileName, tostring(result))
                else
                    warn("[msdoors] Addon '" .. fileName .. "' errored: " .. tostring(result))
                end
            end
            return
        end
        if not state.IsMspaint and not state.IsCheesy then
            loadNativeAddon(result, fileName)
        end
    end)

    return true
end

function AddonsAPI:Initialize(Window)
    if not checkFileSystem() then
        warn("[msdoors] Executor doesn't support FileSystem. Addons disabled.")
        return false
    end

    self.Window = Window
    self.ExtraTabs = self.ExtraTabs or {}

    AddonTab = Window:AddTab({
        Name = shared.translationapi:getTranslate("Addons", "Complementos"),
        Icon = "diamond-plus"
    })

    task.spawn(function()
        waitForLoaded()

        if not isfolder("msdoors/addons") then
            makefolder("msdoors/addons")
            warn("[msdoors] Created addons folder at msdoors/addons")
            return
        end

        local files = listfiles("msdoors/addons")
        local total = 0

        for _, file in pairs(files) do
            local fileName = file:match("([^/\\]+)$") or file
            local ext = fileName:match("%.([^%.]+)$")
            if ext ~= "lua" and ext ~= "luau" and ext ~= "txt" then
                continue
            end

            total += 1
            task.spawn(function()
                local success, errorMessage = pcall(tryLoadAddon, file, fileName)
                if not success then
                    warn("[msdoors] Failed to load addon '" .. fileName .. "': " .. tostring(errorMessage))
                    pcall(createErrorUI, fileName .. " error", errorMessage, true)
                end
            end)
        end

        if total == 0 then
            warn("[msdoors] No addons found in msdoors/addons folder")
        end
    end)

    return true
end

getgenv().msaddons = AddonsAPI
return AddonsAPI
