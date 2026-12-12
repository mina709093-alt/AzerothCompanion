-- 아제로스 비서: 성장 비서 (AzerothCompanion_Growth)
--   AZEROTH AI COMPANION의 주축 ③ 성장 비서입니다. 코어 AzerothCompanion이 꼭 있어야 합니다(TOC Dependencies).
--   0.1.0: 특성 API 진단(/성장 진단)만 있습니다. 결과를 저장 자료에 남겨 다음 단계(특성 순서 화면)의 근거로 씁니다.
--   전역은 AzerothCompanionGrowthDB(저장 자료)와 슬래시 명령 이름만 만듭니다. 이름 있는 프레임은 만들지 않습니다.
-- 이 파일: 코어 확인, 저장 자료 초기화, 모듈 등록, /성장 명령
local ADDON, ns = ...

local CORE_MIN = 1 -- 필요한 코어 version

local AC = rawget(_G, "AzerothCompanion")
if type(AC) ~= "table" or type(AC.version) ~= "number" or AC.version < CORE_MIN
    or type(AC.RegisterModule) ~= "function" then
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if cf and cf.AddMessage then
    cf:AddMessage("|cff7fd35a성장 비서|r: 아제로스 비서 코어(AzerothCompanion)가 없거나 오래되어 동작하지 않습니다.")
  end
  return
end
ns.AC = AC
ns.MODULE_ID = "Growth"

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (GetMeta and GetMeta(ADDON, "Version")) or "?"

-- 도우미 ----------------------------------------------------------------------

local function IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  return ok and r == true
end
ns.IsSecret = IsSecret
function ns.Str(v) if type(v) == "string" and not IsSecret(v) then return v end return nil end
function ns.Num(v) if type(v) == "number" and not IsSecret(v) then return v end return nil end

local function Print(msg)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("|cff7fd35a성장 비서|r: " .. tostring(msg)) end
end
ns.Print = Print
function ns.Line(s)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("  " .. tostring(s)) end
end

-- 오류가 나도 게임을 막지 않게 감쌉니다. 횟수와 마지막 오류는 /성장 상태 에 보입니다.
ns.errors = 0
local function Safe(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    ns.errors = ns.errors + 1
    ns.lastError = tostring(where) .. ": " .. tostring(err)
  end
  return ok, err
end
ns.Safe = Safe

-- 캐릭터 키 "이름-서버" (이 클라이언트는 서버 이름이 빈 글이라 "이름-", 코어와 같은 꼴)
function ns.CharKey()
  local name = ns.Str((UnitName and UnitName("player"))) or "?"
  local realm = ns.Str((GetRealmName and GetRealmName())) or "?"
  return name .. "-" .. realm
end

-- 전투 중이면 전투가 끝난 뒤 한 번 부름(같은 이름은 마지막 것만)
local later = {}
function ns.AfterCombat(name, fn)
  if not (InCombatLockdown and InCombatLockdown()) then Safe(name, fn) return true end
  later[name] = fn
  return false
end

function ns.Service(name)
  local s = AC.Get and AC.Get(name)
  if type(s) == "table" then return s end
  return nil
end

-- 저장 자료: { diagBy = { ["이름-서버"] = 진단 결과 }, diagLast = "이름-서버",
--   (0.2.0) ui = { pos }, order = { ["이름-서버"] = 찍은 순서 기록(Record.lua) } } (없으면 채움, 기존 키는 지우지 않음)
local function InitDB()
  local db = rawget(_G, "AzerothCompanionGrowthDB")
  if type(db) ~= "table" then db = {} end
  AzerothCompanionGrowthDB = db
  if type(db.diagBy) ~= "table" then db.diagBy = {} end
  if type(db.ui) ~= "table" then db.ui = {} end
  if type(db.order) ~= "table" then db.order = {} end
  ns.db = db
  return db
end
ns.InitDB = InitDB

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      self:UnregisterEvent("ADDON_LOADED")
      Safe("초기화", InitDB)
    end
  elseif event == "PLAYER_LOGIN" then
    if not ns.db then Safe("초기화", InitDB) end
  elseif event == "PLAYER_REGEN_ENABLED" then
    local list = later
    later = {}
    for name, fn in pairs(list) do Safe(name, fn) end
  end
end)

ns.enabled = true
AC.RegisterModule(ns.MODULE_ID, {
  title = "성장 비서",
  kind = "pillar",
  addon = ADDON,
  open = function() if ns.UI and ns.UI.Toggle then ns.UI.Toggle() end end, -- (0.6.0) 비서 창 [열기] (코어 0.2.0)
  slash = "/성장",
  onEnable = function() ns.enabled = true end,
  onDisable = function()
    ns.enabled = false
    if ns.UI and ns.UI.Hide then Safe("끄기", ns.UI.Hide) end
  end,
})

-- /성장 명령 --------------------------------------------------------------------

local function Help()
  Print(ns.version .. " 명령")
  ns.Line("/성장 : 성장 비서 창 열기·닫기 (특성 트리·남은 점수·다음 추천·찍은 순서)")
  ns.Line("/성장 레벨 : [레벨] 탭으로 열기 (다음 레벨 예상 시간·앞으로 몇 레벨·지난 레벨 기록)")
  ns.Line("/성장 주문 : [주문] 탭으로 열기 (직업 상급자 창을 한 번 열면 지금·앞으로 배울 주문과 비용)")
  ns.Line("/성장 장비 : [장비] 탭으로 열기 (전리품 도우미 BiS 목표를 얻을 수 있는 레벨 순으로)")
  ns.Line("/성장 진단 : 특성 API가 무엇을 돌려주는지 읽어서 저장합니다(전투 밖에서). /reload 하면 파일에 남습니다.")
  ns.Line("/성장 상태 : 버전·켜짐 여부·마지막 진단·오류 수")
end

local function Status()
  local db = ns.db or InitDB()
  local key = db.diagLast
  local d = key and db.diagBy[key]
  Print(("%s · 모듈 %s · 마지막 진단 %s"):format(ns.version, ns.enabled and "켬" or "끔",
    d and (tostring(key) .. " " .. tostring(d.when or "?")) or "없음"))
  if ns.errors > 0 then
    ns.Line(("감싼 오류 %d번 (마지막: %s)"):format(ns.errors, tostring(ns.lastError)))
  end
end

local function Slash(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "상태" or msg == "status" then return Status() end
  if msg == "진단" or msg == "diag" then
    if not ns.enabled then
      Print("성장 비서가 꺼져 있습니다. /비서 모듈 Growth 켬 으로 켭니다.")
      return
    end
    if ns.Diag and ns.Diag.Run then return ns.Diag.Run() end
    return
  end
  local tab = ({ ["레벨"] = "level", level = "level", ["주문"] = "spell", spell = "spell", ["장비"] = "gear", gear = "gear" })[msg]
  if tab then
    if not ns.enabled then
      Print("성장 비서가 꺼져 있습니다. /비서 모듈 Growth 켬 으로 켭니다.")
      return
    end
    if InCombatLockdown and InCombatLockdown() then Print("전투 중이라 전투가 끝나면 창을 엽니다.") end
    return ns.AfterCombat("창 열기", function() ns.UI.Open(tab) end)
  end
  if msg == "" then
    if not ns.enabled then
      Print("성장 비서가 꺼져 있습니다. /비서 모듈 Growth 켬 으로 켭니다.")
      return
    end
    if ns.UI and ns.UI.Toggle then return ns.UI.Toggle() end
  end
  if msg ~= "" and msg ~= "도움" and msg ~= "help" then
    Print("모르는 명령입니다: " .. msg)
  end
  Help()
end

SLASH_AZEROTHCOMPANIONGROWTH1 = "/성장"
SLASH_AZEROTHCOMPANIONGROWTH2 = "/acgrow"
SlashCmdList["AZEROTHCOMPANIONGROWTH"] = function(msg) Safe("명령", Slash, msg) end
