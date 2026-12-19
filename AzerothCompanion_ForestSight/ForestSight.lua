-- 아제로스 비서 숲 시야 (AzerothCompanion_ForestSight)
--   숲 지역에 들어가면 풀 밀도·거리를 줄이고, 카메라가 나무에 당겨지지 않게 하고, 캐릭터 표시(실루엣·외곽선·머리 아이콘)를
--   켜고, 카메라를 한 번 가까이 당깁니다. 숲을 나가거나 끄거나 로그아웃하면 적용 전 값으로 되돌립니다.
--   하지 않는 일: 월드 오브젝트(나무) 투명화(애드온 API 없음), 매 프레임 연산,
--                cameraDistanceMaxZoomFactor(DaylightUI_QoL 담당)·SoftTarget*(Lueur 담당) 변경.
--   아제로스 비서가 있으면 모듈 "숲 시야"로 붙습니다: 설정 › 모듈·모험 › 바로 가기 카드에 [켜기/끄기]와 상태 줄.
--   켬·끔은 비서 쪽 저장값이 기준이고 /fst enable·disable도 같은 값을 바꿉니다. 비서가 없으면 혼자 동작합니다.
--   연구·시험 기록: research/forest_visibility/ (실험 애드온 0.1.0~0.3.0-test, 2026-12-16~18 게임 확인)
local ADDON = ...
local P = "|cff3fa58e[숲 시야]|r "

BINDING_HEADER_ACFORESTSIGHT = "아제로스 비서 숲 시야"
BINDING_NAME_ACFORESTSIGHT_TOGGLE = "숲 모드 켜기/끄기"

-- 적용 순서를 고정하기 위해 배열로 둔다. key = 사용자 명령용 짧은 이름.
local PROFILE_KEYS = {
	{ key = "density",    cvar = "groundEffectDensity",      value = "16" },
	{ key = "dist",       cvar = "groundEffectDist",         value = "70" },
	{ key = "indirect",   cvar = "cameraIndirectVisibility", value = "1" },
	{ key = "offset",     cvar = "cameraIndirectOffset",     value = "10" },
	{ key = "silhouette", cvar = "occludedSilhouettePlayer", value = "1" },
	{ key = "highlight",  cvar = "findYourselfAnywhere",     value = "1" },
	{ key = "mode",       cvar = "findYourselfMode",         value = "1" },
	-- 11.x 이후 강조는 아래 3개 개별 스위치로 나뉨 (Wow.exe 문자열로 존재 확인, 2026-12-17)
	{ key = "circle",     cvar = "findYourselfModeCircle",   value = "1" },
	{ key = "outline",    cvar = "findYourselfModeOutline",  value = "1" },
	{ key = "icon",       cvar = "findYourselfModeIcon",     value = "1" },
}

-- 기본 숲 지역 (uiMapID). WoW Forever 는 클래식 번호(14xx)를 쓴다: 인게임 /fst dump 에서 저습지=1437 확인 (2026-12-17).
local DEFAULT_ZONES = {
	[1429] = "엘윈 숲", [1431] = "그늘숲", [1438] = "텔드랏실", [1439] = "어둠해안",
	[1440] = "잿빛 골짜기", [1444] = "페랄라스", [1448] = "악령의 숲", [1449] = "운고로 분화구",
	[1434] = "가시덤불 골짜기", [1425] = "동부 내륙지", [1424] = "힐스브래드 구릉지",
	[1421] = "은빛소나무 숲", [1450] = "달의 숲",
}

local db
local applying = false      -- 우리가 SetCVar 하는 중이면 CVAR_UPDATE 무시
local pending = nil         -- 전투 중 보류된 동작: "apply" | "restore"
local recovered = false     -- 첫 PLAYER_ENTERING_WORLD 에서 비정상 종료 복구를 했는지
local f = CreateFrame("Frame")

local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(P .. msg) end

-- 아제로스 비서(코어) 연결. 없으면 nil
local MOD = "ForestSight"
local AC = rawget(_G, "AzerothCompanion")
if not (type(AC) == "table" and type(AC.RegisterModule) == "function" and type(AC.IsEnabled) == "function") then AC = nil end

-- 기능 전체 켬·끔: 비서가 있으면 비서의 모듈 켬·끔, 없으면 이 애드온 저장값
local function featureOn()
	if AC then return AC.IsEnabled(MOD) and true or false end
	return db.enabled and true or false
end

local function setFeature(on)
	db.enabled = on and true or false
	if AC and type(AC.SetEnabled) == "function" then AC.SetEnabled(MOD, on and true or false) end
end

local GetC = (C_CVar and C_CVar.GetCVar) or GetCVar
local SetC = (C_CVar and C_CVar.SetCVar) or SetCVar
local GetDef = (C_CVar and C_CVar.GetCVarDefault) or GetCVarDefault

local function exists(cvar)
	local ok, v = pcall(GetC, cvar)
	return ok and v ~= nil
end

local function write(cvar, value)
	applying = true
	local ok, err = pcall(SetC, cvar, tostring(value))
	applying = false
	if not ok then say("값 변경 실패: " .. cvar .. " (" .. tostring(err) .. ")") end
	return ok
end

local function profileValue(entry)
	return (db.profile and db.profile[entry.key]) or entry.value
end

------------------------------------------------------------------------
-- 카메라 줌 (CVar 아님). 최대 줌 설정(cameraDistanceMaxZoomFactor, DaylightUI_QoL 담당)은
-- 건드리지 않고 "지금 거리"만 바꾼다. 숲 진입 순간 1회만 당기고, 숲 안에서 사용자가
-- 휠로 바꾸는 건 막지 않는다. 숲을 나가면 진입 전 거리로 되돌린다.
------------------------------------------------------------------------
local DEFAULT_ZOOM = 15   -- 야드. 0 이면 줌 기능 끔

local function zoomTarget()
	local z = tonumber(db.profile and db.profile.zoom)
	if z == nil then z = DEFAULT_ZOOM end
	return z
end

local function canZoom()
	return type(GetCameraZoom) == "function" and type(CameraZoomIn) == "function" and type(CameraZoomOut) == "function"
end

local function ZoomIn()
	local target = zoomTarget()
	if target <= 0 or not canZoom() then return end
	local now = GetCameraZoom()
	if not now or now <= target + 0.5 then return end
	if db.zoomBefore == nil then db.zoomBefore = now end
	CameraZoomIn(now - target)
end

local function ZoomRestore()
	local before = db.zoomBefore
	db.zoomBefore = nil
	if not before or not canZoom() then return end
	local now = GetCameraZoom()
	if now and before > now + 0.5 then CameraZoomOut(before - now) end
end

-- /fst set zoom 으로 숲 모드 중 값을 바꿨을 때: 양방향으로 바로 이동.
-- 멀게 할 때는 숲 진입 전 거리보다 멀리 가지 않는다. 0 이면 진입 전 거리로 복원.
-- 반환: 이동 전 거리, 목표 거리(복원이면 nil)
local function ZoomSetLive()
	if not canZoom() then return end
	local now = GetCameraZoom()
	if not now then return end
	local target = zoomTarget()
	if target <= 0 then
		ZoomRestore()
		return now, nil
	end
	if db.zoomBefore == nil then db.zoomBefore = now end
	local goal = math.min(target, db.zoomBefore)
	if now > goal + 0.5 then CameraZoomIn(now - goal)
	elseif now < goal - 0.5 then CameraZoomOut(goal - now) end
	return now, goal
end

local function inCombat() return InCombatLockdown and InCombatLockdown() end

------------------------------------------------------------------------
-- 적용 / 복원
------------------------------------------------------------------------
local function Apply()
	if inCombat() then pending = "apply" return end
	pending = nil
	db.snapshot = db.snapshot or {}
	db.released = db.released or {}
	for _, e in ipairs(PROFILE_KEYS) do
		if exists(e.cvar) and not db.released[e.cvar] then
			if db.snapshot[e.cvar] == nil then db.snapshot[e.cvar] = GetC(e.cvar) end
			write(e.cvar, profileValue(e))
		end
	end
	if not db.active then
		say("숲 모드 |cff3fa58eON|r")
		ZoomIn()
	end
	db.active = true
end

local function Restore(quiet)
	if inCombat() then pending = "restore" return end
	pending = nil
	if db.snapshot then
		for cvar, v in pairs(db.snapshot) do write(cvar, v) end
	end
	db.snapshot = nil
	db.released = nil
	ZoomRestore()
	if db.active and not quiet then say("숲 모드 OFF, 원래 그래픽 값으로 복원") end
	db.active = false
end

------------------------------------------------------------------------
-- 판정
------------------------------------------------------------------------
local function currentMap()
	if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
	return C_Map.GetBestMapForUnit("player")
end

local function isForest(mapID)
	local id, depth = mapID, 0
	while id and id > 0 and depth < 3 do
		if db.excluded[id] then return false end
		if db.zones[id] or (DEFAULT_ZONES[id] and not db.removedDefaults[id]) then return true end
		local info = C_Map.GetMapInfo(id)
		id = info and info.parentMapID
		depth = depth + 1
	end
	return false
end

local function wanted()
	if not featureOn() then return false end
	if db.manual ~= nil then return db.manual end
	return isForest(currentMap())
end

local function Evaluate()
	if not db then return end
	if wanted() then Apply() elseif db.active or db.snapshot then Restore() end
end

------------------------------------------------------------------------
-- 단축키 / 슬래시 (단축키: 게임 메뉴 › 단축키 › 아제로스 비서 숲 시야)
------------------------------------------------------------------------
function AzerothCompanionForest_Toggle()
	if not db then return end
	db.manual = not db.active
	say(db.manual and "수동 ON (자동 판정 무시)" or "수동 OFF (자동 판정 무시)")
	Evaluate()
end

local HELP = {
	"/fst on | off  : 수동으로 켜기/끄기",
	"/fst auto      : 수동 해제, 지역 자동 판정으로",
	"/fst restore   : 즉시 원래 값 복원 + 수동 OFF",
	"/fst disable | enable : 기능 전체 끄기/켜기",
	"/fst dump      : 현재 지역 번호, CVar 현재값/기본값/원래값",
	"/fst add | remove : 현재 지역을 숲 목록에 추가/제외",
	"/fst set <density|dist|offset|mode|...> <값> : 숲 프로필 값 변경",
	"/fst set zoom <야드> : 숲 진입 시 카메라 거리 (0 = 줌 안 함, 기본 15)",
	"/fst reset     : 숲 프로필 값을 기본으로",
}

local function Dump()
	local id = currentMap()
	local info = id and C_Map.GetMapInfo(id)
	say(("지역 %s (%s) 숲 판정=%s, 상태=%s, 수동=%s, 보류=%s, 기능=%s%s"):format(
		tostring(id), info and info.name or "?", tostring(id and isForest(id)),
		db.active and "ON" or "OFF", tostring(db.manual), tostring(pending),
		featureOn() and "켬" or "끔", AC and " (비서 모듈)" or ""))
	say(("카메라 거리 현재=%s 숲값=%s 진입전=%s"):format(
		canZoom() and ("%.1f"):format(GetCameraZoom() or -1) or "?", tostring(zoomTarget()), tostring(db.zoomBefore)))
	for _, e in ipairs(PROFILE_KEYS) do
		if exists(e.cvar) then
			local ok, def = pcall(GetDef, e.cvar)
			say(("%s(%s) 현재=%s 기본=%s 원래=%s 숲값=%s%s"):format(e.cvar, e.key, tostring(GetC(e.cvar)),
				tostring(ok and def), tostring(db.snapshot and db.snapshot[e.cvar]), profileValue(e),
				(db.released and db.released[e.cvar]) and " (사용자 변경으로 관리 중지)" or ""))
		else
			say(e.cvar .. " |cffff5555이 클라이언트에 없음|r")
		end
	end
end

SLASH_ACFORESTSIGHT1 = "/fst"
SLASH_ACFORESTSIGHT2 = "/숲시야"
SlashCmdList.ACFORESTSIGHT = function(msg)
	local cmd, a, b = strsplit(" ", strtrim(msg or ""):lower())
	if cmd == "on" then db.manual = true
	elseif cmd == "off" then db.manual = false
	elseif cmd == "auto" then db.manual = nil; say("지역 자동 판정")
	elseif cmd == "restore" then db.manual = false; Restore(); return
	elseif cmd == "disable" then setFeature(false); say("기능 끔")
	elseif cmd == "enable" then setFeature(true); say("기능 켬")
	elseif cmd == "dump" then Dump(); return
	elseif cmd == "add" or cmd == "remove" then
		local id = currentMap()
		if not id then say("지역을 알 수 없음") return end
		if cmd == "add" then db.zones[id] = true; db.excluded[id] = nil; db.removedDefaults[id] = nil
		else db.zones[id] = nil; db.excluded[id] = true end
		say(("지역 %d %s"):format(id, cmd == "add" and "숲 목록에 추가" or "숲 목록에서 제외"))
	elseif cmd == "set" and a == "zoom" and tonumber(b) then
		local n = tonumber(b)
		db.profile.zoom = n
		say(("숲 줌 거리 = %s야드%s"):format(b, n <= 0 and " (줌 기능 끔)" or ""))
		if not canZoom() then say("이 클라이언트에서 카메라 거리 함수를 찾지 못함") return end
		if not db.active then say("지금은 숲 모드 OFF: 다음 숲 진입 때 적용") return end
		local before, goal = ZoomSetLive()
		if before and goal then
			local capped = goal < n and (" (숲 진입 전 거리 %.1f 이상은 안 멀어짐)"):format(goal) or ""
			say(("카메라 %.1f → %.1f야드%s"):format(before, goal, capped))
		elseif before then
			say("숲 진입 전 거리로 되돌림")
		end
		return
	elseif cmd == "set" and a and b then
		local found
		for _, e in ipairs(PROFILE_KEYS) do if e.key == a then found = e end end
		if not found or not tonumber(b) then say("사용법: /fst set density 24") return end
		db.profile[a] = b
		say(("숲 프로필 %s = %s"):format(found.cvar, b))
		if db.active then Apply() end
		return
	elseif cmd == "reset" then db.profile = {}; say("숲 프로필 기본값으로"); if db.active then Apply() end; return
	else for _, l in ipairs(HELP) do say(l) end return end
	Evaluate()
end

------------------------------------------------------------------------
-- 아제로스 비서 모듈 등록 (0.3.0). 카드의 [켜기/끄기] = 기능 전체 켬·끔
------------------------------------------------------------------------
if AC then
	AC.RegisterModule(MOD, {
		title = "숲 시야", kind = "option", category = "adventure", addon = ADDON, slash = "/fst",
		onEnable = function() if db then Evaluate() end end,
		onDisable = function() if db then Evaluate() end end,
	})
	if type(AC.AddStatus) == "function" then
		AC.AddStatus(MOD, function()
			if not db then return nil end
			local lines = {}
			if not featureOn() then
				lines[1] = "꺼짐: 숲에 들어가도 바꾸지 않음"
			elseif db.active then
				local id = currentMap()
				local info = id and C_Map.GetMapInfo(id)
				lines[1] = "지금 숲 모드 ON" .. (info and info.name and (" · " .. info.name) or "") .. (db.manual and " (수동)" or "")
			else
				lines[1] = db.manual == false and "수동 OFF (/fst auto 로 자동 판정)" or "대기 중: 숲 지역에 들어가면 자동으로 켜짐"
			end
			local z = zoomTarget()
			lines[2] = z > 0 and ("숲 진입 시 카메라 %s야드 · 풀 줄임 · 캐릭터 표시"):format(z) or "카메라 줌 끔 · 풀 줄임 · 캐릭터 표시"
			return lines
		end)
	end
end

------------------------------------------------------------------------
-- 이벤트 (매 프레임 연산 없음)
------------------------------------------------------------------------
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("ZONE_CHANGED_INDOORS")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("CVAR_UPDATE")

f:SetScript("OnEvent", function(_, event, arg1, arg2)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		AzerothCompanionForestDB = AzerothCompanionForestDB or {}
		db = AzerothCompanionForestDB
		if db.enabled == nil then db.enabled = true end
		db.zones = db.zones or {}
		db.excluded = db.excluded or {}
		db.removedDefaults = db.removedDefaults or {}
		db.profile = db.profile or {}
		db.zoomBefore = nil   -- 이전 접속의 줌 기록은 의미 없음
		db.manual = nil   -- 수동 ON/OFF 는 이번 접속에만 유효, 접속마다 자동 판정으로 시작
		db.active = false
	elseif event == "PLAYER_ENTERING_WORLD" and not recovered then
		-- 계정 CVar 까지 다 불러온 뒤(첫 진입) 확인: 비정상 종료로 스냅샷이 남아 있으면 먼저 복원.
		recovered = true
		if db and db.snapshot then
			Restore(true)
			say("지난 접속에서 남은 값을 원래대로 복원함")
		end
		Evaluate()
	elseif event == "PLAYER_LOGOUT" then
		if db and db.snapshot then
			for cvar, v in pairs(db.snapshot) do pcall(SetC, cvar, tostring(v)) end
			db.snapshot, db.released, db.active, db.zoomBefore = nil, nil, false, nil
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pending == "apply" then Apply() elseif pending == "restore" then Restore() end
		Evaluate()
	elseif event == "CVAR_UPDATE" then
		-- 숲 모드 중 사용자가 그래픽 메뉴 등에서 직접 바꾼 값은 존중: 원래값으로 인정, 관리 중지.
		if applying or not db or not db.active or not db.snapshot then return end
		local cvar = arg1
		for _, e in ipairs(PROFILE_KEYS) do
			if e.cvar:lower() == tostring(cvar):lower() and db.snapshot[e.cvar] ~= nil then
				local now = GetC(e.cvar)
				local want = profileValue(e)
				local same = (tonumber(now) and tonumber(want)) and (math.abs(tonumber(now) - tonumber(want)) < 1e-4)
					or tostring(now) == tostring(want)
				if not same then
					db.snapshot[e.cvar] = nil
					db.released = db.released or {}
					db.released[e.cvar] = true
					say(e.cvar .. " 직접 변경 감지: 이 값은 이번 숲 모드에서 더 건드리지 않음")
				end
			end
		end
	else
		Evaluate()
	end
end)
