-- ConjureClock: the movable on-screen indicator.

local ADDON, ns = ...
local Ind = {}
ns.Indicator = Ind

local ROW_H, PAD, WIDTH = 18, 6, 200
local format = string.format

local function classColor(class)
	local c
	if class then
		if C_ClassColor and C_ClassColor.GetClassColor then c = C_ClassColor.GetClassColor(class) end
		c = c or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
	end
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

function Ind:Create()
	if self.frame then return end
	local f = CreateFrame("Frame", "ConjureClockIndicator", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	self.frame = f
	f:SetSize(WIDTH, ROW_H + PAD * 2)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(fr)
		if not ns.settings.locked then fr:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(fr)
		fr:StopMovingOrSizing()
		Ind:SavePosition()
	end)
	f:SetScript("OnEnter", function(fr) Ind:ShowTooltip(fr) end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)

	if f.SetBackdrop then
		f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		f:SetBackdropColor(0, 0, 0, 0.6)
		f:SetBackdropBorderColor(0.41, 0.8, 0.94, 0.8)
	end

	-- Red pulse used when a warning fires.
	local glow = f:CreateTexture(nil, "OVERLAY")
	glow:SetAllPoints()
	glow:SetColorTexture(1, 0.2, 0.1, 0.35)
	glow:SetBlendMode("ADD")
	glow:SetAlpha(0)
	local ag = glow:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local a = ag:CreateAnimation("Alpha")
	a:SetFromAlpha(0)
	a:SetToAlpha(1)
	a:SetDuration(0.35)
	ag:SetScript("OnStop", function() glow:SetAlpha(0) end)
	self.glow, self.flashAnim = glow, ag

	local ph = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	ph:SetPoint("LEFT", PAD, 0)
	ph:SetPoint("RIGHT", -PAD, 0)
	ph:SetJustifyH("LEFT")
	self.placeholder = ph

	self.rows = {}
	self:RestorePosition()
	self:ApplySettings()
	f:Hide()
end

function Ind:GetRow(i)
	local r = self.rows[i]
	if r then return r end
	local f = self.frame
	r = {}
	r.icon = f:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(ROW_H - 2, ROW_H - 2)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.time = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.time:SetJustifyH("RIGHT")
	r.time:SetHeight(ROW_H)
	r.time:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -PAD - (i - 1) * ROW_H)
	r.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetJustifyH("LEFT")
	r.name:SetHeight(ROW_H)
	r.name:SetWordWrap(false)
	self.rows[i] = r
	return r
end

function Ind:Update(list)
	local f = self.frame
	if not f then return end
	local s = ns.settings
	self.list = list

	local n = #list
	if n > 1 and not s.showAll then n = 1 end

	for i = n + 1, #self.rows do
		local r = self.rows[i]
		r.icon:Hide()
		r.name:Hide()
		r.time:Hide()
	end

	if n == 0 then
		if not s.enabled then
			f:Hide()
			return
		elseif not s.locked then
			self.placeholder:SetText("ConjureClock  |cff888888drag me, then /cc lock|r")
		elseif s.showWhenEmpty then
			self.placeholder:SetText("|cff888888No conjured timers|r")
		else
			f:Hide()
			return
		end
		self.placeholder:Show()
		f:SetHeight(ROW_H + PAD * 2)
		f:Show()
		return
	end
	self.placeholder:Hide()

	local warnHi, warnLo = ns:WarnRange()
	for i = 1, n do
		local a, r = list[i], self:GetRow(i)
		local y = -PAD - (i - 1) * ROW_H

		r.name:ClearAllPoints()
		if s.showIcon and a.icon then
			r.icon:ClearAllPoints()
			r.icon:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 1)
			r.icon:SetTexture(a.icon)
			r.icon:Show()
			r.name:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + ROW_H + 2, y)
		else
			r.icon:Hide()
			r.name:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
		end
		r.name:SetPoint("RIGHT", r.time, "LEFT", -6, 0)
		r.name:SetText(format("%s |cffaaaaaa%d|r", a.displayName, a.count))
		r.name:SetTextColor(classColor(a.entry.class))
		r.name:Show()

		if a.remaining <= 0 then
			r.time:SetText("gone")
			r.time:SetTextColor(0.6, 0.6, 0.6)
		else
			r.time:SetText((a.src == "estimate" and "~" or "") .. ns.FormatTime(a.remaining))
			if warnLo > 0 and a.remaining <= warnLo then
				r.time:SetTextColor(1, 0.25, 0.2)
			elseif warnHi > 0 and a.remaining <= warnHi then
				r.time:SetTextColor(1, 0.82, 0)
			else
				r.time:SetTextColor(1, 1, 1)
			end
		end
		r.time:Show()
	end

	f:SetHeight(n * ROW_H + PAD * 2)
	f:Show()
end

function Ind:ShowTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine("ConjureClock")
	local list = self.list or {}
	if #list == 0 then
		GameTooltip:AddLine("No conjured items on other characters.", 0.8, 0.8, 0.8)
	end
	for _, a in ipairs(list) do
		local r, g, b = classColor(a.entry.class)
		GameTooltip:AddDoubleLine(a.displayName, a.remaining > 0 and ns.FormatTime(a.remaining) or "gone", r, g, b, 1, 1, 1)
		for _, it in ipairs(a.entry.items or {}) do
			GameTooltip:AddLine(format("   %dx %s", it.count or 1, it.name or "?"), 0.8, 0.8, 0.8)
		end
		GameTooltip:AddLine("   " .. ns:SourceText(a.src), 0.5, 0.5, 0.5)
	end
	GameTooltip:AddLine(" ")
	if not ns.settings.locked then GameTooltip:AddLine("Drag to move, then /cc lock", 0, 1, 0) end
	GameTooltip:AddLine("/cc for options", 0.5, 0.5, 0.5)
	GameTooltip:Show()
end

function Ind:Flash()
	if not (self.flashAnim and ns.settings.flash) then return end
	self.flashAnim:Play()
	C_Timer.After(3, function() self.flashAnim:Stop() end)
end

function Ind:SavePosition()
	local p, _, rp, x, y = self.frame:GetPoint(1)
	ns.db.point = { p, rp, x, y }
end

function Ind:RestorePosition()
	local f = self.frame
	f:ClearAllPoints()
	local p = ns.db.point
	if p then
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
	end
end

function Ind:ResetPosition()
	ns.db.point = nil
	if self.frame then self:RestorePosition() end
end

function Ind:ApplySettings()
	local f = self.frame
	if not f then return end
	f:SetScale(ns.settings.scale)
	f:SetAlpha(ns.settings.alpha)
end
