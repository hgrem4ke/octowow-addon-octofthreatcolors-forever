-- Recolors enemy nameplate health bars by threat (UnitThreatSituation):
--   you 3                  -> RED    (you have threat solidly)
--   you 2                  -> YELLOW (you have it but are about to lose it)
--   a designated tank 2/3  -> BROWN  (another tank has it)
--   you 1 or 0             -> GREEN  (you don't have it)
--   not on the list, but your group or pet is -> GREEN
--   otherwise              -> the game's own color
local ADDON = ...

-- default colors; the player's own choices are saved in ThreatColorsDB.colors
local CHOICES = {
	{ key = "aggro",  label = "You have aggro",           default = { 1.00, 0.10, 0.10 } },
	{ key = "losing", label = "You are about to lose it", default = { 1.00, 0.85, 0.00 } },
	{ key = "tank",   label = "Another tank has it",      default = { 0.55, 0.30, 0.08 } },
	{ key = "other",  label = "You don't have it",        default = { 0.10, 0.90, 0.20 } },
}
local current = {} -- key -> { r, g, b } in use; changed in place
for _, choice in ipairs(CHOICES) do current[choice.key] = { unpack(choice.default) } end

local COLORS = { [3] = current.aggro, [2] = current.losing, [1] = current.other, [0] = current.other }
local TANK_COLOR = current.tank
local PREFIX = "|cff33ff99ThreatColors:|r "

ThreatColorsDB = ThreatColorsDB or { enabled = true, tanks = {} }

local hooked, busy = {}, false
local gameColor, painted = {}, {} -- per health bar
local tankUnits = {}              -- unit tokens of designated tanks in your group
local groupUnits = { "pet" }      -- everyone else in your group, plus pets
local lastError

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

------------------------------------------------------------------ tanks

-- "Name" or "Name-Realm" for a player unit, nil if it can't be read
local function NameKey(unit)
	local name, realm = UnitName(unit)
	if IsSecret(name) or IsSecret(realm) or not name then return end
	if realm and realm ~= "" then return name .. "-" .. realm end
	return name
end

local function RebuildTankUnits()
	wipe(tankUnits)
	wipe(groupUnits)
	groupUnits[1] = "pet"
	if not IsInGroup() then return end
	local prefix, count = "party", GetNumGroupMembers() - 1
	if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
	local me = NameKey("player")
	for i = 1, count do
		local unit = prefix .. i
		local key = NameKey(unit)
		if not key or key ~= me then
			groupUnits[#groupUnits + 1] = unit
			groupUnits[#groupUnits + 1] = prefix .. "pet" .. i
			if key and ThreatColorsDB.tanks and ThreatColorsDB.tanks[key] then
				tankUnits[#tankUnits + 1] = unit
			end
		end
	end
end

-- threat status 0-3, or nil if there is none or the game hides it
local function Threat(unit, mob)
	local status = UnitThreatSituation(unit, mob)
	if IsSecret(status) then return end
	return status
end

-- is the enemy's current target this unit? (false if the game hides it)
local function IsTargeting(mob, unit)
	local ok, same = pcall(UnitIsUnit, mob .. "target", unit)
	return ok and not IsSecret(same) and same and true or false
end

local function TankHasAggro(mob)
	for _, tank in ipairs(tankUnits) do
		local status = Threat(tank, mob)
		if status then
			if status >= 2 then return true end
		elseif IsTargeting(mob, tank) then
			return true -- no readable threat: go by who the enemy is targeting
		end
	end
	return false
end

local function GroupIsFighting(mob)
	for _, unit in ipairs(groupUnits) do
		if Threat(unit, mob) then return true end
	end
	return false
end

------------------------------------------------------------------ coloring

local function HealthBar(uf)
	return uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
end

local function ColorFor(unit)
	if not ThreatColorsDB.enabled or not UnitCanAttack("player", unit) then return end
	local mine = UnitThreatSituation("player", unit)
	if IsSecret(mine) then return end
	if mine and mine >= 2 then return COLORS[mine] end
	-- checked even when you are not on the enemy's threat table
	if TankHasAggro(unit) then return TANK_COLOR end
	if mine then return COLORS[mine] end
	-- you never touched it, but your group or pet is fighting it
	if GroupIsFighting(unit) then return COLORS[0] end
end

local function Apply(hb, unit)
	if busy or not unit then return end
	local ok, c = pcall(ColorFor, unit)
	if not ok then lastError, c = c, nil end
	busy = true
	if c then
		ok = pcall(hb.SetStatusBarColor, hb, c[1], c[2], c[3])
		painted[hb] = true
	elseif painted[hb] and gameColor[hb] then
		-- nothing to show any more: give the bar back its own color
		ok = pcall(hb.SetStatusBarColor, hb, unpack(gameColor[hb]))
		painted[hb] = nil
	end
	if not ok then lastError = lastError or "could not set the bar color" end
	busy = false
end

-- unitOf is asked every time, because nameplate frames are reused
local function Watch(hb, unitOf)
	if not hooked[hb] then
		hooked[hb] = true
		gameColor[hb] = { hb:GetStatusBarColor() }
		-- whenever the bar is repainted, remember that color and put ours back on top
		hooksecurefunc(hb, "SetStatusBarColor", function(_, r, g, b)
			if busy then return end
			gameColor[hb] = { r, g, b }
			painted[hb] = nil
			Apply(hb, unitOf())
		end)
	end
	Apply(hb, unitOf())
end

local function Hook(plate)
	local uf = plate and plate.UnitFrame
	if not uf or (uf.IsForbidden and uf:IsForbidden()) then return end
	local hb = HealthBar(uf)
	if hb then Watch(hb, function() return uf.unit end) end
end

-- EllesmereUI hides the game's nameplates and draws its own
local function EllesmerePlates()
	local ns = _G.EllesmereNameplates_NS
	return ns and ns.plates
end

-- DaylightUI draws its own nameplates too, sometimes with gradients
local function Daylight()
	local core = _G.DaylightUI
	local module = core and core.GetModule and core:GetModule("Nameplates")
	local ns = module and module.ns
	if ns and ns.Plate and ns.Manager then return ns, core.Style end
end

local function PaintDaylight(p, noRestore)
	local ns, style = Daylight()
	if busy or not ns or not p.unit or p.isSample or not p.health then return end
	local hb = p.health
	local ok, c = pcall(ColorFor, p.unit)
	if not ok then lastError, c = c, nil end
	busy = true
	if c then
		ok = pcall(function()
			style.SetBarGradient(hb, false)
			style.ClearBarStops(hb)
			ns.Plate.SetBarColor(hb, c[1], c[2], c[3])
		end)
		painted[hb] = true
	elseif painted[hb] and not noRestore then
		-- let DaylightUI repaint it the way it likes
		painted[hb] = nil
		ok = pcall(ns.Plate.UpdateBarColor, p)
	end
	if not ok then lastError = lastError or "could not set the DaylightUI bar color" end
	busy = false
end

local daylightHooked = false
local function AllDaylight()
	local ns = Daylight()
	if not ns then return end
	if not daylightHooked then
		daylightHooked = true
		hooksecurefunc(ns.Plate, "UpdateBarColor", function(p)
			if busy then return end
			painted[p.health] = nil
			PaintDaylight(p)
		end)
	end
	for _, p in pairs(ns.Manager.byUnit or {}) do
		local hb = p.health
		if hb and not hooked[hb] then
			hooked[hb] = true
			-- some DaylightUI styles recolor the bar on every health change
			hooksecurefunc(hb, "SetStatusBarColor", function() PaintDaylight(p, true) end)
		end
		PaintDaylight(p)
	end
end

local function All()
	AllDaylight()
	for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do Hook(plate) end
	for _, plate in pairs(EllesmerePlates() or {}) do
		if plate.health then Watch(plate.health, function() return plate.unit end) end
	end
end

------------------------------------------------------------------ designating

local function SetTank(key, isTank)
	ThreatColorsDB.tanks[key] = isTank or nil
	RebuildTankUnits()
	All()
	print(PREFIX .. key .. (isTank and " is now a designated tank." or " is no longer a tank."))
end

-- you or a group member behind a unit token, or nil
local function GroupMember(unit)
	if not unit or IsSecret(unit) or not UnitIsPlayer(unit) then return end
	local key = NameKey(unit)
	if not key then return end
	if key == NameKey("player") or UnitInParty(unit) or UnitInRaid(unit) then return key end
end

local function AddMenuEntry(_, root, context)
	if not context then return end
	local key = GroupMember(context.unit)
	-- the raid window passes a name and no usable unit token
	if not key and not context.unit then
		local name, server = context.name, context.server
		if name and not IsSecret(name) and not IsSecret(server) then
			key = (server and server ~= "" and server ~= GetRealmName()) and (name .. "-" .. server) or name
		end
	end
	if not key then return end
	root:CreateDivider()
	root:CreateTitle("Threat Colors")
	if ThreatColorsDB.tanks[key] then
		root:CreateButton("Remove tank", function() SetTank(key, false) end)
	else
		root:CreateButton("Designate tank", function() SetTank(key, true) end)
	end
end

local menuDone = false
local function RegisterMenus()
	if menuDone or not (Menu and Menu.ModifyMenu) then return end
	menuDone = true
	for _, which in ipairs({ "SELF", "PLAYER", "PARTY", "RAID_PLAYER", "RAID" }) do
		Menu.ModifyMenu("MENU_UNIT_" .. which, AddMenuEntry)
	end
end

------------------------------------------------------------------ color menu

local window
local rows = {}

local function SetColor(key, r, g, b)
	local c = current[key]
	c[1], c[2], c[3] = r, g, b
	ThreatColorsDB.colors[key] = { r, g, b }
	if rows[key] then rows[key]() end
	All()
end

local function LoadColors()
	ThreatColorsDB.colors = ThreatColorsDB.colors or {}
	for _, choice in ipairs(CHOICES) do
		local saved, c = ThreatColorsDB.colors[choice.key], current[choice.key]
		if saved then c[1], c[2], c[3] = saved[1], saved[2], saved[3] end
	end
end

local function PickColor(key)
	local c = current[key]
	local r, g, b = c[1], c[2], c[3]
	local function changed() SetColor(key, ColorPickerFrame:GetColorRGB()) end
	local function cancelled() SetColor(key, r, g, b) end
	ColorPickerFrame:Hide()
	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
			swatchFunc = changed, cancelFunc = cancelled })
	else
		ColorPickerFrame.func, ColorPickerFrame.cancelFunc, ColorPickerFrame.hasOpacity = changed, cancelled, false
		ColorPickerFrame:SetColorRGB(r, g, b)
		ColorPickerFrame:Show()
	end
end

local function Text(parent, text, x, y)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	return fs
end

local function Row(choice, y)
	local key = choice.key
	Text(window, choice.label, 18, y - 4)

	local swatch = CreateFrame("Button", nil, window)
	swatch:SetSize(22, 22)
	swatch:SetPoint("TOPLEFT", 210, y)
	local edge = swatch:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	edge:SetColorTexture(0.8, 0.8, 0.8, 1)
	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", 2, -2)
	fill:SetPoint("BOTTOMRIGHT", -2, 2)
	swatch:SetScript("OnClick", function() PickColor(key) end)

	local boxes = {}
	local function Refresh()
		local c = current[key]
		fill:SetColorTexture(c[1], c[2], c[3], 1)
		for i, box in ipairs(boxes) do
			box:SetText(tostring(math.floor(c[i] * 255 + 0.5)))
			box:SetCursorPosition(0)
		end
	end

	local function Typed()
		local v = {}
		for i, box in ipairs(boxes) do
			local n = tonumber(box:GetText())
			v[i] = n and math.max(0, math.min(255, n)) / 255 or current[key][i]
		end
		SetColor(key, v[1], v[2], v[3])
	end

	for i = 1, 3 do
		local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
		box:SetSize(34, 20)
		box:SetPoint("TOPLEFT", 252 + (i - 1) * 46, y - 1)
		box:SetAutoFocus(false)
		box:SetNumeric(true)
		box:SetMaxLetters(3)
		box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		box:SetScript("OnEscapePressed", function(self) Refresh() self:ClearFocus() end)
		box:SetScript("OnEditFocusLost", Typed)
		boxes[i] = box
	end

	rows[key] = Refresh
	Refresh()
end

local function ToggleMenu()
	if window then
		window:SetShown(not window:IsShown())
		return
	end
	window = CreateFrame("Frame", "OctoFThreatColorsMenu", UIParent, "BasicFrameTemplateWithInset")
	window:SetSize(400, 230)
	window:SetPoint("CENTER")
	window:SetFrameStrata("HIGH")
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	tinsert(UISpecialFrames, "OctoFThreatColorsMenu") -- Escape closes it

	Text(window, "Threat Colors", 14, -6)
	Text(window, "Click a square, or type values from 0 to 255.", 18, -32)
	Text(window, "R", 264, -52)
	Text(window, "G", 310, -52)
	Text(window, "B", 356, -52)
	for i, choice in ipairs(CHOICES) do Row(choice, -68 - (i - 1) * 30) end

	local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
	reset:SetSize(140, 24)
	reset:SetPoint("BOTTOM", 0, 14)
	reset:SetText("Reset to default")
	reset:SetScript("OnClick", function()
		ColorPickerFrame:Hide()
		for _, choice in ipairs(CHOICES) do
			SetColor(choice.key, unpack(choice.default))
			ThreatColorsDB.colors[choice.key] = nil
		end
	end)
end

------------------------------------------------------------------ events

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
f:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" then
		-- saved settings are only available now (older saves have no tank list)
		if arg == ADDON then
			ThreatColorsDB.tanks = ThreatColorsDB.tanks or {}
			LoadColors()
			RegisterMenus()
		end
	elseif event == "NAME_PLATE_UNIT_ADDED" then
		Hook(C_NamePlate.GetNamePlateForUnit(arg))
	elseif event == "PLAYER_LOGIN" or event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
		RegisterMenus()
		RebuildTankUnits()
		All()
	else
		All()
	end
end)

-- safety net in case a repaint slips past the hook
local t = 0
f:SetScript("OnUpdate", function(_, e)
	t = t + e
	if t < 0.25 then return end
	t = 0
	if ThreatColorsDB.enabled then All() end
end)

------------------------------------------------------------------ diagnostics

local function Show(fn, ...)
	local ok, v = pcall(fn, ...)
	if not ok then return "error" end
	if IsSecret(v) then return "hidden" end
	return tostring(v)
end

local function Debug()
	RebuildTankUnits()
	local plate = C_NamePlate.GetNamePlateForUnit("target")
	local uf = plate and plate.UnitFrame
	local hb, unit, source = HealthBar(uf), uf and uf.unit, "game"
	for _, own in pairs(EllesmerePlates() or {}) do
		if plate and own.nameplate == plate then
			hb, unit, source = own.health, own.unit, "EllesmereUI"
		end
	end
	local ns = Daylight()
	for token, own in pairs(ns and ns.Manager.byUnit or {}) do
		if plate and C_NamePlate.GetNamePlateForUnit(token) == plate then
			hb, unit, source = own.health, token, "DaylightUI"
		end
	end
	print(PREFIX .. "debug - nameplate: " .. tostring(unit) .. " (" .. source .. "), in raid: " .. Show(IsInRaid)
		.. ", group units: " .. #groupUnits .. ", tanks found: " .. #tankUnits)
	if not unit then
		print("  target an enemy whose nameplate is visible.")
		return
	end
	print("  can attack: " .. Show(UnitCanAttack, "player", unit)
		.. ", my threat: " .. Show(UnitThreatSituation, "player", unit))
	for _, tank in ipairs(tankUnits) do
		print("  " .. tostring(NameKey(tank)) .. " (" .. tank .. ") threat: " .. Show(UnitThreatSituation, tank, unit)
			.. ", is its target: " .. Show(UnitIsUnit, unit .. "target", tank))
	end
	if hb then
		local r, g, b = hb:GetStatusBarColor()
		if not (IsSecret(r) or IsSecret(g) or IsSecret(b)) then
			print(string.format("  bar color: %.2f %.2f %.2f", r, g, b))
		end
	end
	print("  last error: " .. (IsSecret(lastError) and "hidden" or tostring(lastError)))
end

------------------------------------------------------------------ commands

SLASH_THREATCOLORS1 = "/tc"
SlashCmdList.THREATCOLORS = function(msg)
	local cmd = (msg or ""):lower():match("^%s*(%S*)")
	if cmd == "" then
		ThreatColorsDB.enabled = not ThreatColorsDB.enabled
		All()
		print(PREFIX .. (ThreatColorsDB.enabled and "on" or "off"))
	elseif cmd == "menu" or cmd == "color" or cmd == "colors" then
		ToggleMenu()
	elseif cmd == "tank" then
		local key = GroupMember("target")
		if key then
			SetTank(key, not ThreatColorsDB.tanks[key])
		else
			print(PREFIX .. "target yourself or a group member first.")
		end
	elseif cmd == "debug" then
		Debug()
	elseif cmd == "list" then
		local names = {}
		for key in pairs(ThreatColorsDB.tanks) do names[#names + 1] = key end
		table.sort(names)
		print(PREFIX .. "tanks: " .. (#names > 0 and table.concat(names, ", ") or "none"))
	elseif cmd == "clear" then
		wipe(ThreatColorsDB.tanks)
		RebuildTankUnits()
		All()
		print(PREFIX .. "tank list cleared.")
	else
		print(PREFIX .. "/tc (on/off), /tc menu (colors), /tc tank (toggle your target), /tc list, /tc clear, /tc debug")
	end
end
