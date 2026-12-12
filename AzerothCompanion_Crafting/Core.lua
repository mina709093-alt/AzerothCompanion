-- 아제로스 비서: 제작 비서 (AzerothCompanion_Crafting)
--   AZEROTH AI COMPANION의 주축 ② 전문기술 제작 매니저입니다. 코어 AzerothCompanion이 꼭 있어야 합니다(TOC Dependencies).
--   전역은 AzerothCompanionCraftDB(저장 자료)와 슬래시 명령 이름만 만듭니다. 이름 있는 프레임은 만들지 않습니다.
--   길 안내·가방/은행·아이템 보호·모양은 코어 서비스(Route, Character, Items, Skin)를 씁니다.
-- 이 파일: 코어 확인, 저장 자료 초기화, 모듈 등록, 이벤트 나눠 주기, /제작 명령
local ADDON, ns = ...

local CORE_MIN = 1 -- 필요한 코어 version

local AC = rawget(_G, "AzerothCompanion")
if type(AC) ~= "table" or type(AC.version) ~= "number" or AC.version < CORE_MIN
    or type(AC.RegisterModule) ~= "function" then
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if cf and cf.AddMessage then
    cf:AddMessage("|cff1e90ff제작 비서|r: 아제로스 비서 코어(AzerothCompanion)가 없거나 오래되어 동작하지 않습니다.")
  end
  return
end
ns.AC = AC
ns.MODULE_ID = "Crafting"
ns.SCHEMA = 1 -- 저장 자료 모양 번호. 달라도 지우지 않습니다.

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (GetMeta and GetMeta(ADDON, "Version")) or "?"

-- 도우미 ----------------------------------------------------------------------

local function Copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[Copy(k)] = Copy(v) end
  return o
end
ns.Copy = Copy

local function IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  return ok and r == true
end
ns.IsSecret = IsSecret

-- 비밀값이 아닌 숫자·문자열만 돌려줌
function ns.Num(v) if type(v) == "number" and not IsSecret(v) then return v end return nil end
function ns.Str(v) if type(v) == "string" and not IsSecret(v) then return v end return nil end

local function Print(msg)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("|cff1e90ff제작 비서|r: " .. tostring(msg)) end
end
ns.Print = Print

-- 들여 쓴 채팅 줄 (Print 다음 줄들)
function ns.PrintLine(msg)
  local cf = DEFAULT_CHAT_FRAME
  if cf and cf.AddMessage then cf:AddMessage("  " .. tostring(msg)) end
end

-- 오류가 나도 게임을 막지 않게 감쌉니다. 횟수와 마지막 오류는 /제작 상태 에 보입니다.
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

-- "3분 전" 같은 글
function ns.Ago(t)
  if type(t) ~= "number" then return "기록 없음" end
  local d = time() - t
  if d < 60 then return "방금" end
  if d < 3600 then return math.floor(d / 60) .. "분 전" end
  if d < 86400 then return math.floor(d / 3600) .. "시간 전" end
  return math.floor(d / 86400) .. "일 전"
end

-- 서비스 (코어가 Provide한 것)
function ns.Service(name)
  local s = AC.Get and AC.Get(name)
  if type(s) == "table" then return s end
  return nil
end

-- 저장 자료 -------------------------------------------------------------------

local DEFAULTS = { chars = {}, ui = {} }

-- 없으면 기본값을 채웁니다. 이미 있는 값은 지우지 않습니다(코어 InitDB와 같은 규칙).
local function InitDB()
  local db = rawget(_G, "AzerothCompanionCraftDB")
  if type(db) ~= "table" then db = {} end
  AzerothCompanionCraftDB = db
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then
      db[k] = Copy(v)
    elseif type(db[k]) ~= type(v) then
      if db[k .. "_old"] == nil then db[k .. "_old"] = db[k] end
      db[k] = Copy(v)
    end
  end
  if type(db.schema) ~= "number" then
    db.schema = ns.SCHEMA
  elseif db.schema < ns.SCHEMA then
    db.schemaFrom = db.schema
    db.schema = ns.SCHEMA
  end
  ns.db = db
  return db
end
ns.InitDB = InitDB

-- 지금 캐릭터 키 (코어 Character와 같은 "이름-서버")
function ns.MyKey()
  local C = ns.Service("Character")
  if C and type(C.MyKey) == "function" then
    local ok, key = pcall(C.MyKey)
    if ok and type(key) == "string" then return key end
  end
  local name = ns.Str(UnitName and UnitName("player")) or "?"
  local realm = ns.Str(GetRealmName and GetRealmName()) or ""
  return name .. "-" .. realm
end

-- 지금 캐릭터 기록 (없으면 만듦)
function ns.Char()
  local db = ns.db or InitDB()
  local key = ns.MyKey()
  local rec = db.chars[key]
  if type(rec) ~= "table" then
    rec = {}
    db.chars[key] = rec
  end
  if type(rec.profs) ~= "table" then rec.profs = {} end
  return rec, key
end

-- 이벤트 ----------------------------------------------------------------------
-- 다른 파일은 ns.On(이벤트, fn)으로 처리기를 넣습니다. 모듈이 켜져 있을 때만 게임 이벤트를 등록합니다.
-- 이 클라이언트에 없는 이벤트는 등록하다 오류가 나도 건너뜁니다(ns.badEvents에 기록).

local handlers, order = {}, {}
ns.badEvents = {}
local ev = CreateFrame("Frame")

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    order[#order + 1] = event
  end
  local list = handlers[event]
  list[#list + 1] = fn
  if ns.enabled and not ev:IsEventRegistered(event) then
    local ok, res = pcall(ev.RegisterEvent, ev, event)
    if not ok or res == false then ns.badEvents[event] = true end
  end
end

ev:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for _, fn in ipairs(list) do Safe("이벤트 " .. tostring(event), fn, event, ...) end
end)

local function RegisterAll()
  for _, e in ipairs(order) do
    local ok, res = pcall(ev.RegisterEvent, ev, e)
    if not ok or res == false then ns.badEvents[e] = true end
  end
end

-- 모듈 ------------------------------------------------------------------------

ns.enabled = false
ns.onEnable, ns.onDisable = {}, {}

local function Enable()
  if ns.enabled then return end
  if not ns.db then InitDB() end
  ns.enabled = true
  RegisterAll()
  for _, fn in ipairs(ns.onEnable) do Safe("켜기", fn) end
end

local function Disable()
  if not ns.enabled then return end
  ns.enabled = false
  ev:UnregisterAllEvents()
  for _, fn in ipairs(ns.onDisable) do Safe("끄기", fn) end
end
ns.Enable, ns.Disable = Enable, Disable

-- 저장 자료는 이 애드온이 다 읽힌 뒤(ADDON_LOADED) 준비합니다. 모듈 켜기는 코어가 접속 때 부릅니다.
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, _, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  Safe("초기화", InitDB)
end)

AC.RegisterModule(ns.MODULE_ID, {
  title = "제작 비서",
  kind = "pillar",
  open = function() if ns.UI and ns.UI.Toggle then ns.UI.Toggle() end end, -- (0.21.0) 비서 창 [열기] (코어 0.2.0)
  slash = "/제작",
  onEnable = function() Enable() end,
  onDisable = function() Disable() end,
})

-- 명령 (/제작, /accraft) ------------------------------------------------------
-- 다른 파일은 ns.commands[명령] = { fn = 함수, help = "설명", order = 숫자 }를 넣습니다.

ns.commands = {}

local function Help()
  Print(ns.version .. " 명령")
  local list = {}
  for name, c in pairs(ns.commands) do list[#list + 1] = { name = name, c = c } end
  table.sort(list, function(a, b) return (a.c.order or 0) < (b.c.order or 0) end)
  ns.PrintLine("/제작 : 제작 비서 창 열기·닫기")
  for _, it in ipairs(list) do
    if it.c.help then ns.PrintLine("/제작 " .. it.name .. " : " .. it.c.help) end
  end
end

ns.commands["도움"] = { order = 99, fn = Help }
ns.commands["help"] = { fn = Help }

ns.commands["상태"] = { order = 90, help = "버전·켜짐 여부·오류 수", fn = function()
  Print(string.format("%s · 모듈 %s · 자료 번호 %s", ns.version, ns.enabled and "켬" or "끔",
    tostring(ns.db and ns.db.schema or "-")))
  local rec = ns.db and ns.db.chars[ns.MyKey()]
  local n = 0
  if rec and type(rec.profs) == "table" then for _ in pairs(rec.profs) do n = n + 1 end end
  ns.PrintLine("이 캐릭터의 전문기술 기록: " .. n .. "개")
  local bad = {}
  for e in pairs(ns.badEvents) do bad[#bad + 1] = e end
  table.sort(bad)
  if #bad > 0 then ns.PrintLine("등록 못 한 이벤트: " .. table.concat(bad, ", ")) end
  if ns.errors > 0 then
    ns.PrintLine(string.format("감싼 오류 %d번 (마지막: %s)", ns.errors, tostring(ns.lastError)))
  end
end }

local function Slash(msg)
  msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  local c = ns.commands[cmd]
  if c then
    Safe("명령 " .. cmd, c.fn, rest)
    return
  end
  if cmd ~= "" then
    Print("모르는 명령입니다: " .. cmd .. " (/제작 도움)")
    return
  end
  if not ns.enabled then
    Print("제작 비서가 꺼져 있습니다. /비서 모듈 Crafting 켬 으로 켭니다.")
    return
  end
  if ns.UI and ns.UI.Toggle then Safe("창", ns.UI.Toggle) end
end
ns.Slash = Slash

SLASH_AZEROTHCOMPANIONCRAFT1 = "/제작"
SLASH_AZEROTHCOMPANIONCRAFT2 = "/accraft"
SlashCmdList["AZEROTHCOMPANIONCRAFT"] = Slash
