-- ConjureClock: options panel (Esc > Options > AddOns > ConjureClock).

local ADDON, ns = ...
local Opt = { settings = {} }
ns.Options = Opt

local format = string.format

local function varType(default)
	local VT = Settings.VarType
	if VT then
		if type(default) == "boolean" then return VT.Boolean end
		if type(default) == "number" then return VT.Number end
		return VT.String
	end
	return type(default)
end

local function minutesOrOff(v)
	v = math.floor(v + 0.5)
	return v == 0 and "Off" or format("%d min", v)
end

local function percent(v)
	return format("%d%%", math.floor(v * 100 + 0.5))
end

function Opt:Register()
	if self.category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
	local ok, err = pcall(self.Build, self)
	if not ok then
		ns:Print("couldn't build the options panel (" .. tostring(err) .. "). Slash commands still work: /cc help")
	end
end

function Opt:Build()
	local category, layout = Settings.RegisterVerticalLayoutCategory("ConjureClock")
	self.category = category
	local s, D = ns.settings, ns.DEFAULTS

	local CreateCheckbox = Settings.CreateCheckbox or Settings.CreateCheckBox
	local CreateDropdown = Settings.CreateDropdown or Settings.CreateDropDown

	local function register(key, name)
		local var = "ConjureClock_" .. key
		local st = Settings.RegisterAddOnSetting(category, var, key, s, varType(D[key]), name, D[key])
		local cb = function() ns:OnSettingChanged(key) end
		if st.SetValueChangedCallback then
			st:SetValueChangedCallback(cb)
		else
			Settings.SetOnValueChangedCallback(var, cb)
		end
		self.settings[key] = st
		return st
	end

	local function header(text)
		if CreateSettingsListSectionHeaderInitializer then
			layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
		end
	end

	local function check(key, name, tip)
		CreateCheckbox(category, register(key, name), tip)
	end

	local function slider(key, name, min, max, step, fmt, tip)
		local st = register(key, name)
		local o = Settings.CreateSliderOptions(min, max, step)
		if o.SetLabelFormatter and MinimalSliderWithSteppersMixin then
			o:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, fmt)
		end
		Settings.CreateSlider(category, st, o, tip)
	end

	local function dropdown(key, name, choices, tip)
		local st = register(key, name)
		CreateDropdown(category, st, function()
			local c = Settings.CreateControlTextContainer()
			for _, ch in ipairs(choices) do c:Add(ch.key, ch.label) end
			return c:GetData()
		end, tip)
	end

	local function button(name, text, fn, tip)
		if CreateSettingsButtonInitializer then
			layout:AddInitializer(CreateSettingsButtonInitializer(name, text, fn, tip, true))
		end
	end

	header("General")
	check("enabled", "Enabled")
	slider("offlineMinutes", "Offline limit", 1, 60, 1, function(v) return format("%d min", v) end,
		"How long conjured items survive after logout. Used when an item has no duration of its own.")
	check("includeSelf", "Track this character too",
		"Also show timers for the character you're playing. Only items with their own duration count down while you're online.")

	header("Indicator")
	check("locked", "Lock position")
	check("showAll", "List every character", "Off: show only the character whose items vanish soonest.")
	check("showIcon", "Show item icon")
	check("showWhenEmpty", "Show when nothing is tracked")
	check("flash", "Flash when a warning fires")
	slider("scale", "Scale", 0.5, 2, 0.05, percent)
	slider("alpha", "Opacity", 0.2, 1, 0.05, percent)

	header("Warnings")
	slider("warn1", "First warning", 0, 30, 1, minutesOrOff, "Minutes before items vanish. 0 turns this warning off.")
	slider("warn2", "Second warning", 0, 30, 1, minutesOrOff, "Minutes before items vanish. 0 turns this warning off.")
	slider("warn3", "Final warning", 0, 30, 1, minutesOrOff, "Minutes before items vanish. 0 turns this warning off.")
	check("screenWarning", "On-screen message", "Show the warning in the middle of the screen, like a raid warning.")
	check("chatWarning", "Chat message")
	check("soundEnabled", "Play a sound")
	dropdown("sound", "Sound", ns.SOUNDS, "For a custom file, use /cc soundfile <path>.")
	dropdown("soundChannel", "Sound channel", ns.CHANNELS, "Master plays even when game effects are muted.")
	slider("soundRepeat", "Repeat sound", 1, 3, 1, function(v) return format("%dx", v) end)

	header("Tools")
	button("Preview warnings", "Test", function() ns:TestWarnings() end)
	button("Demo timer (5 min)", "Start", function() ns:Demo(310) end)
	button("Indicator position", "Reset", function() ns.Indicator:ResetPosition() end)
	button("Saved characters", "Forget all", function() ns:Forget("all") end)

	Settings.RegisterAddOnCategory(category)
end

function Opt:Open()
	if self.category and Settings and Settings.OpenToCategory then
		local id = (self.category.GetID and self.category:GetID()) or self.category.ID
		Settings.OpenToCategory(id)
	else
		ns:PrintHelp()
	end
end
