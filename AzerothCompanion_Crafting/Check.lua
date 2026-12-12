-- 목표 체크리스트 (9단계)
--   목표가 있는 전문기술마다 할 일 목록을 만들고, 자동 체크(가방·숙련도·레시피가 바뀌면)와 손 체크를 같이 저장합니다.
--   · 배우기: 계획에 "먼저 배울 레시피"로 한 번이라도 나온 것(learn에 기억). 그 레시피를 배우면 자동 완료.
--   · 다음 단계: 목표가 최대 숙련도를 넘으면 "숙련 ○○ 배우기"(rank에 기억). 최대 숙련도가 오르면 자동 완료.
--   · 재료: 지금 계획의 재료 합계. 가방+은행이 필요 수 이상이면 자동 완료.
--   · 목표: 숙련도가 목표에 닿으면 자동 완료.
--   손 체크(manual)는 자동과 상관없이 완료로 봅니다. 목표 숫자를 바꾸면 체크리스트를 새로 시작하고, 목표를 지우면 지웁니다.
--   저장: chars[키].checks[전문기술 키] = { target, learn = { [레시피] = true }, rank = { name, max }, manual = { [항목] = true },
--         done = { [항목] = { text, at } } }
local _, ns = ...
if not ns.AC then return end
local Num, Safe = ns.Num, ns.Safe

local C = {}
ns.Check = C
C.DELAY = 1 -- 바뀐 뒤 다시 계산까지(초, 묶음)

local function Store()
  local rec = ns.Char()
  if type(rec.checks) ~= "table" then rec.checks = {} end
  return rec.checks
end

-- 이 전문기술의 체크 기록 (목표가 없으면 nil). 목표 숫자가 바뀌면 새로 시작
local function Rec(key, g)
  local all = Store()
  if not g then return nil end
  local r = all[key]
  if type(r) ~= "table" or r.target ~= g.target then
    r = { target = g.target, learn = {}, manual = {}, done = {} }
    all[key] = r
  end
  for _, f in ipairs({ "learn", "manual", "done" }) do
    if type(r[f]) ~= "table" then r[f] = {} end
  end
  return r
end

local function Learned(key, id)
  local rr = ns.Char().recipes
  local e = type(rr) == "table" and rr[key]
  return type(e) == "table" and type(e.learned) == "table" and e.learned[id] == true
end

local function RecipeName(id)
  local r = ns.db and ns.db.recipes and ns.db.recipes[id]
  return type(r) == "table" and r.name or ("레시피 #" .. tostring(id))
end

-- 항목 목록: { { id, kind = "learn"|"rank"|"mat"|"goal", text, right, auto, manual, done, at } }, 완료 수, 전체 수
--   목표가 없으면 nil, 이유
function C.List(key)
  local P = ns.Plan
  local g = P and P.GetGoal(key)
  if not g then return nil, "목표 숙련도를 먼저 정해 주세요." end
  local r = Rec(key, g)
  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and Num(prof.rank) or 0
  local max = type(prof) == "table" and Num(prof.max) or 0
  local plan = P.Build(key, g.target, g.mode)
  local items = {}
  local function Add(e)
    e.manual = r.manual[e.id] == true
    e.done = e.auto or e.manual
    local d = r.done[e.id]
    e.at = type(d) == "table" and d.at or nil
    items[#items + 1] = e
  end
  -- 배우기: 계획에 나온 안 배운 레시피를 기억(배우면 계획에서 빠져도 체크리스트에는 남음)
  for _, st in ipairs(plan and plan.learnFirst or {}) do r.learn[st.id] = true end
  local learnIDs = {}
  for id in pairs(r.learn) do learnIDs[#learnIDs + 1] = id end
  table.sort(learnIDs)
  local TR = ns.Trainer
  for _, id in ipairs(learnIDs) do
    local ok = Learned(key, id)
    local t = TR and TR.ForRecipe(id)[1]
    Add({ id = "learn:" .. id, kind = "learn", text = "배우기: " .. RecipeName(id), auto = ok,
      right = ok and "배움" or (t and ("상급자 " .. (t.trainer.name or "?")) or "습득처 미확인") })
  end
  -- 다음 숙련도 단계(최대 숙련도를 넘는 목표)
  if plan and plan.needTrainer and plan.nextRank and type(r.rank) ~= "table" then
    r.rank = { name = plan.nextRank.name, max = max }
  end
  if type(r.rank) == "table" then
    local ok = max > (Num(r.rank.max) or 0) or max >= g.target
    Add({ id = "rank", kind = "rank", text = "다음 단계 배우기: " .. tostring(r.rank.name), auto = ok,
      right = "최대 숙련도 " .. max })
  end
  -- 재료
  for _, m in ipairs(plan and plan.mats or {}) do
    local have = ns.Stock and ns.Stock.Count(m.id).have or (m.have or 0)
    local name = m.name or (ns.db and ns.db.items[m.id]) or ("아이템 #" .. tostring(m.id))
    Add({ id = "mat:" .. m.id, kind = "mat", itemID = m.id, text = string.format("재료: %s %d개", name, m.n),
      auto = have >= m.n, right = string.format("가진 %d / %d", have, m.n) })
  end
  -- 목표
  Add({ id = "goal", kind = "goal", text = "목표 숙련도 " .. g.target .. " 달성", auto = rank >= g.target,
    right = string.format("숙련도 %d / %d", rank, g.target) })
  local n = 0
  for _, e in ipairs(items) do if e.done then n = n + 1 end end
  return items, n, #items
end

-- 손 체크 켜고 끄기
function C.Toggle(key, id)
  local g = ns.Plan and ns.Plan.GetGoal(key)
  local r = Rec(key, g)
  if not r or type(id) ~= "string" then return false end
  if r.manual[id] then r.manual[id] = nil else r.manual[id] = true end
  C.Update(key, true)
  ns.Changed("check")
  return true
end

-- 다시 계산해서 완료 기록 맞추기. 자동으로 새로 끝난 항목은 채팅에 알림(quiet면 알리지 않음)
function C.Update(key, quiet)
  local items, nDone, nAll = C.List(key)
  local r = Store()[key]
  if not items or type(r) ~= "table" then return {} end
  local news, present, changed = {}, {}, false
  for _, e in ipairs(items) do present[e.id] = true end
  for id in pairs(r.done) do
    if not present[id] then r.done[id], changed = nil, true end -- 계획이 바뀌어 빠진 재료 등
  end
  for _, e in ipairs(items) do
    if e.done and not r.done[e.id] then
      r.done[e.id], changed = { text = e.text, at = time() }, true
      if e.auto and not e.manual then news[#news + 1] = e.text end
    elseif not e.done and r.done[e.id] then
      r.done[e.id], changed = nil, true
    end
  end
  -- 10단계: 완료 상태가 바뀌면 코어로 알림(다른 모듈·애드온용)
  if changed and type(ns.AC.Publish) == "function" then pcall(ns.AC.Publish, "CRAFT_CHECK_CHANGED", key, nDone, nAll) end
  if not quiet then
    for _, t in ipairs(news) do ns.Print("체크 완료: " .. t) end
  end
  return news
end

-- 목표가 있는 전문기술 모두. 목표가 없어진 전문기술의 체크 기록은 지움
function C.UpdateAll(quiet)
  local all = Store()
  for key in pairs(all) do
    if not (ns.Plan and ns.Plan.GetGoal(key)) then all[key] = nil end
  end
  local goals = ns.Char().goals
  for key in pairs(type(goals) == "table" and goals or {}) do C.Update(key, quiet) end
end

local pending = false
function C.UpdateSoon()
  if pending or not ns.enabled then return end
  pending = true
  local After = C_Timer and C_Timer.After
  local function run()
    pending = false
    if ns.enabled then
      Safe("체크리스트", C.UpdateAll)
      ns.Changed("check")
    end
  end
  if type(After) == "function" then After(C.DELAY, run) else run() end
end

-- 계획·숙련도·레시피·상급자·가방이 바뀌면 다시 계산
ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what)
  if what == "plan" or what == "profs" or what == "recipes" or what == "trainers" or what == "stock" then C.UpdateSoon() end
end
ns.onEnable[#ns.onEnable + 1] = function()
  Safe("체크리스트", C.UpdateAll, true) -- 접속 때는 알리지 않고 맞추기만
end
