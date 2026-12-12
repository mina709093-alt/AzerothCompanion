-- 아제로스 비서: 상황 비서 (AzerothCompanion_Advisor)
--   AZEROTH AI COMPANION의 주축 ④ 상황 비서입니다. 코어 AzerothCompanion이 꼭 있어야 합니다(TOC Dependencies).
--   0.1.0: [장비] 화면 하나. 전리품 도우미(LootAssist)의 BiS 목표를 읽기만 합니다(LootAssistAPI.BiSList).
--   전역은 AzerothCompanionAdvisorDB(저장 자료)와 슬래시 명령 이름만 만듭니다. 이름 있는 프레임은 만들지 않습니다.
-- 이 파일: 코어 확인, 저장 자료 초기화, 모듈 등록, 전투 뒤로 미루기, /상황 명령
local ADDON, ns = ...

local CORE_MIN = 1 -- 필요한 코어 version

local AC = rawget(_G, "AzerothCompanion")
if type(AC) ~= "table" or type(AC.version) ~= "number" or AC.version < CORE_MIN
    or type(AC.RegisterModule) ~= "function" then
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if cf and cf.AddMessage then
    cf:AddMessage("|cff1e90ff상황 비서|r: 아제로스 비서 코어(AzerothCompanion)가 없거나 오래되어 동작하지 않습니다.")
  end
  return
end
ns.AC = AC
ns.MODULE_ID = "Advisor"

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
  if cf and cf.AddMessage then cf:AddMessage("|cff1e90ff상황 비서|r: " .. tostring(msg)) end
end
ns.Print = Print

-- 오류가 나도 게임을 막지 않게 감쌉니다. 횟수와 마지막 오류는 /상황 상태 에 보입니다.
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

function ns.Service(name)
  local s = AC.Get and AC.Get(name)
  if type(s) == "table" then return s end
  return nil
end

-- 저장 자료: { ui = { pos, tier } } (없으면 채움, 기존 키는 지우지 않음)
local function InitDB()
  local db = rawget(_G, "AzerothCompanionAdvisorDB")
  if type(db) ~= "table" then db = {} end
  AzerothCompanionAdvisorDB = db
  if type(db.ui) ~= "table" then db.ui = {} end
  ns.db = db
  return db
end
ns.InitDB = InitDB

-- 전투 중이면 전투가 끝난 뒤 한 번 부름(같은 이름은 마지막 것만)
local later = {}
function ns.AfterCombat(name, fn)
  if not (InCombatLockdown and InCombatLockdown()) then Safe(name, fn) return true end
  later[name] = fn
  return false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ns.onLogin = {}
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      self:UnregisterEvent("ADDON_LOADED")
      Safe("초기화", InitDB)
    end
  elseif event == "PLAYER_LOGIN" then
    if not ns.db then InitDB() end
    for _, fn in ipairs(ns.onLogin) do Safe("접속", fn) end
  elseif event == "PLAYER_REGEN_ENABLED" then
    local list = later
    later = {}
    for name, fn in pairs(list) do Safe(name, fn) end
  end
end)

ns.enabled = true
AC.RegisterModule(ns.MODULE_ID, {
  title = "상황 비서",
  kind = "pillar",
  addon = ADDON,
  open = function() if ns.UI and ns.UI.Toggle then ns.UI.Toggle() end end, -- (0.7.0) 비서 창 [열기] (코어 0.2.0)
  slash = "/상황",
  onEnable = function() ns.enabled = true end,
  onDisable = function()
    ns.enabled = false
    if ns.UI and ns.UI.Hide then Safe("끄기", ns.UI.Hide) end
  end,
})

-- /상황 명령 --------------------------------------------------------------------

local function Help()
  Print(ns.version .. " 명령")
  local cf = DEFAULT_CHAT_FRAME
  local function line(s) if cf and cf.AddMessage then cf:AddMessage("  " .. s) end end
  line("/상황 : 상황 비서 창 열기·닫기 ([지금 할 일]·[장비] 화면)")
  line("/상황 상태 : 버전·켜짐 여부·오류 수")
  line("/상황 자동계산 [켜기|끄기] : BiS 자동 계산(기본 켬. 접속·퀘스트 제출·레벨업 뒤 조용히)")
  line("/상황 한줄 [켜기|끄기] : 늘 보이는 한 줄(기본 켬. 다음 할 일 · 다음 레벨 · 노릴 템, 끌어서 옮김)")
end

local function Status()
  local L, why
  if ns.Gear then L, why = ns.Gear.Loot() end
  Print(("%s · 모듈 %s · 전리품 도우미 %s"):format(ns.version, ns.enabled and "켬" or "끔",
    L and "연결됨" or (why == "OLD" and "오래됨(0.18.0 이상 필요)" or "없음")))
  if ns.Auto then Print("BiS 자동 계산: " .. (ns.Auto.On() and "켬" or "끔")) end
  if ns.Line then Print("늘 보이는 한 줄: " .. (ns.Line.On() and "켬" or "끔")) end
  if ns.errors > 0 then
    local cf = DEFAULT_CHAT_FRAME
    if cf and cf.AddMessage then
      cf:AddMessage(("  감싼 오류 %d번 (마지막: %s)"):format(ns.errors, tostring(ns.lastError)))
    end
  end
end

local function Slash(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "도움" or msg == "help" then return Help() end
  if msg == "상태" or msg == "status" then return Status() end
  local sub, arg = msg:match("^(%S+)%s*(.*)$")
  if (sub == "자동계산" or sub == "auto") and ns.Auto then return ns.Auto.Command(arg) end
  if (sub == "한줄" or sub == "line") and ns.Line then return ns.Line.Command(arg) end
  if msg ~= "" then Print("모르는 명령입니다: " .. msg .. " (/상황 도움)") return end
  if not ns.enabled then
    Print("상황 비서가 꺼져 있습니다. /비서 모듈 Advisor 켬 으로 켭니다.")
    return
  end
  if ns.UI and ns.UI.Toggle then Safe("창", ns.UI.Toggle) end
end

SLASH_AZEROTHCOMPANIONADVISOR1 = "/상황"
SLASH_AZEROTHCOMPANIONADVISOR2 = "/acadv"
SlashCmdList["AZEROTHCOMPANIONADVISOR"] = function(msg) Safe("명령", Slash, msg) end
