-- 1단계: 전문기술·숙련도 모으기
--   ① 코어 Character의 professions 칸(GetProfessions/GetProfessionInfo, 없으면 예전 기술 목록)을 그대로 받아 옵니다.
--      코어가 SKILL_LINES_CHANGED 때 다시 읽고 CHARACTER_CHANGED("professions")를 알리면 따라 갱신합니다.
--   ② 전문기술 창이 열려 있으면 C_TradeSkillUI.GetBaseProfessionInfo / GetChildProfessionInfo로
--      그 전문기술의 숙련도를 한 번 더 읽습니다(창 열림·목록 갱신 0.5초 뒤 한 번, 묶음).
--      다른 사람 링크·길드 목록을 보고 있거나 자료를 바꾸는 중이면 읽지 않습니다.
--   저장: AzerothCompanionCraftDB.chars[키].profs[전문기술 키] = { name, skillLine, rank, max, bonus, source, seenAt, gone }
--     전문기술 키 = skillLine 번호(없으면 "name:이름"). 지금 목록에서 빠진 전문기술은 지우지 않고 gone = true만 붙입니다.
--   게임 창의 필터·선택은 바꾸지 않습니다(읽기만).
local _, ns = ...
if not ns.AC then return end
local AC, Safe, Num, Str = ns.AC, ns.Safe, ns.Num, ns.Str

local Scan = {}
ns.Scan = Scan

local function ProfKey(skillLine, name)
  if skillLine then return skillLine end
  return "name:" .. tostring(name)
end
Scan.ProfKey = ProfKey

-- 화면 갱신 알림 (UI가 넣음)
ns.listeners = ns.listeners or {}
function ns.Changed(what)
  for _, fn in ipairs(ns.listeners) do Safe("갱신 " .. tostring(what), fn, what) end
end

-- 코어 기록에서 받아 오기 ------------------------------------------------------

function Scan.FromCore()
  local C = ns.Service("Character")
  if not (C and type(C.GetCharacter) == "function") then return false end
  local ok, me = pcall(C.GetCharacter)
  local pr = ok and type(me) == "table" and me.professions
  if type(pr) ~= "table" or type(pr.list) ~= "table" then return false end
  local rec = ns.Char()
  local seen, n = {}, 0
  for _, p in ipairs(pr.list) do
    local name, rank = Str(p.name), Num(p.rank)
    if name and rank then
      local skillLine = Num(p.skillLine)
      local key = ProfKey(skillLine, name)
      local e = rec.profs[key]
      if type(e) ~= "table" then e = {} rec.profs[key] = e end
      e.name, e.skillLine = name, skillLine
      e.rank, e.max = rank, Num(p.max)
      e.source = "core:" .. tostring(pr.source or "?")
      e.seenAt = Num(pr.seenAt) or time()
      e.gone = nil
      seen[key] = true
      n = n + 1
    end
  end
  -- 목록이 비어 있으면 API가 아직 준비되지 않은 것일 수 있어서 "빠짐" 표시를 하지 않습니다.
  if n > 0 then
    for key, e in pairs(rec.profs) do
      if not seen[key] and type(e) == "table" then e.gone = true end
    end
  end
  ns.Changed("profs")
  return true, n
end

-- 전문기술 창에서 읽기 ---------------------------------------------------------

local function TS() local t = rawget(_G, "C_TradeSkillUI") if type(t) == "table" then return t end return nil end

-- C_TradeSkillUI[name](...)을 pcall로. 함수가 없으면 nil
local function TSCall(name, ...)
  local t = TS()
  local fn = t and t[name]
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok then return nil end
  return a, b
end
ns.TSCall = TSCall

-- 내 전문기술이 아닌 것을 보고 있음(링크·길드원·길드 목록·NPC 제작)
local function ViewingOther()
  if TSCall("IsTradeSkillLinked") == true then return true end
  if TSCall("IsTradeSkillGuild") == true then return true end
  if TSCall("IsTradeSkillGuildMember") == true then return true end
  if TSCall("IsNPCCrafting") == true then return true end
  return false
end

-- 열린 창의 전문기술: { id, name, rank, max, bonus } 또는 nil, 이유
function Scan.ReadWindow()
  if not TS() then return nil, "no_api" end
  if TSCall("IsDataSourceChanging") == true then return nil, "changing" end
  if ViewingOther() then return nil, "other" end
  local base = TSCall("GetBaseProfessionInfo")
  if type(base) ~= "table" then return nil, "no_info" end
  local id = Num(base.professionID)
  if not id or id == 0 then return nil, "no_info" end
  local child = TSCall("GetChildProfessionInfo")
  local shown = base
  if type(child) == "table" and (Num(child.professionID) or 0) ~= 0 then shown = child end
  local rank = Num(shown.skillLevel)
  if not rank then return nil, "no_info" end
  return {
    id = id, name = Str(base.professionName), rank = rank,
    max = Num(shown.maxSkillLevel), bonus = Num(shown.skillModifier),
  }
end

function Scan.FromWindow()
  local w, why = Scan.ReadWindow()
  if not w then return false, why end
  local rec = ns.Char()
  -- 같은 번호(skillLine)가 있으면 그것, 없으면 같은 이름, 그것도 없으면 새로
  local key, e = w.id, rec.profs[w.id]
  if type(e) ~= "table" and w.name then
    for k, v in pairs(rec.profs) do
      if type(v) == "table" and v.name == w.name then key, e = k, v break end
    end
  end
  if type(e) ~= "table" then
    e = { skillLine = w.id }
    rec.profs[key] = e
  end
  e.name = w.name or e.name
  e.rank, e.max, e.bonus = w.rank, w.max or e.max, w.bonus
  e.windowID = w.id
  e.source = "window"
  e.seenAt = time()
  e.gone = nil
  ns.Changed("profs")
  return true, key, w
end

-- 창 열림·목록 갱신은 짧게 여러 번 오므로 0.5초 뒤 한 번만 읽습니다.
-- 창을 막 열면 레시피 목록이 아직 비어 있을 수 있어, 비었으면 1초 뒤 몇 번 더 읽습니다.
Scan.RETRY_MAX = 3
local pending = false
local retries = 0
local function ReadLater(delay)
  if pending then return end
  pending = true
  local After = C_Timer and C_Timer.After
  local function run()
    pending = false
    if not (ns.enabled and ns.tradeOpen) then return end
    local good, ok, key, w = pcall(Scan.FromWindow)
    if not good then
      ns.errors = ns.errors + 1
      ns.lastError = "전문기술 창 읽기: " .. tostring(ok)
      return
    end
    -- 2단계: 숙련도를 읽은 뒤 레시피·재료도 읽음 (Recipes.lua)
    if ok == true and ns.Recipes and ns.Recipes.Start then
      local fine, started, why = pcall(ns.Recipes.Start, key, w)
      if not fine then
        ns.errors = ns.errors + 1
        ns.lastError = "레시피 읽기 시작: " .. tostring(started)
      elseif started == false and why == "no_recipes" and retries < Scan.RETRY_MAX then
        retries = retries + 1
        ReadLater(1)
      end
    end
  end
  if type(After) == "function" then After(delay, run) else run() end
end
local function ReadSoon()
  retries = 0
  ReadLater(0.5)
end

ns.tradeOpen = false
ns.On("TRADE_SKILL_SHOW", function() ns.tradeOpen = true ReadSoon() end)
ns.On("TRADE_SKILL_LIST_UPDATE", function() if ns.tradeOpen then ReadSoon() end end)
ns.On("TRADE_SKILL_DATA_SOURCE_CHANGED", function() if ns.tradeOpen then ReadSoon() end end)
ns.On("TRADE_SKILL_CLOSE", function() ns.tradeOpen = false end)

-- 켜질 때: 코어 기록을 받고, 코어 알림을 구독합니다.
local function OnCharChanged(field)
  if field == "professions" and ns.enabled then Scan.FromCore() end
end
ns.onEnable[#ns.onEnable + 1] = function()
  Scan.FromCore()
  if AC.Subscribe then AC.Subscribe("CHARACTER_CHANGED", OnCharChanged) end
end
ns.onDisable[#ns.onDisable + 1] = function()
  if AC.Unsubscribe then AC.Unsubscribe("CHARACTER_CHANGED", OnCharChanged) end
  ns.tradeOpen = false
end

-- 화면용 목록: 숙련도가 높은 순, 빠진 전문기술은 뒤로
function Scan.List()
  local rec = ns.Char()
  local out = {}
  for key, e in pairs(rec.profs) do
    if type(e) == "table" and e.name then
      out[#out + 1] = {
        key = key, name = e.name, rank = e.rank, max = e.max, bonus = e.bonus,
        source = e.source, seenAt = e.seenAt, gone = e.gone and true or false,
      }
    end
  end
  table.sort(out, function(a, b)
    if a.gone ~= b.gone then return not a.gone end
    if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) > (b.rank or 0) end
    return a.name < b.name
  end)
  return out
end
