-- 가방·은행 비교와 재료 표시 (4단계)
--   계획에 필요한 재료를 이 캐릭터의 가방·은행 수와 비교합니다. 수는 코어 Character.CountItem을 그대로 씁니다(따로 저장 안 함).
--   분류: enough(충분) / short(추가 확보 필요) / unused(이 전문기술 재료인데 계획에 안 쓰임)
--   은행은 은행 창을 열 때만 읽히므로 마지막 확인 시각(bankSeenAt)을 같이 보여 줍니다.
--   계획에 필요한 재료는 코어 Items.Tag(아이템, "Crafting", 이유, 필요 수량)로 표시해서 다른 기능이 팔거나 버리지 않게 합니다.
--     부족 수는 코어 Items.Need가 (표시된 필요 합계 - 가진 수)로 계산합니다.
--     이 캐릭터가 표시한 것만 기억(chars[키].tagged)했다가 더 이상 필요 없으면 Untag 합니다.
local _, ns = ...
if not ns.AC or not ns.Plan then return end
local Num, Safe, P = ns.Num, ns.Safe, ns.Plan

local S = {}
ns.Stock = S
S.OWNER = "Crafting"
S.DELAY = 1 -- 가방이 여러 번 바뀌어도 1초 뒤 한 번만 표시를 맞춤

local function Character() return ns.Service("Character") end

-- 이 캐릭터의 가방·은행 수와 다른 캐릭터 합계
--   → { bags, bank, have = bags + bank, alts }
function S.Count(itemID)
  local C = Character()
  local out = { bags = 0, bank = 0, have = 0, alts = 0 }
  if not (C and type(C.CountItem) == "function") then return out end
  local ok, per = pcall(C.CountItem, itemID)
  if not ok or type(per) ~= "table" then return out end
  local me = ns.MyKey()
  for key, e in pairs(per) do
    if type(e) == "table" then
      if key == me then
        out.bags, out.bank = Num(e.bags) or 0, Num(e.bank) or 0
      else
        out.alts = out.alts + (Num(e.total) or 0)
      end
    end
  end
  out.have = out.bags + out.bank
  return out
end

-- 은행 마지막 확인 시각(없으면 nil = 아직 은행을 열지 않음)
function S.BankSeenAt()
  local C = Character()
  if not (C and type(C.GetCharacter) == "function") then return nil end
  local ok, rec = pcall(C.GetCharacter, ns.MyKey())
  if not ok or type(rec) ~= "table" or type(rec.bank) ~= "table" then return nil end
  return Num(rec.bank.seenAt)
end

-- 계획의 재료를 가진 수와 비교
--   → { rows = { { id, name, need, bags, bank, have, short, alts, status } }, unused = { 같은 모양, status = "unused" },
--       bankSeenAt, shortN, enoughN }
function S.Compare(plan)
  local db = ns.db
  local out = { rows = {}, unused = {}, shortN = 0, enoughN = 0, bankSeenAt = S.BankSeenAt() }
  if type(plan) ~= "table" then return out end
  local used = {}
  for _, m in ipairs(plan.mats or {}) do
    local c = S.Count(m.id)
    local short = m.n - c.have
    if short < 0 then short = 0 end
    local row = { id = m.id, name = m.name or (db and db.items[m.id]), need = m.n, bags = c.bags, bank = c.bank,
      have = c.have, alts = c.alts, short = short, status = short > 0 and "short" or "enough" }
    if short > 0 then out.shortN = out.shortN + 1 else out.enoughN = out.enoughN + 1 end
    out.rows[#out.rows + 1] = row
    used[m.id] = true
  end
  -- 부족한 것 먼저, 그다음 필요 수가 큰 순
  table.sort(out.rows, function(a, b)
    if (a.short > 0) ~= (b.short > 0) then return a.short > 0 end
    if a.need ~= b.need then return a.need > b.need end
    return a.id < b.id
  end)
  -- 이 전문기술 레시피의 재료 중 가지고 있지만 계획에 안 쓰는 것
  local seen = {}
  for _, r in pairs(db and db.recipes or {}) do
    if type(r) == "table" and r.prof == plan.key and type(r.reagents) == "table" then
      for _, rg in ipairs(r.reagents) do
        local id = rg[1]
        if id and not used[id] and not seen[id] then
          seen[id] = true
          local c = S.Count(id)
          if c.have > 0 then
            out.unused[#out.unused + 1] = { id = id, name = db.items[id], need = 0, bags = c.bags, bank = c.bank,
              have = c.have, alts = c.alts, short = 0, status = "unused" }
          end
        end
      end
    end
  end
  table.sort(out.unused, function(a, b)
    if a.have ~= b.have then return a.have > b.have end
    return a.id < b.id
  end)
  return out
end

-- (0.32.0) 범위별 비교: scope = "step"(이번 단계) / "next"(다음 단계) / "goal"(목표까지 전체)
--   step·next는 Planner.Steps(1회 재료 × 남은 권장 횟수, 앞 단계가 쓴 만큼 뺀 가방·은행)를 Compare와 같은 모양으로 바꿉니다.
--   목표 전체 결과를 잘라 쓰지 않습니다(research/crafting_material_scope/).
--   next의 bags·bank·have = 이번 단계가 쓰고 남는 수, own = 지금 가진 수 전체.
--   goal은 Compare 그대로 + 줄마다 byStep = { { i, name, need } }(어느 단계에서 얼마나 쓰는지), 부족 → 먼저 쓰는 단계 순.
--   → Compare 모양 + { scope, idx, step(계획 단계 표), view(Steps 줄), none(그 단계 없음), ready(모두 있음), bagsReady(가방만으로 됨) }
S.SCOPES = { "step", "next", "goal" }
function S.CompareScope(plan, scope, views)
  if scope ~= "step" and scope ~= "next" then
    local out = S.Compare(plan)
    out.scope = "goal"
    if type(plan) ~= "table" then return out end
    local by = {}
    for i, st in ipairs(plan.steps or {}) do
      for _, m in ipairs(st.mats or {}) do
        local n = (Num(m.n) or 0) * (Num(st.crafts) or 0)
        if n > 0 then
          by[m.id] = by[m.id] or {}
          by[m.id][#by[m.id] + 1] = { i = i, name = st.name, need = n }
        end
      end
    end
    for _, r in ipairs(out.rows) do
      r.byStep = by[r.id]
      r.first = by[r.id] and by[r.id][1].i or math.huge
    end
    table.sort(out.rows, function(a, b)
      if (a.short > 0) ~= (b.short > 0) then return a.short > 0 end
      if a.first ~= b.first then return a.first < b.first end
      if a.need ~= b.need then return a.need > b.need end
      return a.id < b.id
    end)
    out.ready = out.shortN == 0 and #out.rows > 0
    return out
  end
  local idx = scope == "next" and 2 or 1
  local out = { rows = {}, unused = {}, shortN = 0, enoughN = 0, bankSeenAt = S.BankSeenAt(), scope = scope, idx = idx }
  if type(plan) ~= "table" or plan.done then out.none = true return out end
  if not views then views = ns.Planner and ns.Planner.Steps(plan) or {} end
  local v = views[idx]
  if not v then out.none = true return out end
  out.step, out.view = v.step, v
  for _, m in ipairs(v.mats or {}) do
    local c = S.Count(m.id)
    local row = { id = m.id, name = m.name, per = m.n, need = m.need, bags = m.bags, bank = m.bank, have = m.bags + m.bank,
      own = c.have, alts = c.alts, short = m.short, status = m.short > 0 and "short" or "enough" }
    if row.short > 0 then out.shortN = out.shortN + 1 else out.enoughN = out.enoughN + 1 end
    out.rows[#out.rows + 1] = row
  end
  table.sort(out.rows, function(a, b)
    if (a.short > 0) ~= (b.short > 0) then return a.short > 0 end
    if a.need ~= b.need then return a.need > b.need end
    return a.id < b.id
  end)
  out.ready = out.shortN == 0 and #out.rows > 0
  out.bagsReady = out.ready and (v.canBags or 0) >= (v.need or 0)
  return out
end

-- 표시 맞추기 ------------------------------------------------------------------

local function Tagged()
  local rec = ns.Char()
  if type(rec.tagged) ~= "table" then rec.tagged = {} end
  return rec.tagged
end

-- 목표가 있는 모든 전문기술의 계획 재료를 모아 코어 Items에 표시합니다.
--   → 표시한 아이템 수, 지운 수 (코어 Items가 없으면 nil)
function S.SyncTags()
  local I = ns.Service("Items")
  if not (I and type(I.Tag) == "function" and type(I.Untag) == "function") then return nil end
  local need, why = {}, {}
  local rec = ns.Char()
  for key, g in pairs(type(rec.goals) == "table" and rec.goals or {}) do
    local okB, plan = pcall(P.Build, key, g.target, g.mode)
    if okB and type(plan) == "table" and not plan.done then
      local prof = rec.profs[key]
      local label = string.format("제작 비서: %s 목표 %d", type(prof) == "table" and prof.name or tostring(key), g.target)
      for _, m in ipairs(plan.mats) do
        need[m.id] = (need[m.id] or 0) + m.n
        why[m.id] = why[m.id] and (why[m.id] .. ", " .. label) or label
      end
    end
  end
  local tagged = Tagged()
  local nTag, nUntag = 0, 0
  for id, n in pairs(need) do
    local old = tagged[id]
    if not (type(old) == "table" and old.qty == n and old.reason == why[id]) then
      local ok, done = pcall(I.Tag, id, S.OWNER, why[id], n)
      if ok and done then
        tagged[id] = { qty = n, reason = why[id] }
        nTag = nTag + 1
      end
    end
  end
  for id in pairs(tagged) do
    if need[id] == nil then
      -- 다른 캐릭터가 같은 이름으로 다시 표시했으면 건드리지 않음
      local mine = true
      if type(I.Tags) == "function" then
        local okT, list = pcall(I.Tags, id)
        if okT and type(list) == "table" then
          for _, e in ipairs(list) do
            if e.owner == S.OWNER and e.char and e.char ~= ns.MyKey() then mine = false end
          end
        end
      end
      if mine then pcall(I.Untag, id, S.OWNER) end
      tagged[id] = nil
      nUntag = nUntag + 1
    end
  end
  return nTag, nUntag
end

local pending = false
function S.SyncSoon()
  if pending or not ns.enabled then return end
  pending = true
  local After = C_Timer and C_Timer.After
  local function run()
    pending = false
    if ns.enabled then Safe("재료 표시", S.SyncTags) end
  end
  if type(After) == "function" then After(S.DELAY, run) else run() end
end

-- 계획·숙련도·레시피가 바뀌면 표시를 맞춥니다.
ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what)
  if what == "plan" or what == "profs" or what == "recipes" or what == "trainers" then S.SyncSoon() end
end

-- 가방·은행이 바뀌면 화면만 갱신(필요 수는 그대로라 표시는 안 바꿈)
local function OnCharChanged(field)
  if not ns.enabled then return end
  if field == "bags" or field == "bank" then ns.Changed("stock") end
end
ns.onEnable[#ns.onEnable + 1] = function()
  local AC = ns.AC
  if AC.Subscribe then AC.Subscribe("CHARACTER_CHANGED", OnCharChanged) end
  S.SyncSoon()
end
ns.onDisable[#ns.onDisable + 1] = function()
  local AC = ns.AC
  if AC.Unsubscribe then AC.Unsubscribe("CHARACTER_CHANGED", OnCharChanged) end
end
