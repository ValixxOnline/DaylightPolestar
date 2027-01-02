-- Daylight Polestar
--
-- Polestar's guide window, docked on Daylight UI's quest tracker the way Daylight SPF docks
-- RestedXP: above the journey and the quest list, sharing their width, font and fade.
-- The guide frame stays Polestar's.

local ADDON, ns = ...
local L = ns.L

local DUI = DaylightUI
local API = DUI and DUI.API
if not API or API.major ~= 1 or (API.minor or 0) < 3 then return end

local ICON = "Interface\\AddOns\\DaylightPolestar\\Media\\icon.png"
local pluginSpec = {
    needs = { 1, 3 },
    icon = ICON,
    title = "Valixx's Polestar",
    short = "Polestar",
    blurb = L["Polestar's guide on the quest tracker."],
}

local function OwnLook(get)
    return get("matchFont") == false
end

local fontRow = API.FontRow("font", L["Font"], L["The guide's font while Match the quest tracker is off."])
if fontRow then fontRow.hidden = function(get) return not OwnLook(get) end end

local textItems = {
    {
        type = "toggle",
        key = "matchFont",
        label = L["Match the quest tracker"],
        desc = L["Quest text uses the tracker's title size. Objectives use its objective size, including drop lines under them. The letters stay that size on screen instead of growing with the tracker's width."],
    },
}
textItems[#textItems + 1] = {
    type = "slider",
    key = "headerSize",
    label = L["Guide title"],
    desc = L["The guide name on the tracker, in pixels. The font is the quest tracker's while Match the quest tracker is on, and the font below when it is off."],
    min = 9, max = 22, step = 1, unit = "px",
}
if fontRow then textItems[#textItems + 1] = fontRow end
textItems[#textItems + 1] = {
    type = "slider",
    key = "titleSize",
    label = L["Quest text"],
    desc = L["The step's own lines, such as who to turn in to and what the step is."],
    min = 9, max = 22, step = 1, unit = "px",
    hidden = function(get) return not OwnLook(get) end,
}
textItems[#textItems + 1] = {
    type = "slider",
    key = "textSize",
    label = L["Objectives"],
    desc = L["The objective lines under a step, and the drop notes under those."],
    min = 9, max = 22, step = 1, unit = "px",
    hidden = function(get) return not OwnLook(get) end,
}

local moduleSpec = {
    plugin = ADDON,
    label = L["Tracker"],
    defaults = {
        show = true, currentOnly = false, pauseOnFold = false, autoTurninButton = true, showQuests = true, autoHeight = true, maxHeight = 320,
        matchFont = true, font = "general", titleSize = 13, textSize = 12, headerSize = 12,
        tabsHover = false, flyout = true, buttonsHover = false, flyoutFree = false, hideFlyoutBack = false, progressBar = "row", matchAccent = true, boxGap = 0, dockSide = "above", noticePlace = "center", noticeScale = 1, noticeFree = false,
    },
    options = { pages = { {
        id = "main",
        label = L["Tracker"],
        groups = {
            {
                label = L["Guide"],
                items = {
                    {
                        type = "text",
                        label = L["Polestar's guide window is missing, or this Polestar version no longer has the parts this plugin docks. The guide stays in Polestar's own window."],
                        hidden = function() return ns.GuideReady and ns.GuideReady() end,
                    },
                    {
                        type = "toggle",
                        key = "show",
                        label = L["Show the guide on the quest tracker"],
                        desc = L["Polestar's guide sits on the quest tracker, in the tracker's own look. Click its header to fold it."],
                    },
                    {
                        type = "dropdown",
                        key = "dockSide",
                        label = L["Guide position"],
                        desc = L["Above puts the guide over the journey and the quest list. Below puts it under the quest list. With Daylight SPF, below keeps the journey above the quest list."],
                        values = { above = L["Above the quest list"], below = L["Below the quest list"] },
                        order = { "above", "below" },
                        fallback = "above",
                    },
                    {
                        type = "toggle",
                        key = "currentOnly",
                        label = L["Only the current step"],
                        desc = L["Up next stays out of the tracker. The step's goals, their ticks, While you're here, and the journey stay."],
                    },
                    {
                        type = "toggle",
                        key = "pauseOnFold",
                        label = L["Hide arrow and map pins when folded"],
                        desc = L["While the guide is folded on the tracker, Polestar's arrow, route pins, target buttons and while-here notices step aside. Unfolding brings them back. Polestar's own pause setting stays untouched."],
                    },
                    {
                        type = "toggle",
                        key = "autoTurninButton",
                        label = L["Auto turn-in icon"],
                        desc = L["Shows a button in the icon bar under the guide title to toggle Polestar's automatic quest turn-in."],
                    },
                    {
                        type = "toggle",
                        key = "autoHeight",
                        label = L["Automatic height"],
                        desc = L["The guide grows to fit the step, so the current step is not cut off. The quest list keeps a minimum below it. Turn this off to set a maximum height."],
                    },
                    {
                        type = "slider",
                        key = "maxHeight",
                        label = L["Maximum height"],
                        desc = L["How tall the guide may grow before it scrolls. The quest list keeps the room below that."],
                        min = 120, max = 600, step = 10, unit = "px",
                        hidden = function(get) return get("autoHeight") ~= false end,
                    },
                },
            },
            {
                label = L["Target flyout"],
                items = {
                    {
                        type = "toggle",
                        key = "flyout",
                        label = L["Target flyout"],
                        desc = L["The fold tab holds targeting, quest items and the other action buttons while Polestar's Dock to window is on. Off hides the flyout and leaves those buttons entirely to Polestar."],
                    },
                    {
                        type = "toggle",
                        key = "buttonsHover",
                        label = L["Target flyout on mouseover"],
                        desc = L["The fold tab at the bottom left of the guide stays hidden until the mouse is over the tracker. Click the tab to open or fold the target list and the action buttons."],
                        hidden = function(get) return get("flyout") == false end,
                    },
                    {
                        type = "toggle",
                        key = "hideFlyoutBack",
                        label = L["Hide background"],
                        desc = L["The target list, its fold tab and their shadow stay clear. Off uses the quest tracker's background while that background is on."],
                        hidden = function(get) return get("flyout") == false end,
                    },
                    {
                        type = "toggle",
                        key = "flyoutFree",
                        label = L["Move the target flyout"],
                        desc = L["Drag the flyout box, or the fold tab with the chevron, to place the target list and the action buttons. Until it is moved, it stays at the bottom left of the guide."],
                        hidden = function(get) return get("flyout") == false end,
                    },
                    {
                        type = "button",
                        label = L["Reset flyout position"],
                        text = L["Reset"],
                        desc = L["Puts the target flyout back at the bottom left of the guide. A right-click on the fold tab does the same."],
                        hidden = function(get) return get("flyout") == false or get("flyoutFree") ~= true end,
                        func = function() if ns.ResetFlyout then ns.ResetFlyout() end end,
                    },
                    {
                        type = "button",
                        label = L["Target flyout help"],
                        text = L["Help"],
                        desc = L["Shows which switches belong together when the flyout is on, and when it is off."],
                        func = function() if ns.ShowFlyoutHint then ns.ShowFlyoutHint() end end,
                    },
                },
            },
            {
                label = L["Quest list"],
                items = {
                    {
                        type = "toggle",
                        key = "showQuests",
                        label = L["Show the quest list"],
                        desc = L["The quest list on the tracker. When off, the list, its scroll bar, item buttons and All / This zone stay hidden and the guide remains. Daylight UI's own tracker switch is a different one: it turns the whole tracker off and brings the game's back."],
                    },
                    {
                        type = "toggle",
                        label = L["Quest tooltips"],
                        desc = L["Names the quest a mob, item or object is for, on its tooltip, with your progress. This is Polestar's own switch: turning it off here turns it off there too."],
                        get = function()
                            local p = _G.Polestar
                            if not p or type(p.Get) ~= "function" then return true end
                            return p.Get("qol.questTooltips") ~= false
                        end,
                        set = function(on)
                            local p = _G.Polestar
                            if p and type(p.Set) == "function" then p.Set("qol.questTooltips", on and true or false) end
                        end,
                        default = function() return true end,
                    },
                },
            },
            {
                label = L["Look"],
                items = {
                    {
                        type = "toggle",
                        key = "tabsHover",
                        label = L["Tabs on mouseover"],
                        desc = L["The tab column stays hidden until the mouse is over the tracker. It shows only while the tracker is visible, and leaves with the tracker's fade."],
                    },
                    {
                        type = "toggle",
                        key = "matchAccent",
                        label = L["Match Daylight's accent"],
                        desc = L["Ticks, bars and highlights in the docked guide use Daylight UI's accent. Off keeps Polestar's accent. The tracker header and tabs always use Daylight's accent."],
                    },
                    {
                        type = "dropdown",
                        key = "progressBar",
                        label = L["Completion bar"],
                        desc = L["Icon row draws a line under the icons. Under the guide uses Polestar's bar and percent at the bottom."],
                        values = { off = L["Off"], row = L["Icon row"], bottom = L["Under the guide"] },
                        order = { "off", "row", "bottom" },
                        fallback = "row",
                    },
                    {
                        type = "slider",
                        key = "boxGap",
                        label = L["Gap between boxes"],
                        desc = L["Space between the guide, the journey and the quest list, in pixels. 0 keeps the boxes touching."],
                        min = 0, max = 40, step = 1, unit = "px",
                    },
                    {
                        type = "dropdown",
                        key = "noticePlace",
                        label = L["Level-up notice"],
                        desc = L["Center of the screen shows the heads-up card on its own, in the quest tracker's look. Polestar's setting uses Where it shows in Polestar's Alerts and toasts: above the window, below it, or its own spot."],
                        values = { center = L["Center of the screen"], polestar = L["Polestar's setting"] },
                        order = { "center", "polestar" },
                        fallback = "center",
                    },
                    {
                        type = "slider",
                        key = "noticeScale",
                        label = L["Level-up notice scale"],
                        desc = L["Size of the heads-up card while Level-up notice is Center of the screen. 1 keeps the size Polestar gives it."],
                        min = 0.5, max = 2, step = 0.05, unit = "x",
                        hidden = function(get) return get("noticePlace") == "polestar" end,
                    },
                    {
                        type = "toggle",
                        key = "noticeFree",
                        label = L["Move the level-up notice"],
                        desc = L["Drag the heads-up card to place it. Until it is moved, it stays in the center of the screen."],
                        hidden = function(get) return get("noticePlace") == "polestar" end,
                    },
                    {
                        type = "button",
                        label = L["Reset level-up notice position"],
                        text = L["Reset"],
                        desc = L["Puts the heads-up card back in the center of the screen."],
                        hidden = function(get) return get("noticePlace") == "polestar" or get("noticeFree") ~= true end,
                        func = function() if ns.ResetNotice then ns.ResetNotice() end end,
                    },
                },
            },
            {
                label = L["Text"],
                items = textItems,
            },
        },
    } } },
}

local plugin
if ns.Hub then
    plugin = ns.Hub.Join({
        addon = ADDON,
        dui = DUI,
        plugin = pluginSpec,
        module = moduleSpec,
        hubIcon = ICON,
    })
else
    plugin = DUI:RegisterPlugin(ADDON, pluginSpec)
    if plugin and not plugin.off then DUI:RegisterModule(ADDON, moduleSpec) end
end
if not plugin or plugin.off then return end

ns.name = ADDON
ns.API = API
ns.me = API.For(ADDON)
ns.DUI = DUI

function ns.Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- Polestar retexts addon fonts only when the path starts with Interface\AddOns\. SharedMedia often stores Addons.
function ns.AddonPath(file)
    if type(file) ~= "string" then return file end
    local rest = file:match("^[Ii][Nn][Tt][Ee][Rr][Ff][Aa][Cc][Ee][\\/][Aa][Dd][Dd][Oo][Nn][Ss][\\/](.+)$")
    return rest and ("Interface\\AddOns\\" .. rest) or file
end

function ns.Number(v)
    v = ns.Plain(v)
    if type(v) == "number" and v == v and math.abs(v) < math.huge then return v end
end

function ns.Shown()
    return API.GetSetting(ADDON, "show") ~= false
end

function ns.CurrentOnly()
    return API.GetSetting(ADDON, "currentOnly") == true
end

function ns.PauseOnFold()
    return API.GetSetting(ADDON, "pauseOnFold") == true
end

function ns.AutoTurninButton()
    return API.GetSetting(ADDON, "autoTurninButton") ~= false
end

function ns.ShowQuests()
    return API.GetSetting(ADDON, "showQuests") ~= false
end

function ns.MatchAccent()
    return API.GetSetting(ADDON, "matchAccent") ~= false
end

function ns.AutoHeight()
    return API.GetSetting(ADDON, "autoHeight") ~= false
end

function ns.BelowQuests()
    return API.GetSetting(ADDON, "dockSide") == "below"
end

function ns.BoxGap()
    local n = tonumber(API.GetSetting(ADDON, "boxGap")) or 0
    if n < 0 then n = 0 end
    if n > 40 then n = 40 end
    return n
end

function ns.MaxHeight()
    local n = tonumber(API.GetSetting(ADDON, "maxHeight")) or 320
    if n < 120 then n = 120 end
    if n > 600 then n = 600 end
    if ns.AutoHeight() then
        local screen = UIParent and UIParent:GetHeight() or 800
        return math.max(n, screen)
    end
    return n
end

-- On-screen sizes. The guide frame is scaled to the tracker's width, so a later step divides by that scale.
function ns.TextLook()
    local Style = DUI.Style
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    local scale = type(g) == "table" and tonumber(g.fontScale) or 1
    if not scale or scale <= 0 then scale = 1 end
    local file, body, title
    if API.GetSetting(ADDON, "matchFont") ~= false then
        file = Style.FontFile and Style.FontFile("quests.font") or Style.FONT
        body = (tonumber(API.GetSetting("Quests", "sizes.objective")) or 11) * scale
        title = (tonumber(API.GetSetting("Quests", "sizes.title")) or 12) * scale
    else
        file = API.FontFile(API.GetSetting(ADDON, "font") or "general")
        body = (tonumber(API.GetSetting(ADDON, "textSize")) or 12) * scale
        title = (tonumber(API.GetSetting(ADDON, "titleSize")) or 13) * scale
    end
    local flags = Style.Outline and Style.Outline() or ""
    local shadow = (type(g) == "table" and g.textShadow == false) and 0 or (Style.TEXT_SHADOW and Style.TEXT_SHADOW[3]) or 0
    return ns.AddonPath(file), body, title, flags, shadow
end

function ns.TextSig()
    local file, body, title, flags = ns.TextLook()
    return string.format("%s|%.1f|%.1f|%s", tostring(file), body or 0, title or 0, tostring(flags))
end
