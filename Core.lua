-- ConjureClock
-- Counts down conjured items left on your other characters and warns before they vanish.
--
-- How expiry is worked out, best source first:
--   1. "item"     The item's own remaining duration, read from its tooltip on the
--                 owning character and saved as an absolute time.
--   2. "logout"   The recorded logout time plus the offline limit (default 15 min).
--   3. "estimate" No logout was recorded (crash, disconnect), so the last heartbeat
--                 (every 30 s while that character was online) plus the offline limit.
-- When more than one applies, the earliest time wins, since that's when the items go.

local ADDON, ns = ...
ConjureClock = ns -- global handle for /dump and debugging

local floor, format, time = math.floor, string.format, time

ns.DEFAULTS = {
	enabled = true,
	offlineMinutes = 15,
	includeSelf = false,

	locked = false,
	showAll = true,
	showIcon = true,
	showWhenEmpty = false,
	flash = true,
	scale = 1.0,
	alpha = 1.0,

	warn1 = 5,
	warn2 = 2,
	warn3 = 1,
	screenWarning = true,
	chatWarning = true,
	soundEnabled = true,
	sound = "RAID_WARNING",
	soundChannel = "Master",
	soundRepeat = 1,
	soundFile = "",

	keepExpiredSeconds = 120,
}

local function soundKit(name, fallback)
	return (SOUNDKIT and SOUNDKIT[name]) or fallback
end

ns.SOUNDS = {
	{ key = "RAID_WARNING", label = "Raid warning", id = soundKit("RAID_WARNING", 8959) },
	{ key = "READY_CHECK", label = "Ready check", id = soundKit("READY_CHECK", 8960) },
	{ key = "ALARM", label = "Alarm clock", id = soundKit("ALARM_CLOCK_WARNING_3", 12889) },
	{ key = "WHISPER", label = "Whisper", id = soundKit("TELL_MESSAGE", 3081) },
	{ key = "CUSTOM", label = "Custom file (/cc soundfile)" },
}

ns.CHANNELS = {
	{ key = "Master", label = "Master" },
	{ key = "SFX", label = "Effects" },
	{ key = "Dialog", label = "Dialog" },
	{ key = "Ambience", label = "Ambience" },
	{ key = "Music", label = "Music" },
}

local DEMO_KEY = "Demo-ConjureClock"
local DEMO_ITEM = 8079 -- Conjured Crystal Water
local PREFIX = "|cff69ccf0ConjureClock|r: "

function ns.Print(_, msg)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------

function ns.FormatTime(sec)
	sec = floor(sec)
	if sec <= 0 then return "0:00" end
	if sec >= 3600 then
		return format("%dh %02dm", floor(sec / 3600), floor((sec % 3600) / 60))
	end
	return format("%d:%02d", floor(sec / 60), sec % 60)
end

function ns.FormatSpoken(sec)
	sec = floor(sec)
	if sec >= 60 then return format("%d min", floor((sec + 30) / 60)) end
	return format("%d sec", math.max(sec, 0))
end

function ns:SourceText(src)
	if src == "item" then return "Based on the item's own duration" end
	if src == "logout" then return format("Based on logout time + %d min", self.settings.offlineMinutes) end
	if src == "estimate" then return "Estimate: no logout recorded, using last time seen" end
	if src == "demo" then return "Demo timer" end
	return ""
end

---------------------------------------------------------------------------
-- Tooltip parsing
---------------------------------------------------------------------------

local CONJURED_TEXT = ITEM_CONJURED or "Conjured Item"

-- Turn a localized format such as "Duration: %d |4min:min;" into a Lua pattern.
local function fmtToPattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local s = fmt:gsub("|4([^:;]*):[^;]*;", "\001%1\002")
	s = s:gsub("%%d", "\003")
	s = s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	s = s:gsub("\001", ""):gsub("\002", "%%a*"):gsub("\003", "(%%d+)")
	return s
end

local DURATION_PATTERNS = {}
for _, spec in ipairs({
	{ "ITEM_DURATION_DAYS", 86400 },
	{ "ITEM_DURATION_HOURS", 3600 },
	{ "ITEM_DURATION_MIN", 60 },
	{ "ITEM_DURATION_SEC", 1 },
}) do
	local p = fmtToPattern(_G[spec[1]])
	if p then DURATION_PATTERNS[#DURATION_PATTERNS + 1] = { p, spec[2] } end
end

local UNIT_BY_LETTER = { d = 86400, h = 3600, m = 60, s = 1 }

local function parseDuration(text)
	for _, dp in ipairs(DURATION_PATTERNS) do
		local ok, n = pcall(string.match, text, dp[1])
		if ok and n then return tonumber(n) * dp[2] end
	end
	-- English fallback: "Duration: 14 min", "Duration: 2 hours"
	local n, unit = text:match("[Dd]uration:%s*(%d+)%s*(%a)")
	if n then
		local mult = UNIT_BY_LETTER[unit:lower()]
		if mult then return tonumber(n) * mult end
	end
end

local function getTooltipLines(bag, slot)
	if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return nil end
	local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
	if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
	local lines = {}
	for _, line in ipairs(data.lines) do
		local txt = line.leftText
		if type(txt) == "string" and not (issecretvalue and issecretvalue(txt)) then
			lines[#lines + 1] = txt
		end
	end
	return lines
end

local conjuredCache = {} -- itemID -> true/false

-- Returns isConjured, secondsRemaining (nil if the item shows no duration).
local function inspectSlot(bag, slot, itemID, itemName)
	if conjuredCache[itemID] == false then return false end
	local lines = getTooltipLines(bag, slot)
	if not lines then
		-- Can't read the tooltip; fall back to the name and don't cache the answer.
		return itemName and itemName:find("^Conjured ") ~= nil, nil
	end
	local conjured, remaining = false, nil
	for _, txt in ipairs(lines) do
		if txt:find(CONJURED_TEXT, 1, true) then
			conjured = true
		elseif not remaining then
			remaining = parseDuration(txt)
		end
	end
	if not conjured and itemName and itemName:find("^Conjured ") then conjured = true end
	conjuredCache[itemID] = conjured
	return conjured, remaining
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

function ns:InitDB()
	ConjureClockDB = ConjureClockDB or {}
	local db = ConjureClockDB
	db.settings = db.settings or {}
	for k, v in pairs(self.DEFAULTS) do
		if db.settings[k] == nil or type(db.settings[k]) ~= type(v) then db.settings[k] = v end
	end
	for k in pairs(db.settings) do
		if self.DEFAULTS[k] == nil then db.settings[k] = nil end
	end
	db.chars = db.chars or {}
	-- 0.1.0 keyed characters by first name, which isn't unique on WoW Forever.
	for key, e in pairs(db.chars) do
		if not (e.guid or e.fixedExpiry) then db.chars[key] = nil end
	end
	self.db, self.settings = db, db.settings
end

local function usable(v)
	return type(v) == "string" and v ~= "" and not (issecretvalue and issecretvalue(v))
end

-- WoW Forever names are "Main Secondary" with no realm, and only the pair is
-- unique, so characters are keyed by GUID. For display, take the longest name
-- any API offers (hopefully including the secondary name).
local function playerFullName()
	local best = UnitName("player")
	local function consider(v)
		if usable(v) and #v > #(best or "") then best = v end
	end
	if GetUnitName then consider(GetUnitName("player", true)) end
	if UnitFullName then
		local n, r = UnitFullName("player")
		consider(n)
		if usable(n) and usable(r) then consider(n .. " " .. r) end
	end
	if UnitNameUnmodified then consider((UnitNameUnmodified("player"))) end
	return best
end

function ns:IdentifyPlayer()
	local guid = UnitGUID("player")
	if not usable(guid) then guid = nil end
	local first = UnitName("player")
	local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName() or ""
	self.charName = playerFullName() or first
	self.charFirst = first
	self.charRealm = realm
	self.charGUID = guid
	self.charKey = guid or (self.charName .. "-" .. realm)
	self.charClass = select(2, UnitClass("player"))
	self.charClassName = UnitClass("player")
end

function ns:ScanBags()
	if not (self.db and self.charKey) then return end
	if InCombatLockdown() then
		self.scanPending = true
		return
	end
	self.scanPending = false

	local now = time()
	local items, byID = {}, {}
	local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
	for bag = 0, lastBag do
		local slots = C_Container.GetContainerNumSlots(bag) or 0
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				local name = info.itemName or (info.hyperlink and info.hyperlink:match("%[(.-)%]"))
				local conjured, remaining = inspectSlot(bag, slot, info.itemID, name)
				if conjured then
					local rec = byID[info.itemID]
					if not rec then
						rec = { itemID = info.itemID, icon = info.iconFileID, name = name or ("item " .. info.itemID), count = 0 }
						byID[info.itemID] = rec
						items[#items + 1] = rec
					end
					rec.count = rec.count + (info.stackCount or 1)
					if remaining then
						local exp = now + remaining
						if not rec.expires or exp < rec.expires then rec.expires = exp end
					end
				end
			end
		end
	end

	if #items == 0 then
		self.db.chars[self.charKey] = nil
	else
		local e = self.db.chars[self.charKey] or {}
		e.name, e.first, e.realm, e.class, e.className = self.charName, self.charFirst, self.charRealm, self.charClass, self.charClassName
		e.guid = self.charGUID or self.charKey
		e.level = UnitLevel("player")
		e.items = items
		e.lastSeen = now
		e.logoutTime = nil
		self.db.chars[self.charKey] = e
	end
end

function ns:Heartbeat()
	local e = self.db and self.charKey and self.db.chars[self.charKey]
	if e then e.lastSeen = time() end
	if self.scanPending then self:ScanBags() end
end

---------------------------------------------------------------------------
-- Expiry
---------------------------------------------------------------------------

function ns:GetExpiry(entry, online)
	if entry.fixedExpiry then return entry.fixedExpiry, "demo" end
	local best, src
	for _, it in ipairs(entry.items or {}) do
		if it.expires and (not best or it.expires < best) then best, src = it.expires, "item" end
	end
	if not online then
		local base, bsrc
		if entry.logoutTime then
			base, bsrc = entry.logoutTime, "logout"
		elseif entry.lastSeen then
			base, bsrc = entry.lastSeen, "estimate"
		end
		if base then
			local e = base + self.settings.offlineMinutes * 60
			if not best or e < best then best, src = e, bsrc end
		end
	end
	return best, src
end

function ns:DisplayName(key, e)
	local name = e.name or key
	if e.realm and e.realm ~= "" and e.realm ~= self.charRealm then name = name .. "-" .. e.realm end
	-- If another saved character (or the one you're on) shares this name, add the class.
	local clash = (self.charName == e.name and key ~= self.charKey)
	if not clash then
		for k2, e2 in pairs(self.db.chars) do
			if k2 ~= key and e2.name == e.name then clash = true break end
		end
	end
	if clash and e.className then name = format("%s (%s)", name, e.className) end
	return name
end

function ns:GetActive()
	local list, now = {}, time()
	if not self.db then return list end
	for key, e in pairs(self.db.chars) do
		local isSelf = key == self.charKey
		if not isSelf or self.settings.includeSelf then
			local exp, src = self:GetExpiry(e, isSelf)
			if exp then
				local remaining = exp - now
				if remaining < -self.settings.keepExpiredSeconds then
					self.db.chars[key] = nil
				else
					local count = 0
					local label
					for _, it in ipairs(e.items or {}) do count = count + (it.count or 1) end
					if e.items and #e.items == 1 then label = e.items[1].name else label = "conjured items" end
					local displayName = self:DisplayName(key, e)
					list[#list + 1] = {
						key = key, entry = e, expires = exp, remaining = remaining, src = src,
						count = count, label = label, displayName = displayName,
						icon = e.items and e.items[1] and e.items[1].icon,
					}
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.expires < b.expires end)
	return list
end

---------------------------------------------------------------------------
-- Warnings
---------------------------------------------------------------------------

function ns:Thresholds()
	local t = {}
	for _, k in ipairs({ "warn1", "warn2", "warn3" }) do
		local v = tonumber(self.settings[k]) or 0
		if v > 0 then t[#t + 1] = v * 60 end
	end
	table.sort(t, function(a, b) return a > b end)
	return t
end

function ns:WarnRange()
	local t = self:Thresholds()
	if #t == 0 then return 0, 0 end
	return t[1], t[#t]
end

function ns:SoundID(key)
	for _, s in ipairs(self.SOUNDS) do
		if s.key == key then return s.id end
	end
end

function ns:PlayAlert(preview)
	local s = self.settings
	if not preview and not s.soundEnabled then return end
	local function play()
		if s.sound == "CUSTOM" then
			if s.soundFile ~= "" then PlaySoundFile(s.soundFile, s.soundChannel) end
		else
			local id = self:SoundID(s.sound)
			if id then PlaySound(id, s.soundChannel) end
		end
	end
	local reps = preview and 1 or math.max(1, s.soundRepeat or 1)
	for i = 0, reps - 1 do
		C_Timer.After(i * 0.7, play)
	end
end

function ns:Warn(a)
	local s = self.settings
	local what = a.count > 0 and format("%d %s", a.count, a.label) or a.label
	local msg = format("%s's %s will vanish in %s%s. Log in to keep them.",
		a.displayName, what, a.src == "estimate" and "about " or "", self.FormatSpoken(a.remaining))
	if s.screenWarning then
		if RaidNotice_AddMessage and RaidWarningFrame then
			RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
		else
			UIErrorsFrame:AddMessage(msg, 1, 0.82, 0)
		end
	end
	if s.chatWarning then self:Print(msg) end
	self:PlayAlert()
	if self.Indicator then self.Indicator:Flash() end
end

function ns:CheckWarnings(list)
	local th = self:Thresholds()
	for _, a in ipairs(list) do
		local e = a.entry
		if e.firedFor ~= a.expires then
			e.fired, e.firedFor = {}, a.expires
		end
		if a.remaining > 0 then
			-- Fire only the most urgent threshold crossed, so logging in late
			-- doesn't replay the 5 and 2 minute warnings back to back.
			local crossed
			for _, t in ipairs(th) do
				if a.remaining <= t and not e.fired[t] then
					e.fired[t] = true
					crossed = t
				end
			end
			if crossed then self:Warn(a) end
		elseif not e.fired.expired then
			e.fired.expired = true
			if self.settings.chatWarning then
				self:Print(format("%s's %s have %svanished.", a.displayName, a.label,
					a.src == "estimate" and "probably " or ""))
			end
		end
	end
end

---------------------------------------------------------------------------
-- Main loop
---------------------------------------------------------------------------

function ns:Tick()
	if not (self.db and self.Indicator) then return end
	if not self.settings.enabled then
		self.Indicator:Update({})
		return
	end
	local list = self:GetActive()
	self:CheckWarnings(list)
	self.Indicator:Update(list)
end

function ns:Set(key, value)
	local st = self.Options and self.Options.settings[key]
	if st and st.SetValue then
		st:SetValue(value)
	else
		self.settings[key] = value
		self:OnSettingChanged(key)
	end
end

function ns:OnSettingChanged(key)
	if key == "sound" or key == "soundChannel" then self:PlayAlert(true) end
	if self.Indicator then self.Indicator:ApplySettings() end
	self:Tick()
end

---------------------------------------------------------------------------
-- Tools
---------------------------------------------------------------------------

local function demoIcon()
	return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(DEMO_ITEM)) or "Interface\\Icons\\INV_Drink_18"
end

function ns:TestWarnings()
	local th = self:Thresholds()
	if #th == 0 then
		self:Print("All warnings are turned off.")
		return
	end
	for i, t in ipairs(th) do
		C_Timer.After((i - 1) * 2.5, function()
			self:Warn({
				displayName = "Test", count = 20, label = "Conjured Crystal Water",
				remaining = t, src = "logout", entry = {},
			})
		end)
	end
end

function ns:Demo(seconds)
	seconds = math.max(10, floor(seconds or 310))
	self.db.chars[DEMO_KEY] = {
		name = "Demo", realm = self.charRealm, class = "MAGE", fixedExpiry = time() + seconds,
		items = { { itemID = DEMO_ITEM, name = "Conjured Crystal Water", icon = demoIcon(), count = 20 } },
	}
	self:Print(format("Demo timer started: %s. /cc forget demo to remove it.", self.FormatTime(seconds)))
	self:Tick()
end

function ns:Forget(who)
	who = (who or ""):lower()
	if who == "" then
		self:Print("Usage: /cc forget <name> or /cc forget all")
		return
	end
	local removed = 0
	for key, e in pairs(self.db.chars) do
		if who == "all" or key:lower() == who or (e.name and e.name:lower() == who) then
			self.db.chars[key] = nil
			removed = removed + 1
		end
	end
	self:Print(format("Forgot %d character%s.", removed, removed == 1 and "" or "s"))
	self:Tick()
end

function ns:List()
	local list = self:GetActive()
	if #list == 0 then
		self:Print("No conjured timers on other characters.")
		return
	end
	for _, a in ipairs(list) do
		self:Print(format("%s: %d %s, %s (%s)", a.displayName, a.count, a.label,
			a.remaining > 0 and self.FormatTime(a.remaining) or "gone", self:SourceText(a.src)))
	end
end

function ns:PrintHelp()
	self:Print("commands:")
	for _, line in ipairs({
		"/cc  open options",
		"/cc lock | unlock  lock or move the indicator",
		"/cc list  show tracked characters",
		"/cc test  preview the warnings",
		"/cc demo [seconds]  start a fake timer (default 310)",
		"/cc warn 5 2 1  set up to three warning times in minutes (0 = off)",
		"/cc offline <minutes>  how long items last after logout",
		"/cc soundfile <path>  use a custom sound file",
		"/cc forget <name|demo|all>  drop saved characters",
		"/cc reset  move the indicator back to the center",
		"/cc on | off  enable or disable",
		"/cc whoami  show how this character is identified",
	}) do
		DEFAULT_CHAT_FRAME:AddMessage("   " .. line)
	end
end

function ns:Slash(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "" or cmd == "config" or cmd == "options" then
		self.Options:Open()
	elseif cmd == "lock" or cmd == "unlock" then
		self:Set("locked", cmd == "lock")
		self:Print(cmd == "lock" and "Indicator locked." or "Indicator unlocked. Drag it, then /cc lock.")
	elseif cmd == "on" or cmd == "off" then
		self:Set("enabled", cmd == "on")
		self:Print(cmd == "on" and "Enabled." or "Disabled.")
	elseif cmd == "whoami" then
		self:Print(format("key=%s name=%s first=%s realm='%s' class=%s",
			tostring(self.charKey), tostring(self.charName), tostring(self.charFirst), tostring(self.charRealm), tostring(self.charClassName)))
		local n1, r1 = UnitName("player")
		local n2, r2 = UnitFullName("player")
		self:Print(format("UnitName=%s,%s  UnitFullName=%s,%s  GetUnitName=%s", tostring(n1), tostring(r1),
			tostring(n2), tostring(r2), tostring(GetUnitName and GetUnitName("player", true))))
	elseif cmd == "list" then
		self:List()
	elseif cmd == "test" then
		self:TestWarnings()
	elseif cmd == "demo" then
		self:Demo(tonumber(rest) or 310)
	elseif cmd == "reset" then
		self.Indicator:ResetPosition()
	elseif cmd == "forget" then
		self:Forget(rest == "demo" and DEMO_KEY or rest)
	elseif cmd == "warn" then
		local vals = {}
		for n in rest:gmatch("%d+") do vals[#vals + 1] = math.min(30, tonumber(n)) end
		table.sort(vals, function(a, b) return a > b end)
		for i, k in ipairs({ "warn1", "warn2", "warn3" }) do self:Set(k, vals[i] or 0) end
		self:Print("Warnings: " .. (#vals > 0 and table.concat(vals, ", ", 1, math.min(3, #vals)) .. " min" or "off"))
	elseif cmd == "offline" then
		local n = tonumber(rest)
		if n then
			self:Set("offlineMinutes", math.max(1, math.min(60, floor(n))))
			self:Print(format("Offline limit: %d min.", self.settings.offlineMinutes))
		else
			self:Print("Usage: /cc offline <minutes>")
		end
	elseif cmd == "soundfile" then
		self:Set("soundFile", rest)
		if rest ~= "" then self:Set("sound", "CUSTOM") end
		self:Print(rest ~= "" and ("Custom sound: " .. rest) or "Custom sound cleared.")
	else
		self:PrintHelp()
	end
end

SLASH_CONJURECLOCK1 = "/cc"
SLASH_CONJURECLOCK2 = "/conjureclock"
SlashCmdList.CONJURECLOCK = function(msg) ns:Slash(msg) end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local ticker = CreateFrame("Frame")
ticker:Hide()
local acc, hb = 0, 0
ticker:SetScript("OnUpdate", function(_, elapsed)
	acc, hb = acc + elapsed, hb + elapsed
	if acc >= 0.5 then
		acc = 0
		ns:Tick()
	end
	if hb >= 30 then
		hb = 0
		ns:Heartbeat()
	end
end)

function ns:OnLogin()
	self:IdentifyPlayer()
	local own = self.db.chars[self.charKey]
	if own then
		own.logoutTime = nil
		own.lastSeen = time()
	end
	self.Indicator:Create()
	self.Options:Register()
	ticker:Show()
	C_Timer.After(3, function() self:ScanBags() end)
	if not self.db.welcomed then
		self.db.welcomed = true
		self:Print("drag the box where you want it, then type /cc lock. /cc opens options.")
	end
end

function ns:OnLogout()
	local e = self.db and self.charKey and self.db.chars[self.charKey]
	if e then
		local now = time()
		e.logoutTime, e.lastSeen = now, now
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON then ns:InitDB() end
	elseif event == "PLAYER_LOGIN" then
		ns:OnLogin()
	elseif event == "PLAYER_LOGOUT" then
		ns:OnLogout()
	elseif event == "BAG_UPDATE_DELAYED" then
		ns:ScanBags()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if ns.scanPending then ns:ScanBags() end
	end
end)
