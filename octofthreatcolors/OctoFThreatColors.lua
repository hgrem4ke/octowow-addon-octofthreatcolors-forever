-- Recolors enemy nameplate health bars by your threat (UnitThreatSituation):
--   3 = you have threat solidly           -> RED
--   2 = you have it but are about to lose -> YELLOW
--   1 = you've lost it (close to pulling) -> GREEN
--   0 = you've lost it                    -> GREEN
--   nil (not in combat with you)          -> left as the game colors it
local COLORS = {
	[3] = { 1.00, 0.10, 0.10 },
	[2] = { 1.00, 0.85, 0.00 },
	[1] = { 0.10, 0.90, 0.20 },
	[0] = { 0.10, 0.90, 0.20 },
}

ThreatColorsDB = ThreatColorsDB or { enabled = true }
local hooked, busy = {}, false

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

local function HealthBar(uf)
	return uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
end

local function Apply(uf)
	if busy or not ThreatColorsDB.enabled or not uf or not uf.unit then return end
	if uf.IsForbidden and uf:IsForbidden() then return end
	local unit = uf.unit
	if not UnitCanAttack("player", unit) then return end
	local status = UnitThreatSituation("player", unit)
	if status == nil or IsSecret(status) then return end
	local c = COLORS[status]
	local hb = HealthBar(uf)
	if not c or not hb then return end
	busy = true
	hb:SetStatusBarColor(c[1], c[2], c[3])
	busy = false
end

local function Hook(plate)
	local uf = plate and plate.UnitFrame
	if not uf or (uf.IsForbidden and uf:IsForbidden()) then return end
	local hb = HealthBar(uf)
	if hb and not hooked[hb] then
		hooked[hb] = true
		-- whenever the game repaints the bar, put our color back on top
		hooksecurefunc(hb, "SetStatusBarColor", function() Apply(uf) end)
	end
	Apply(uf)
end

local function All()
	for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do Hook(plate) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
f:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, unit)
	if event == "NAME_PLATE_UNIT_ADDED" then
		Hook(C_NamePlate.GetNamePlateForUnit(unit))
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

SLASH_THREATCOLORS1 = "/tc"
SlashCmdList.THREATCOLORS = function()
	ThreatColorsDB.enabled = not ThreatColorsDB.enabled
	print("|cff33ff99ThreatColors:|r " .. (ThreatColorsDB.enabled and "on" or "off (reload to restore game colors)"))
end
