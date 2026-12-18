-- The guide frame, parented into the tracker's body.
--
-- Polestar keeps measuring and drawing.
-- While docked, its saved spot, scale and height cap are left alone, and put back when it floats.

local _, ns = ...
if not ns.me then return end

local function P()
    local p = _G.Polestar
    if type(p) ~= "table" or type(p.UI) ~= "table" then return nil end
    return p
end

local function Guide()
    local p = P()
    local gf = p and p.UI.GuideFrame
    if type(gf) ~= "table" or not gf.frame then return nil end
    return gf
end

local function StopDragging(frame, scripts)
    if not frame or not frame.GetScript then return end
    if frame:GetScript("OnDragStart") then
        scripts[#scripts + 1] = { frame, frame:GetScript("OnDragStart"), frame:GetScript("OnDragStop") }
        frame:SetScript("OnDragStart", nil)
        frame:SetScript("OnDragStop", nil)
        if frame.RegisterForDrag then frame:RegisterForDrag() end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        StopDragging(child, scripts)
    end
end

-- SPF already draws the journey under the guide. Polestar's own row would be a second one.
function ns.SpfJourneyShown()
    local holder = _G.DaylightUISPFJourneyTracker
    if not (holder and holder.GetChildren) then return false end
    for _, child in ipairs({ holder:GetChildren() }) do
        if child.IsShown and child:IsShown() and (child:GetHeight() or 0) > 8 then return true end
    end
    return false
end

function ns.Attach(holder)
    local p, gf = P(), Guide()
    if not (p and gf) or gf.dock then return nil end
    local frame = gf.frame
    local original = {
        parent = frame:GetParent(),
        strata = frame:GetFrameStrata(),
        level = frame:GetFrameLevel(),
        layout = gf.Layout,
        applyScale = gf.ApplyScale,
        applyPosition = gf.ApplyPosition,
        savePosition = gf.SavePosition,
        barsBottom = gf.BarsBottom,
    }
    local dragging, gripScripts = {}, {}
    local adapter = { frame = frame, holder = holder, docked = true, height = 0 }
    gf.dock = adapter

    -- Polestar keeps drawing this way on its own. Toggling the look from our layout made the frame flash.
    if type(p.Get) == "function" and not adapter.reading then
        local read = p.Get
        adapter.reading = true
        function p.Get(key, ...)
            if adapter.docked and key == "ui.style" then return "transparent" end
            if adapter.docked and key == "ui.barShown" then return true end
            if adapter.docked and key == "ui.upcoming" and ns.CurrentOnly and ns.CurrentOnly() then return 0 end
            return read(key, ...)
        end
    end

    local seen = {}
    local function OnGuide(fs)
        local region = fs
        for _ = 1, 14 do
            if region == frame then return true end
            if type(region) ~= "table" or not region.GetParent then return false end
            region = region:GetParent()
        end
        return false
    end

    -- Quest text is the step's own lines. Everything under it, including drop notes, is an objective.
    local function Kind(fs, role)
        role = role or seen[fs]
        local group = gf.sized and gf.sized[fs]
        if group == "title" or role == "name" or role == "title" or role == "display" or role == "heading" or role == "cardTitle" or role == "hero" then
            return "title"
        end
        return "body"
    end

    local painting = false
    local watched = {}
    local function Face(fs, role)
        if painting or not adapter.docked or type(fs) ~= "table" or not fs.SetFont or not OnGuide(fs) then return end
        local file, body, title, flags, shadow = ns.TextLook()
        if type(file) ~= "string" then return end
        local frameScale = adapter.scale or frame:GetScale()
        if not frameScale or frameScale < 0.2 then frameScale = 1 end
        local size = (Kind(fs, role) == "title" and title or body) / frameScale
        size = math.max(6, math.floor(size * 2 + 0.5) / 2)
        local now, height, outline = fs:GetFont()
        if now == file and type(height) == "number" and math.abs(height - size) < 0.4 and (outline or "") == (flags or "") then
            return
        end
        painting = true
        local Style = DaylightUI and DaylightUI.Style
        if Style and Style.SetFace then
            Style.SetFace(fs, file, size, flags or "", shadow or 0)
        else
            fs:SetFont(file, size, flags or "")
        end
        painting = false
    end

    local function Watch(fs)
        if watched[fs] or type(fs) ~= "table" or not fs.SetFont then return end
        watched[fs] = true
        hooksecurefunc(fs, "SetFont", function(self)
            Face(self, seen[self])
        end)
    end

    -- Goal rows set their font once, then copy it with SetFont and skip Theme.Font. Catch both.
    local function Walk(region)
        if not region or region == frame then
            if region == frame and region.GetChildren then
                for _, child in ipairs({ region:GetChildren() }) do Walk(child) end
            end
            if region == frame and region.GetRegions then
                for _, child in ipairs({ region:GetRegions() }) do Walk(child) end
            end
            return
        end
        local kind = region.GetObjectType and region:GetObjectType()
        if kind == "FontString" then
            Watch(region)
            Face(region, seen[region])
            return
        end
        if kind == "EditBox" then return end
        if region.GetRegions then
            for _, child in ipairs({ region:GetRegions() }) do Walk(child) end
        end
        if region.GetChildren then
            for _, child in ipairs({ region:GetChildren() }) do Walk(child) end
        end
    end

    local function ApplyKnown()
        Walk(frame)
    end

    local theme = p.Theme
    if theme and type(theme.Font) == "function" and not adapter.fontHooked then
        adapter.fontHooked = true
        local paint = theme.Font
        function theme.Font(fs, role, ...)
            local out = paint(fs, role, ...)
            if type(fs) == "table" and fs.SetFont and OnGuide(fs) then
                seen[fs] = role or "goal"
                Watch(fs)
                Face(fs, role)
            end
            return out
        end
    end
    adapter.ApplyFonts = ApplyKnown

    local pane = CreateFrame("ScrollFrame", nil, holder)
    pane:SetPoint("TOPLEFT")
    pane:SetPoint("BOTTOMRIGHT")
    local empty = CreateFrame("Frame", nil, pane)
    empty:SetSize(1, 1)
    empty:Hide()
    local content = CreateFrame("Frame", nil, pane)
    content:SetSize(1, 1)
    pane:SetScrollChild(content)
    frame:SetParent(content)
    frame:SetClampedToScreen(false)
    frame:SetMovable(false)
    frame:SetFrameStrata(holder:GetFrameStrata())
    frame:SetFrameLevel(holder:GetFrameLevel() + 1)
    StopDragging(frame, dragging)

    if gf.grip then
        for _, event in ipairs({ "OnMouseDown", "OnMouseUp", "OnHide", "OnUpdate" }) do
            gripScripts[#gripScripts + 1] = { event, gf.grip:GetScript(event) }
        end
        gf.grip:SetScript("OnMouseDown", nil)
        gf.grip:SetScript("OnMouseUp", nil)
        gf.grip:SetScript("OnHide", nil)
        gf.grip:SetScript("OnUpdate", nil)
        gf.grip:EnableMouse(false)
        gf.grip:Hide()
        hooksecurefunc(gf.grip, "Show", function(self)
            if adapter.docked then self:Hide() end
        end)
        hooksecurefunc(gf.grip, "EnableMouse", function(self, value)
            if adapter.docked and value then self:EnableMouse(false) end
        end)
        if gf.ApplyLock then
            hooksecurefunc(gf, "ApplyLock", function()
                if not adapter.docked then return end
                gf.grip:EnableMouse(false)
                gf.grip:Hide()
            end)
        end
    end

    local function Parts()
        if type(gf.parts) == "table" then return gf.parts end
        if type(gf.SkinParts) ~= "function" then return nil end
        local ok, parts = pcall(gf.SkinParts)
        if ok and type(parts) == "table" then return parts end
    end

    -- The tracker's header replaces Polestar's bar. Hiding is one-way while docked: showing it again for each layout was the flicker.
    local kept = {}
    local function KeepHidden(f)
        if not f or kept[f] or not f.Hide then return end
        kept[f] = true
        hooksecurefunc(f, "Show", function(self)
            if adapter.docked then self:Hide() end
        end)
    end

    local function HideOutside()
        local styles = gf.TabStyleFrames and gf.TabStyleFrames()
        if type(styles) ~= "table" then return end
        for _, key in ipairs({ "side", "edge", "switch" }) do
            local f = styles[key]
            KeepHidden(f)
            if f and f.Hide then f:Hide() end
        end
    end

    -- The hidden title bar sits above the step. Its real height is the gap down to the step, not the bar's own height from an earlier layout.
    local function ContentGap()
        local parts = Parts()
        local view = parts and parts.view
        if not (view and view.GetTop and frame.GetTop) then return nil end
        local vt, ft = ns.Plain(view:GetTop()), ns.Plain(frame:GetTop())
        if type(vt) ~= "number" or type(ft) ~= "number" then return nil end
        local fs = ns.Plain(frame:GetEffectiveScale()) or 1
        local vs = ns.Plain(view:GetEffectiveScale()) or fs
        if fs < 0.05 then return nil end
        local gap = (ft * fs - vt * vs) / fs
        local frameH = ns.Plain(frame:GetHeight()) or 0
        if gap ~= gap or gap < 0 or gap > frameH then return nil end
        return gap
    end

    -- Polestar keeps the pace line to two lines and then sizes the row for one extra line.
    -- In the narrow tracker it needs more, and the next XP tick sizes it back, so the row jumps.
    local function OpenFooter()
        local xp = gf.xp
        local text = xp and xp.Text
        if not (text and text.SetMaxLines) then return end
        text:SetWordWrap(true)
        text:SetMaxLines(0)
    end

    local function FitFooter()
        if not adapter.docked then return 0 end
        local xp = gf.xp
        if not (xp and xp.GetHeight and xp.Text and xp.Text.GetStringHeight) then return 0 end
        if xp.IsShown and not xp:IsShown() then return 0 end
        OpenFooter()
        local textH = ns.Plain(xp.Text:GetStringHeight())
        if type(textH) ~= "number" or textH < 1 then return 0 end
        local restH = 0
        if xp.Rest and xp.Rest.IsShown and xp.Rest:IsShown() and xp.Rest.GetStringHeight then
            local rh = ns.Plain(xp.Rest:GetStringHeight())
            if type(rh) == "number" and rh > 0 then restH = rh + 8 end
        end
        local need = math.ceil(textH + restH + 10)
        local lineH = ns.Plain(xp.Text:GetLineHeight()) or 14
        local kept = adapter.footerH
        if kept and need > kept then
            adapter.footerH = need
        elseif kept and kept - need < lineH then
            need = kept
        else
            adapter.footerH = need
        end
        local have = ns.Plain(xp:GetHeight()) or 0
        local extra = need - have
        if extra < 1 then return 0 end
        xp:SetHeight(have + extra)
        local parts = Parts()
        local body = parts and parts.body
        if body and body.SetHeight then
            body:SetHeight((ns.Plain(body:GetHeight()) or 0) + extra)
        end
        local view = parts and parts.view
        if view and view.SetHeight then
            view:SetHeight((ns.Plain(view:GetHeight()) or 0) + extra)
        end
        frame:SetHeight((ns.Plain(frame:GetHeight()) or 0) + extra)
        return extra
    end

    local function NavHeight()
        local parts = Parts()
        local nav = parts and parts.nav
        if not (nav and nav.GetHeight and nav.IsShown and nav:IsShown()) then return 0 end
        local h = ns.Plain(nav:GetHeight()) or 0
        if h < 1 then return 0 end
        return h
    end

    -- The Daylight header carries the guide name and the tab icons, so Polestar's own strip stays out of view.
    local function NoteChrome()
        local parts = Parts()
        local strip = parts and parts.strip
        local h = strip and ns.Plain(strip:GetHeight()) or 0
        if h > 1 then adapter.chromeH = h end
    end

    -- Polestar keeps a step title on one line and cuts it. While docked it wraps, and the header grows with GetStringHeight.
    local function WrapTitle(on)
        local parts = Parts()
        local name = parts and parts.person and parts.person.Name
        if not (name and name.SetWordWrap) then return end
        name:SetWordWrap(on and true or false)
        if name.SetJustifyV then name:SetJustifyV(on and "TOP" or "MIDDLE") end
        if on and name.SetMaxLines then name:SetMaxLines(0) end
    end

    local function ProgressChoice()
        local v = ns.API.GetSetting(ns.name, "progressBar")
        if v == "off" or v == "row" or v == "bottom" then return v end
        if v == false then return "off" end
        return "row"
    end

    if type(gf.Shows) == "function" then
        local shows = gf.Shows
        gf.Shows = function(name, default, ...)
            if name == "journey" and adapter.docked and ns.SpfJourneyShown() then return false end
            if name == "progressFoot" and adapter.docked and ProgressChoice() == "bottom" then return true end
            return shows(name, default, ...)
        end
    end

    -- Atlas drops the step arrows when the title needs the room, and paints its emblem there.
    -- The Daylight header already has the guide name, so the arrows come back and the emblem goes.
    local function ShowStepArrows(nav)
        local steps = nav and nav.Steps
        local prev, nxt = nav and nav.Prev, nav and nav.Next
        local count = steps and steps.Count
        if not (steps and prev and nxt and count) then return end
        local menu = nav.Menu
        if menu and menu.GetRegions then
            for _, region in ipairs({ menu:GetRegions() }) do
                if region.GetPoint and region.GetNumPoints and region:GetNumPoints() >= 1 then
                    local point, rel = region:GetPoint(1)
                    if point == "LEFT" and rel == nav then
                        region:Hide()
                        if not region.psDropped then
                            region.psDropped = true
                            hooksecurefunc(region, "Show", function(self)
                                if adapter.docked then self:Hide() end
                            end)
                        end
                    end
                end
            end
        end
        prev:Show()
        nxt:Show()
        local gap, inner = 8, 6
        prev:ClearAllPoints()
        prev:SetPoint("LEFT", steps, "LEFT", 0, 0)
        count:ClearAllPoints()
        count:SetPoint("LEFT", prev, "RIGHT", inner, 0)
        nxt:ClearAllPoints()
        nxt:SetPoint("LEFT", count, "RIGHT", inner, 0)
        local textW = count.GetUnboundedStringWidth and count:GetUnboundedStringWidth() or count:GetStringWidth() or 36
        if not textW or textW < 28 then textW = 28 end
        steps:SetWidth(24 + inner + textW + inner + 24)
        steps:ClearAllPoints()
        steps:SetPoint("LEFT", nav, "LEFT", 8, 0)
        local anchor = nav.Menu
        local row = nav.psButtons or { nav.Lookup, nav.Report, nav.Nearby, nav.AllSteps }
        for _, b in ipairs(row) do
            if b and b.IsShown and b:IsShown() and anchor then
                b:ClearAllPoints()
                b:SetPoint("RIGHT", anchor, "LEFT", -gap, 0)
                anchor = b
            end
        end
        if nav.Skip and nav.Skip:IsShown() and anchor then
            nav.Skip:ClearAllPoints()
            nav.Skip:SetPoint("RIGHT", anchor, "LEFT", -gap, 0)
        end
    end

    local function PaintCompletion()
        local parts = Parts()
        local nav = parts and parts.nav
        if not nav then return end
        local bar = nav.psDaylightProgress
        local on = adapter.docked and ProgressChoice() == "row"
        local foot = parts.foot
        local done = foot and tonumber(foot.psDone) or 0
        local total = foot and tonumber(foot.psTotal) or 0
        local frac = (on and total > 0) and math.min(1, math.max(0, done / total)) or 0
        local width = (nav.GetWidth and nav:GetWidth()) or 0
        if frac <= 0 or width < 4 then
            if bar then bar:Hide() end
            return
        end
        if not bar then
            bar = nav:CreateTexture(nil, "ARTWORK", nil, 7)
            bar:SetTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetHeight(2)
            nav.psDaylightProgress = bar
        end
        local r, g, b = 1, 0.82, 0
        if ns.API.Accent then r, g, b = ns.API.Accent() end
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", 0, 0)
        bar:SetWidth(math.max(1, width * frac))
        bar:SetVertexColor(r, g, b, 1)
        bar:Show()
    end

    local function HoldChrome()
        local parts = Parts()
        local strip, nav = parts and parts.strip, parts and parts.nav
        if strip and strip:IsShown() then strip:Hide() end
        if nav and nav.Show and not (gf.Minimal and gf.Minimal()) then nav:Show() end
        if nav and nav.Title and nav.Title.Hide then nav.Title:Hide() end
        if nav then ShowStepArrows(nav) end
        PaintCompletion()
        if parts and parts.band and parts.band.Hide then parts.band:Hide() end
        if gf.veil and gf.veil.Hide then gf.veil:Hide() end
        HideOutside()
        adapter.dressed = true
    end

    local function Reach()
        local left, top = 0, 0
        if not adapter.dressed and gf.TabsOutside then left, top = gf.TabsOutside() end
        local bottom = gf.Below and gf.Below() or 0
        if adapter.dressed then return left, top, bottom end
        local theme = p.Theme
        if theme and theme.SkinHookValue then
            local ran, edge = theme.SkinHookValue("guideAnchor")
            if ran and type(edge) == "table" and edge ~= frame and edge.GetTop and edge:IsShown() then
                local at, ft = edge:GetTop(), frame:GetTop()
                if at and ft then
                    local scale = frame:GetEffectiveScale()
                    top = math.max(top, (at * edge:GetEffectiveScale() - ft * scale) / math.max(0.01, scale))
                end
            end
        end
        return left, top, bottom
    end

    local placing, layingOut = false, false
    function adapter:Place()
        if not self.docked or placing or InCombatLockdown() then return end
        local width = holder:GetWidth()
        if not width or width < 2 then return end
        placing = true
        local minW = p.UI.MIN_WIDTH or 260
        local scale = width / math.max(minW, frame:GetWidth() or minW)
        self.scale = scale
        if math.abs((frame:GetScale() or 1) - scale) > 0.001 then frame:SetScale(scale) end
        local left, top, bottom = Reach()
        self.tabTop = top * scale
        self.layoutBottom = bottom * scale
        pane:ClearAllPoints()
        pane:SetPoint("TOPLEFT", holder, "TOPLEFT", -left * scale, 0)
        pane:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")
        content:SetWidth(width + left * scale)
        local shift = (self.dressed and self.chromeH and self.chromeH > 1) and (self.chromeH * scale) or 0
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", left, -top + shift)
        if self.dressed then HideOutside() end
        placing = false
    end

    pane:SetScript("OnMouseWheel", function(self, delta)
        local offset = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(adapter.overflow or 0, offset - delta * 40)))
    end)

    gf.Layout = function(...)
        if not adapter.docked then return original.layout(...) end
        if layingOut or not adapter.available then return original.layout(...) end
        local db = p.DB and p.DB()
        if type(db) ~= "table" or type(db.settings) ~= "table" then return original.layout(...) end
        local settings = db.settings
        local oldUI = settings.ui
        local ui = oldUI or {}
        settings.ui = ui
        local oldCap, oldGrow, oldMode = ui.maxHeight, ui.growUp, ui.heightMode
        local screen = (UIParent:GetHeight() or 1) * (UIParent:GetEffectiveScale() or 1)
        local _, top, bottom = Reach()
        local room = math.max(1, adapter.available - ((top or 0) + (bottom or 0)) * (frame:GetScale() or 1))
        -- Past this room the goals scroll inside the guide and the progress bar stays at the bottom.
        -- A taller cap pushed the bar below the tracker's visible edge.
        local fraction = room * (holder:GetEffectiveScale() or 1) / math.max(1, screen)
        ui.maxHeight = math.max(0.08, math.min(0.9, fraction))
        ui.growUp = false
        ui.heightMode = "fit"
        adapter.dressed = true
        layingOut = true
        WrapTitle(true)
        OpenFooter()
        if adapter.ApplyFonts then adapter.ApplyFonts() end
        local ok, err = pcall(original.layout, ...)
        if ok then
            NoteChrome()
            HoldChrome()
            -- One pass so the bare window sticks. ApplyStyle lays out again; layingOut keeps that on the original.
            if not adapter.styled and gf.ApplyStyle then
                adapter.styled = true
                pcall(gf.ApplyStyle)
                NoteChrome()
                HoldChrome()
            end
            -- Polestar's own layout just set the pace row short. Grow it before this returns,
            -- or the next XP tick shows the short row and the tick after shows the tall one.
            FitFooter()
        end
        layingOut = false
        ui.maxHeight, ui.growUp, ui.heightMode = oldCap, oldGrow, oldMode
        settings.ui = oldUI
        if not ok then error(err, 0) end
    end

    if original.barsBottom then
        gf.BarsBottom = function(...)
            if adapter.docked then return false end
            return original.barsBottom(...)
        end
    end

    function adapter:SetRoom(room)
        self.available = room
    end

    function adapter:Measure()
        PaintCompletion()
        local extra = FitFooter()
        local frameH = frame:GetHeight() or 0
        if extra < 1 and self.seenH and math.abs(frameH - self.seenH) < 1 and self.height then return end
        self.seenH = frameH
        local scaleNow = self.scale or frame:GetScale() or 1
        local chrome = (self.dressed and self.chromeH and self.chromeH > 1) and (self.chromeH * scaleNow) or 0
        local natural = math.max(1, (frame:GetHeight() or 0) * scaleNow + (self.tabTop or 0) + (self.layoutBottom or 0) - chrome)
        content:SetHeight(math.max(1, natural))
        local height = self.available and math.min(natural, self.available) or natural
        self.overflow = math.max(0, natural - height)
        pane:EnableMouseWheel(self.overflow > 0.5)
        if self.overflow < 0.5 then
            pane:SetVerticalScroll(0)
        else
            pane:SetVerticalScroll(math.min(pane:GetVerticalScroll() or 0, self.overflow))
        end
        holder:SetHeight(math.max(1, height))
        self.height = height
    end

    -- Hiding and showing in the same frame does not repaint a scroll child.
    -- Folding leaves the body hidden, unfolding shows it on a later frame. That
    -- is the only thing that has put the step on screen after a reload.
    function adapter:Blink()
        if self.blinked or self.holding or not self.docked or InCombatLockdown() then return end
        if (self.height or 0) < 20 then return end
        self.holding = true
        holder:Hide()
        C_Timer.After(0.05, function()
            adapter.holding = false
            if not adapter.docked then return end
            if InCombatLockdown() then return end
            adapter.blinked = true
            adapter.chromeH = nil
            adapter.seenH = nil
            holder:Show()
            if ns.Refresh then ns.Refresh(true) end
        end)
    end

    -- A hidden window skips its own updates. Folding shows it again, which is why
    -- the step appears only then. Draw it once it is logged in, before the dock measures.
    function adapter:Wake()
        if not self.docked or layingOut then return end
        if frame.IsShown and not frame:IsShown() then frame:Show() end
        if self:Ready() then return end
        if not (gf.Render and p.IsLoggedIn and p.IsLoggedIn()) then return end
        layingOut = true
        pcall(gf.Render)
        layingOut = false
    end

    function adapter:Layout()
        if not self.docked or InCombatLockdown() then return end
        self:Wake()
        self:Place()
        gf.Layout()
        local gap = ContentGap()
        if gap and gap > 1 then
            self.chromeH = math.max(0, gap - NavHeight())
        else
            NoteChrome()
        end
        self:Place()
        self.seenH = nil
        self:Measure()
    end

    function adapter:Height()
        return self.height or 0
    end

    -- The body can be tall before the step is written into it. Ready means the title is actually there.
    function adapter:Ready()
        local parts = Parts()
        local function shownText(fs)
            if not (fs and fs.GetText and fs.IsShown and fs:IsShown()) then return false end
            local text = fs:GetText()
            return type(text) == "string" and text ~= ""
        end
        local person = parts and parts.person
        if person and shownText(person.Name) then return true end
        local empty = parts and parts.empty
        if empty and shownText(empty.Title) then return true end
        return false
    end

    gf.ApplyScale = function(...)
        if adapter.docked then adapter:Place() else return original.applyScale(...) end
    end
    local following = false
    gf.ApplyPosition = function(...)
        if not adapter.docked then return original.applyPosition(...) end
        adapter:Place()
        if following or not gf.DockFollow then return end
        following = true
        pcall(gf.DockFollow)
        following = false
    end
    gf.SavePosition = function(...)
        if not adapter.docked then return original.savePosition(...) end
    end

    function adapter:Float()
        if not self.docked or InCombatLockdown() then return false end
        self.dressed = false
        self.styled = nil
        self.chromeH = nil
        self.clipped = nil
        self.footerH = nil
        self.blinked = nil
        self.holding = false
        self.scale = nil
        self.docked = false
        PaintCompletion()
        WrapTitle(false)
        local xpText = gf.xp and gf.xp.Text
        if xpText and xpText.SetMaxLines then
            xpText:SetWordWrap(true)
            xpText:SetMaxLines(2)
        end
        local theme = p.Theme
        if theme and theme.Font then
            for fs, role in pairs(seen) do
                if type(fs) == "table" and fs.SetFont then theme.Font(fs, role) end
            end
        end
        local parts = Parts()
        if parts and parts.nav then parts.nav:Show() end
        frame:SetParent(original.parent or UIParent)
        pane:SetScrollChild(empty)
        pane:Hide()
        frame:SetFrameStrata(original.strata)
        frame:SetFrameLevel(original.level)
        frame:SetClampedToScreen(true)
        frame:SetMovable(true)
        frame:SetScale((p.Get and p.Get("ui.scale")) or 1)
        for _, entry in ipairs(dragging) do
            entry[1]:RegisterForDrag("LeftButton")
            entry[1]:SetScript("OnDragStart", entry[2])
            entry[1]:SetScript("OnDragStop", entry[3])
        end
        if gf.grip then
            for _, saved in ipairs(gripScripts) do gf.grip:SetScript(saved[1], saved[2]) end
            gf.grip:EnableMouse(true)
        end
        if original.applyPosition then original.applyPosition() end
        if gf.ApplyLock then gf.ApplyLock() end
        if gf.ApplyStyle then
            gf.ApplyStyle()
        else
            if original.layout then original.layout() end
            if p.Theme and p.Theme.Repaint then p.Theme.Repaint(frame) end
        end
        if gf.ApplyVisibility then gf.ApplyVisibility() end
        return true
    end

    function adapter:Dock()
        if self.docked or InCombatLockdown() then return false end
        self.docked = true
        pane:SetScrollChild(content)
        pane:Show()
        frame:SetParent(content)
        frame:SetClampedToScreen(false)
        frame:SetMovable(false)
        frame:SetFrameStrata(holder:GetFrameStrata())
        frame:SetFrameLevel(holder:GetFrameLevel() + 1)
        local unused = {}
        StopDragging(frame, unused)
        if gf.grip then
            gf.grip:EnableMouse(false)
            gf.grip:Hide()
        end
        if gf.ApplyLock then gf.ApplyLock() end
        self:Place()
        return true
    end

    if p.On then
        p.On("SETTING_CHANGED", function(path)
            if path == "ui.shown" or path == "ui.width" or path == "ui.scale" then
                if ns.Refresh then ns.Refresh(true) end
            end
        end)
        p.On("GUIDE_CHANGED", function()
            if ns.Refresh then ns.Refresh(true) end
        end)
        p.On("STEP_CHANGED", function()
            if ns.Refresh then ns.Refresh(false) end
        end)
    end

    return adapter
end
