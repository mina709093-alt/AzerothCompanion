-- 장비 계획 (0.5.0, 화면 코드 없음, 읽기만)
--   전리품 도우미 BiS "지금 구간"(LootAssistAPI.BiSList("pre"), 0.18.0) 목록에서 아직 못 얻은 칸별 목표를
--   얻을 수 있는 레벨 순으로 늘어놓습니다. 칸별 BiS 화면은 상황 비서 [장비]에 있으니 여기서는 "언제"만 봅니다.
--   얻을 수 있는 레벨: 퀘스트 경로 = 받는 최소 레벨(req, 없으면 min), 던전 보스 = 던전 입장 레벨(levels[1]),
--   제작 = 레벨을 모름. 경로 중 가장 이른 레벨. 모르면 "언제인지 모름"으로 둡니다(추측 안 함).
--   계산은 걸지 않습니다(BiSStart 안 부름). 계산 전이면 확인 불가. 자료 출처: 코어 서비스 "Loot", 없으면 rawget.
local _, ns = ...
if not ns.AC then return end

local GR = {}
ns.Gear = GR

GR.TIER = "pre"

local function Loot()
  local s = ns.Service("Loot")
  if type(s) ~= "table" then s = rawget(_G, "LootAssistAPI") end
  if type(s) ~= "table" then return nil, "NONE" end
  if type(s.BiSList) ~= "function" then return nil, "OLD" end
  return s
end
GR.Loot = Loot

GR.WHY = {
  NONE = "확인 불가(전리품 도우미 LootAssist가 없습니다)",
  OLD = "확인 불가(전리품 도우미를 0.18.0 이상으로 올려 주세요)",
  ERROR = "확인 불가(전리품 도우미에서 목록을 읽지 못했습니다)",
  NOT_READY = "확인 불가(상황 비서 [장비]나 /전리품 목표에서 BiS를 계산하면 보입니다)",
}

-- 경로 하나를 얻을 수 있는 레벨(모르면 nil)과 짧은 글
function GR.PathLevel(p)
  if type(p) ~= "table" then return nil end
  if p.type == "quest" then
    local lv = ns.Num(p.req)
    if not lv or lv <= 0 then lv = ns.Num(p.min) end
    if lv and lv <= 0 then lv = nil end
    return lv
  elseif p.type == "boss" then
    return type(p.levels) == "table" and ns.Num(p.levels[1]) or nil
  end
  return nil
end

local function PathText(p)
  local t = ns.Str(p.text)
  if t and t ~= "" then return t end
  if p.type == "quest" then return "퀘스트 " .. (ns.Str(p.name) or tostring(p.quest or "?")) end
  if p.type == "boss" then return "던전 " .. (ns.Str(p.boss) or "?") end
  if p.type == "craft" then return "제작 " .. (ns.Str(p.name) or "?") end
  return "?"
end

-- 아이템 이름: 게임 이름 → 목록 이름 → "아이템 N"
function GR.Name(id, fallback)
  local CI = rawget(_G, "C_Item")
  if CI and type(CI.GetItemNameByID) == "function" and id then
    local ok, n = pcall(CI.GetItemNameByID, id)
    n = ok and ns.Str(n)
    if n and n ~= "" then return n end
  end
  return ns.Str(fallback) or ("아이템 " .. tostring(id))
end

-- 보여 줄 것: { label, cap, secured, worn, need, now = { 항목 }, ahead = { { level, items } }, unknown = { 항목 }, why }
--   항목 = { slot(칸 이름), id, name, rank, level(얻을 수 있는 레벨), how(경로 글) }
function GR.Plan(level)
  level = level or ns.Num(UnitLevel and UnitLevel("player")) or 0
  local o = { now = {}, ahead = {}, unknown = {} }
  local L, why = Loot()
  if not L then o.why = GR.WHY[why] return o end
  GR.Watch() -- 코어 서비스가 접속 뒤에 생겨도 한 번은 구독
  local ok, r = pcall(L.BiSList, GR.TIER)
  if not ok or type(r) ~= "table" then o.why = GR.WHY.ERROR return o end
  if not r.ready then o.why = GR.WHY.NOT_READY return o end
  o.label, o.cap = ns.Str(r.label), ns.Num(r.cap)
  o.secured, o.worn, o.need = ns.Num(r.secured) or 0, ns.Num(r.worn) or 0, ns.Num(r.need) or 0
  o.ready = true
  local byLevel = {}
  for _, g in ipairs(type(r.groups) == "table" and r.groups or {}) do
    if type(g) == "table" and type(g.items) == "table" and (ns.Num(g.secured) or 0) < (ns.Num(g.need) or 1) then
      -- 목표: 상황 비서와 같이 target, 없으면 아직 안 얻은 첫 항목
      local target
      for _, it in ipairs(g.items) do
        if type(it) == "table" and g.target and it.id == g.target then target = it break end
      end
      if not target then
        for _, it in ipairs(g.items) do
          if type(it) == "table" and (it.state == nil or it.state == "need") then target = it break end
        end
      end
      if target then
        local best, how
        for _, p in ipairs(type(target.paths) == "table" and target.paths or {}) do
          local lv = GR.PathLevel(p)
          if lv and (not best or lv < best) then best, how = lv, PathText(p) end
        end
        local first = type(target.paths) == "table" and target.paths[1]
        local it = { slot = ns.Str(g.label) or tostring(g.group), id = target.id, rank = target.rank,
          name = GR.Name(target.id, target.name), level = best, how = how or (first and PathText(first)) or nil }
        if not best then
          o.unknown[#o.unknown + 1] = it
        elseif best <= level then
          o.now[#o.now + 1] = it
        else
          byLevel[best] = byLevel[best] or { level = best, items = {} }
          table.insert(byLevel[best].items, it)
        end
      end
    end
  end
  local function bySlot(a, b) return (a.slot or "") < (b.slot or "") end
  table.sort(o.now, bySlot)
  table.sort(o.unknown, bySlot)
  for _, b in pairs(byLevel) do
    table.sort(b.items, bySlot)
    o.ahead[#o.ahead + 1] = b
  end
  table.sort(o.ahead, function(a, b) return a.level < b.level end)
  return o
end

function GR.ItemText(it)
  local s = ("%s · %s"):format(it.slot, it.name)
  if it.rank then s = s .. (" (%d위)"):format(it.rank) end
  if it.how then s = s .. " · " .. it.how end
  return s
end

-- 레벨 하나에 얻을 수 있게 되는 장비 수 (Level.lua 계획 줄이 씀)
function GR.At(plan, lv)
  for _, b in ipairs(plan and plan.ahead or {}) do
    if b.level == lv then return #b.items end
  end
  return nil
end

-- 전리품 도우미 목록이 바뀌면(계산 끝·장비 바뀜) [장비] 탭이 열려 있을 때만 갱신. 등록은 한 번
local watching = false
function GR.Watch()
  if watching then return end
  local L = Loot()
  if not (L and type(L.OnChange) == "function") then return end
  watching = true
  pcall(L.OnChange, function()
    if ns.enabled and ns.UI and ns.UI.IsShown and ns.UI.IsShown() and ns.UI.View() == "gear" then ns.UI.Queue() end
  end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() ns.Safe("장비 구독", GR.Watch) end)
