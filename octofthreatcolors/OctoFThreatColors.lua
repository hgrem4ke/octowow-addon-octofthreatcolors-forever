-- Recolors enemy nameplate health bars by threat (UnitThreatSituation):
--   mine   (status 3)    you have threat solidly            default RED
--   losing (status 2)    you have it but are about to lose  default YELLOW
--   other  (status 0, 1) you do not have it                 default GREEN
--   tank                 another tank has the enemy         default BLUE
--   none of these        the game's own color
-- All four colors are configurable: /tc config
local KEYS = { "mine", "losing", "other", "tank" }
local LABELS = {
	mine = "I have the enemy",
	losing = "I am about to lose it",
	other = "Someone else (not a tank) has it",
	tank = "Another tank has it",
}
local DEFAULTS = {
	mine = { 1.00, 0.10, 0.10 },
	losing = { 1.00, 0.85, 0.00 },
	other = { 0.10, 0.90, 0.20 },
	tank = { 0.15, 0.45, 1.00 },
}
local STATUS_KEY = { [3] = "mine", [2] = "losing", [1] = "other", [0] = "other" }

local hooked, game, painted, busy = {}, {}, {}, false

local function IsSecret(v) return issecretvalue and issecretvalue(v) end
local function Msg(text) print("|cff33ff99ThreatColors:|r " .. text) end

local function DB()
	ThreatColorsDB = ThreatColorsDB or {}
	local db = ThreatColorsDB
	if db.enabled == nil then db.enabled = true end
	db.colors = db.colors or {}
	db.tanks = db.tanks or {}
	for _, k in ipairs(KEYS) do
		db.colors[k] = db.colors[k] or { DEFAULTS[k][1], DEFAULTS[k][2], DEFAULTS[k][3] }
	end
	return db
end

-- A value the client lets us read, or nil.
local function Read(fn, ...)
	if not fn then return nil end
	local ok, v = pcall(fn, ...)
	if not ok or IsSecret(v) then return nil end
	return v
end

-- Other tanks of the group: TANK role, raid main tank, or added with /tc tank.
local tankUnits = {}
local function RefreshTanks()
	wipe(tankUnits)
	local db = DB()
	local raid = IsInRaid()
	local count = GetNumGroupMembers()
	for i = 1, (raid and count or math.max(count - 1, 0)) do
		local u = (raid and "raid" or "party") .. i
		if not Read(UnitIsUnit, u, "player") then
			local name = Read(UnitName, u)
			if Read(UnitGroupRolesAssigned, u) == "TANK"
				or Read(GetPartyAssignment, "MAINTANK", u)
				or (name and db.tanks[name:lower()]) then
				tankUnits[#tankUnits + 1] = u
			end
		end
	end
end

local function HeldByOtherTank(unit)
	for _, tank in ipairs(tankUnits) do
		local s = Read(UnitThreatSituation, tank, unit)
		if s and s >= 2 then return true end
		-- if the threat is hidden or unknown, look at who the enemy is targeting
		if s == nil and Read(UnitAffectingCombat, unit) and Read(UnitIsUnit, unit .. "target", tank) then
			return true
		end
	end
	return false
end

local function HealthBar(uf)
	return uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
end

local function Paint(hb, r, g, b)
	busy = true
	hb:SetStatusBarColor(r, g, b)
	busy = false
end

-- Give the bar back the last color the game asked for.
local function Restore(hb)
	if not painted[hb] then return end
	painted[hb] = nil
	local c = game[hb]
	if c then Paint(hb, c[1], c[2], c[3]) end
end

local function Apply(uf)
	if busy or not uf or not uf.unit then return end
	if uf.IsForbidden and uf:IsForbidden() then return end
	local hb = HealthBar(uf)
	if not hb then return end
	local db = DB()
	local unit = uf.unit
	if not db.enabled or not UnitCanAttack("player", unit) then return Restore(hb) end
	local status = UnitThreatSituation("player", unit)
	if IsSecret(status) then return end
	local key = status and STATUS_KEY[status]
	if (key == nil or key == "other") and HeldByOtherTank(unit) then key = "tank" end
	if not key then return Restore(hb) end
	local c = db.colors[key]
	painted[hb] = true
	Paint(hb, c[1], c[2], c[3])
end

local function Hook(plate)
	local uf = plate and plate.UnitFrame
	if not uf or (uf.IsForbidden and uf:IsForbidden()) then return end
	local hb = HealthBar(uf)
	if hb and not hooked[hb] then
		hooked[hb] = true
		if hb.GetStatusBarColor then game[hb] = { hb:GetStatusBarColor() } end
		-- whenever the game repaints the bar, remember its color and put ours back on top
		hooksecurefunc(hb, "SetStatusBarColor", function(_, r, g, b)
			if busy then return end
			game[hb] = { r, g, b }
			Apply(uf)
		end)
	end
	Apply(uf)
end

local function All()
	for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do Hook(plate) end
end

---------------------------------------------------------------- tanks
local panel, Refresh

local function Changed()
	RefreshTanks()
	All()
	if Refresh then Refresh() end
end

local function TargetName()
	if Read(UnitIsPlayer, "target") then return Read(UnitName, "target") end
end

local function AddTank(name)
	name = name or TargetName()
	if not name then return Msg("target a player, or type /tc tank Name") end
	DB().tanks[name:lower()] = name
	Msg(name .. " is now counted as a tank")
	Changed()
end

local function RemoveTank(name)
	name = name or TargetName()
	if not name or not DB().tanks[name:lower()] then return Msg("this player is not in your tank list") end
	DB().tanks[name:lower()] = nil
	Msg(name .. " removed from your tank list")
	Changed()
end

local function TankList()
	local list = {}
	for _, name in pairs(DB().tanks) do list[#list + 1] = name end
	table.sort(list)
	return #list > 0 and table.concat(list, ", ") or "none"
end

---------------------------------------------------------------- colors
local function SetColor(key, r, g, b)
	DB().colors[key] = { r, g, b }
	All()
	if Refresh then Refresh() end
end

local function ResetColors()
	for _, k in ipairs(KEYS) do
		DB().colors[k] = { DEFAULTS[k][1], DEFAULTS[k][2], DEFAULTS[k][3] }
	end
	Changed()
end

local function PickColor(key)
	local c = DB().colors[key]
	local r, g, b = c[1], c[2], c[3]
	local function changed() SetColor(key, ColorPickerFrame:GetColorRGB()) end
	local function cancelled() SetColor(key, r, g, b) end
	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
			swatchFunc = changed, cancelFunc = cancelled })
	else
		ColorPickerFrame.func, ColorPickerFrame.cancelFunc, ColorPickerFrame.hasOpacity = nil, cancelled, false
		ColorPickerFrame:SetColorRGB(r, g, b)
		ColorPickerFrame.func = changed
		ColorPickerFrame:Show()
	end
end

---------------------------------------------------------------- settings window
local function Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function Text(parent, text, x, y, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetJustifyH("LEFT")
	fs:SetText(text)
	return fs
end

local function BuildPanel()
	local f = CreateFrame("Frame", "OctoThreatColorsPanel", UIParent, "BackdropTemplate")
	f:SetSize(320, 310)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	f:SetBackdropColor(0, 0, 0, 0.9)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	Text(f, "OctoF Threat Colors", 14, -12, "GameFontNormal")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	local enabled = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	enabled:SetPoint("TOPLEFT", 10, -32)
	enabled:SetScript("OnClick", function(self)
		DB().enabled = self:GetChecked() and true or false
		Changed()
	end)
	Text(f, "Color the nameplates", 44, -41)

	local swatches = {}
	for i, key in ipairs(KEYS) do
		local y = -40 - i * 28
		local s = CreateFrame("Button", nil, f)
		s:SetSize(20, 20)
		s:SetPoint("TOPLEFT", 14, y)
		local border = s:CreateTexture(nil, "BACKGROUND")
		border:SetAllPoints()
		border:SetColorTexture(1, 1, 1, 0.8)
		local fill = s:CreateTexture(nil, "ARTWORK")
		fill:SetPoint("TOPLEFT", 2, -2)
		fill:SetPoint("BOTTOMRIGHT", -2, 2)
		s:SetScript("OnClick", function() PickColor(key) end)
		swatches[key] = fill
		Text(f, LABELS[key], 44, y - 4)
	end

	Text(f, "Tanks added by hand:", 14, -180, "GameFontNormal")
	local tanks = Text(f, "", 14, -197)
	tanks:SetWidth(292)
	local add = Button(f, "Add my target", 145, function() AddTank() end)
	add:SetPoint("BOTTOMLEFT", 12, 40)
	local remove = Button(f, "Remove my target", 145, function() RemoveTank() end)
	remove:SetPoint("BOTTOMRIGHT", -12, 40)
	local reset = Button(f, "Default colors", 145, ResetColors)
	reset:SetPoint("BOTTOMLEFT", 12, 12)

	Refresh = function()
		local db = DB()
		enabled:SetChecked(db.enabled)
		for _, key in ipairs(KEYS) do
			local c = db.colors[key]
			swatches[key]:SetColorTexture(c[1], c[2], c[3], 1)
		end
		tanks:SetText(TankList())
	end
	f:Hide()
	return f
end

local function TogglePanel()
	panel = panel or BuildPanel()
	if panel:IsShown() then panel:Hide() else Refresh(); panel:Show() end
end

---------------------------------------------------------------- events
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
f:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_LOGIN" or event == "GROUP_ROSTER_UPDATE" then RefreshTanks() end
	if event == "NAME_PLATE_UNIT_ADDED" then
		Hook(C_NamePlate.GetNamePlateForUnit(unit))
	else
		All()
	end
end)

-- safety net in case a repaint slips past the hook
local t, roles = 0, 0
f:SetScript("OnUpdate", function(_, e)
	t, roles = t + e, roles + e
	if roles >= 2 then roles = 0; RefreshTanks() end
	if t < 0.25 then return end
	t = 0
	if DB().enabled then All() end
end)

---------------------------------------------------------------- commands
local function Hex(s)
	local r, g, b = (s or ""):match("^#?(%x%x)(%x%x)(%x%x)$")
	if r then return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 end
end

SLASH_THREATCOLORS1 = "/tc"
SlashCmdList.THREATCOLORS = function(msg)
	local cmd, a, b = (msg or ""):match("^%s*(%S*)%s*(%S*)%s*(%S*)")
	cmd = (cmd or ""):lower()
	if a == "" then a = nil end
	if cmd == "" then
		DB().enabled = not DB().enabled
		Changed()
		Msg(DB().enabled and "on" or "off")
	elseif cmd == "config" then
		TogglePanel()
	elseif cmd == "tank" then
		AddTank(a)
	elseif cmd == "untank" then
		RemoveTank(a)
	elseif cmd == "tanks" then
		Msg("tanks added by hand: " .. TankList())
	elseif cmd == "color" and a and DEFAULTS[a:lower()] and Hex(b) then
		SetColor(a:lower(), Hex(b))
	elseif cmd == "reset" then
		ResetColors()
		Msg("default colors restored")
	else
		Msg("/tc (on/off), /tc config, /tc tank [name], /tc untank [name], /tc tanks, /tc color mine|losing|other|tank RRGGBB, /tc reset")
	end
end
