-- 코어 서비스 "Crafting" (10단계): 다른 애드온·모듈이 제작 비서 정보를 읽는 읽기 전용 함수
--   찾는 법: local CR = AzerothCompanion and AzerothCompanion.Get("Crafting")  → CR.version (지금 1)
--   모든 함수는 복사본을 돌려주므로 받은 쪽이 고쳐도 제작 비서는 그대로입니다. 꺼져 있거나 자료가 없으면 nil 또는 빈 표.
--   알림(코어 Subscribe): CRAFT_PLAN_CHANGED(전문기술 키) · CRAFT_CHECK_CHANGED(전문기술 키, 완료 수, 전체 수)
--   (0.15.0) Recipe(레시피 번호): 안 배운 레시피 획득 정보 · /비서 상태에 목표 한 줄(코어 0.1.1 이상의 AddStatus)
local _, ns = ...
if not ns.AC then return end
local Copy, Num, Safe = ns.Copy, ns.Num, ns.Safe

local API = { version = 1 }
ns.API = API

local function Ready() return ns.enabled and ns.db ~= nil end

local function Call(name, fn, ...)
  if not Ready() then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then
    Safe("공개 함수 " .. name, error, a)
    return nil
  end
  return a, b, c
end

function API.Enabled() return Ready() end

-- 목표 목록: { { key, name, rank, max, target, mode, start, left, pct, done } } (이 캐릭터)
function API.Goals()
  return Call("Goals", function()
    local out = {}
    local goals = ns.Char().goals
    for key, g in pairs(type(goals) == "table" and goals or {}) do
      local pr = ns.Plan.Progress(key)
      local prof = ns.Char().profs[key]
      if type(g) == "table" and pr then
        out[#out + 1] = { key = key, name = type(prof) == "table" and prof.name or tostring(key),
          rank = pr.rank, max = type(prof) == "table" and Num(prof.max) or nil, target = g.target, mode = g.mode,
          start = pr.start, left = pr.left, pct = pr.pct, done = pr.done }
      end
    end
    table.sort(out, function(a, b) return tostring(a.key) < tostring(b.key) end)
    return out
  end) or {}
end

-- 계획: { steps = { { id, name, learned, learnKnown, from, to, crafts, color } }, mats = { { id, name, n } }, crafts, needTrainer }
function API.Plan(key)
  return Call("Plan", function()
    local plan = ns.Plan.ForGoal(key)
    if not plan then return nil end
    local out = { steps = {}, mats = {}, crafts = plan.crafts, needTrainer = plan.needTrainer, done = plan.done }
    for i, s in ipairs(plan.steps or {}) do
      out.steps[i] = { id = s.id, name = s.name, learned = s.learned, learnKnown = s.learnKnown, learnSrc = s.learnSrc, learnBorrowed = s.learnBorrowed, from = s.from, to = s.to,
        crafts = s.crafts, color = s.color }
    end
    for i, m in ipairs(plan.mats or {}) do out.mats[i] = { id = m.id, name = m.name, n = m.n } end
    return out
  end)
end

-- 목표에 쓰이는 모든 재료: { [아이템 번호] = { need, have, short, profs = { 전문기술 키, ... } } } (가방+은행 기준)
function API.Needs()
  return Call("Needs", function()
    local out = {}
    local goals = ns.Char().goals
    for key in pairs(type(goals) == "table" and goals or {}) do
      local plan = ns.Plan.ForGoal(key)
      if plan and not plan.done then
        for _, r in ipairs(ns.Stock.Compare(plan).rows) do
          local e = out[r.id]
          if not e then
            e = { need = 0, have = r.have, short = 0, profs = {} }
            out[r.id] = e
          end
          e.need = e.need + r.need
          e.profs[#e.profs + 1] = key
          e.short = math.max(0, e.need - e.have)
        end
      end
    end
    return out
  end) or {}
end

-- 동선(8단계): { stops = { { map, x(0~1), y, npc, name, place, title, mats, learn, travel } }, unknown, cost }
function API.Trip(key)
  return Call("Trip", function()
    local trip = ns.Trip.Build(key)
    if not trip then return nil end
    local out = { stops = {}, unknown = Copy(trip.unknown), cost = trip.cost }
    for i, t in ipairs(trip.stops) do
      out.stops[i] = { map = t.map, x = t.x, y = t.y, npc = t.npc, name = t.name, place = t.place, title = t.title,
        mats = Copy(t.mats), learn = Copy(t.learn), travel = t.travel }
    end
    return out
  end)
end

-- 체크리스트(9단계): 항목 목록 { { id, kind, text, right, auto, manual, done } }, 완료 수, 전체 수
function API.Checklist(key)
  return Call("Checklist", function()
    local items, done, total = ns.Check.List(key)
    if not items then return nil end
    local out = {}
    for i, e in ipairs(items) do
      out[i] = { id = e.id, kind = e.kind, itemID = e.itemID, text = e.text, right = e.right, auto = e.auto,
        manual = e.manual, done = e.done }
    end
    return out, done, total
  end)
end

-- 재료 획득처(6단계): Sources.For 복사본
function API.Sources(itemID)
  return Call("Sources", function() return Copy(ns.Sources.For(itemID)) end) or {}
end

-- 레시피 획득 정보(고도화 7단계): { id, name, prof, learned, state, grade, badge, text, sources, more, note, bad }
--   state = confirmed/external/partial/research/trainerGuess/unverified/none, grade = "A"(직접 봄)/"B"(빌드 자료)/nil
--   sources = 앞 5곳 { kind, grade, name, npc, zone, uiMap, x(0~100), y, enemy, cost }, more = 나머지 수
--   note·bad = 이 컴퓨터에 남긴 메모와 [정보 틀림] 표시. 모르는 레시피면 nil
API.RECIPE_SOURCES = 5
function API.Recipe(recipeID)
  return Call("Recipe", function()
    local id = Num(recipeID)
    local r = id and ns.db.recipes and ns.db.recipes[id]
    if type(r) ~= "table" then return nil end
    local k = ns.Know.For(id)
    local rec = ns.Char().recipes and ns.Char().recipes[r.prof]
    local learned = type(rec) == "table" and type(rec.learned) == "table" and rec.learned[id] == true or false
    local text = ns.Know.Text(id, false)
    local badge = type(ns.StateBadge) == "function" and ns.StateBadge(k.state, id) or nil
    local out = { id = id, name = r.name, prof = r.prof, learned = learned, state = k.state, grade = k.grade,
      badge = badge, text = text, sources = {}, more = math.max(0, #k.sources - API.RECIPE_SOURCES) }
    for i = 1, math.min(#k.sources, API.RECIPE_SOURCES) do
      local s = k.sources[i]
      out.sources[i] = { kind = s.kind, grade = s.grade, name = s.name, npc = s.npc, zone = s.zone, uiMap = s.uiMap,
        x = s.x, y = s.y, enemy = s.enemy, cost = s.cost, via = s.via }
    end
    local note = ns.Know.Note(id)
    if note then out.note, out.bad = note.text, note.bad end
    return out
  end)
end

-- (0.17.0) 결과물로 레시피 찾기 ---------------------------------------------------------
-- 자료: 게임에서 본 레시피 기록 db.recipes(신뢰도 A) + 공개 빌드 자료 Data/CraftData.lua(LibProfessionDB MIT 등, 신뢰도 B)
--   CraftItems()       → { [결과물 번호] = 레시피 수 } (BiS 후보 목록용)
--   ForItem(결과물)    → { { id, name, prof(skillLine), profName, learned, learn(배우는 숙련, 모르면 nil),
--                          reagents = { {id, n} } 또는 nil(자료에 없음), teach(도안 아이템), grade = "A"|"B",
--                          sources = { trainers = { {npc, name, cost, skill} }, auto, vendors = { {npc, name, cost, limited} },
--                                      drops = { {npc, name, chance} }, others = { 이름 }, quests = { {id, name} } } 또는 nil(자료에 없음) } }
local PROF_NAME = { [164] = "대장기술", [165] = "가죽세공", [171] = "연금술", [182] = "약초채집", [185] = "요리", [186] = "채광",
  [197] = "재봉술", [202] = "기계공학", [333] = "마법부여", [356] = "낚시", [393] = "무두질", [129] = "응급치료", [755] = "보석세공",
  [40] = "독" }
API.PROF_NAME = PROF_NAME

local outIndex, outIndexRecipes = nil, nil -- [결과물] = { 레시피 번호 }, 만들 때의 db.recipes
local function ForgetIndex(what) if what == "recipes" then outIndex = nil end end
ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = ForgetIndex

local function OutIndex()
  local rec = ns.db and ns.db.recipes
  if outIndex and outIndexRecipes == rec then return outIndex end
  local idx, seen = {}, {}
  local function add(out, id)
    if not (out and id) then return end
    local k = out .. ":" .. id
    if seen[k] then return end
    seen[k] = true
    local l = idx[out]
    if not l then l = {}; idx[out] = l end
    l[#l + 1] = id
  end
  for id, r in pairs(type(rec) == "table" and rec or {}) do
    if type(r) == "table" then add(Num(r.out), Num(id)) end
  end
  local CD = ns.CraftData
  for id, r in pairs(CD and CD.recipes or {}) do add(r[4], id) end
  for _, l in pairs(idx) do table.sort(l) end
  outIndex, outIndexRecipes = idx, rec
  return idx
end

-- (0.35.0) 하위 재료 계산(SubMats.lua)용: 결과물 → 레시피 번호 목록
function ns.OutRecipes(item) return OutIndex()[item] end

local function NpcName(id)
  local R, CD = ns.RecipeSourceData, ns.CraftData
  local t = (R and R.npc and R.npc[id]) or (R and R.trainer and R.trainer[id]) or (CD and CD.npc and CD.npc[id])
  return type(t) == "table" and t[1] or nil
end
local function QuestName(id)
  local R, CD = ns.RecipeSourceData, ns.CraftData
  local t = R and R.quest and R.quest[id]
  if type(t) == "table" then return t[1] end
  return CD and CD.quest and CD.quest[id] or nil
end

local function ProfName(key)
  local prof = ns.Char().profs and ns.Char().profs[key]
  return (type(prof) == "table" and prof.name) or PROF_NAME[key] or tostring(key)
end

local function Learned(prof, id)
  local rec = ns.Char().recipes and ns.Char().recipes[prof]
  return type(rec) == "table" and type(rec.learned) == "table" and rec.learned[id] == true or false
end

-- 빌드 자료의 획득처 요약(없으면 nil = 자료에 없음)
local function Sources(id)
  local CD = ns.CraftData
  local s = CD and CD.sources and CD.sources[id]
  if type(s) ~= "table" then return nil end
  local out = { trainers = {}, vendors = {}, drops = {}, others = {}, quests = {}, auto = s.a == true or nil }
  for _, t in ipairs(s.t or {}) do out.trainers[#out.trainers + 1] = { npc = t[1], name = NpcName(t[1]), cost = t[2], skill = t[3] } end
  for _, v in ipairs(s.v or {}) do out.vendors[#out.vendors + 1] = { npc = v[1], name = NpcName(v[1]), cost = v[2], limited = v[3] } end
  for _, d in ipairs(s.d or {}) do out.drops[#out.drops + 1] = { npc = d[1], name = NpcName(d[1]), chance = d[2] } end
  for _, o in ipairs(s.o or {}) do out.others[#out.others + 1] = o end
  for _, q in ipairs(s.q or {}) do out.quests[#out.quests + 1] = { id = q, name = QuestName(q) } end
  return out
end

function API.CraftItems()
  return Call("CraftItems", function()
    local out = {}
    for item, l in pairs(OutIndex()) do out[item] = #l end
    return out
  end) or {}
end

function API.ForItem(itemID)
  return Call("ForItem", function()
    local item = Num(tonumber(itemID))
    local ids = item and OutIndex()[item]
    local out = {}
    for _, id in ipairs(ids or {}) do
      local seen = ns.db.recipes and ns.db.recipes[id]
      local cd = ns.CraftData and ns.CraftData.recipes and ns.CraftData.recipes[id]
      local prof = (type(seen) == "table" and seen.prof) or (cd and cd[1])
      local e = { id = id, prof = prof, profName = ProfName(prof), learned = Learned(prof, id),
        grade = type(seen) == "table" and "A" or "B", teach = cd and cd[6] or nil, learn = cd and cd[2] or nil,
        name = type(seen) == "table" and seen.name or nil, sources = Sources(id) }
      if type(seen) == "table" and type(seen.reagents) == "table" and #seen.reagents > 0 then
        e.reagents = {}
        for i, r in ipairs(seen.reagents) do e.reagents[i] = { id = r[1], n = r[2] } end
      elseif cd and type(cd[3]) == "table" then
        e.reagents = {}
        for i = 1, #cd[3], 2 do e.reagents[#e.reagents + 1] = { id = cd[3][i], n = cd[3][i + 1] } end
      end
      out[#out + 1] = e
    end
    return Copy(out)
  end) or {}
end

-- /비서 상태 줄: 목표마다 "제작: 가죽세공 252/300 · 목표 300 · 부족 재료 3종"
function API.StatusLines()
  return Call("StatusLines", function()
    local lines = {}
    for _, g in ipairs(API.Goals()) do
      local line = string.format("제작: %s %d/%s · 목표 %d", g.name, g.rank or 0, tostring(g.max or "?"), g.target)
      if g.done then
        line = line .. " · 목표 달성"
      else
        local plan = ns.Plan.ForGoal(g.key)
        local cmp = plan and not plan.done and ns.Stock.Compare(plan)
        if cmp and cmp.shortN > 0 then
          line = line .. " · 부족 재료 " .. cmp.shortN .. "종"
        elseif cmp then
          line = line .. " · 재료 충분"
        end
      end
      lines[#lines + 1] = line
    end
    if #lines == 0 then lines[1] = "제작: 목표 없음 (/제작 에서 정합니다)" end
    return lines
  end)
end

if type(ns.AC.Provide) == "function" then ns.AC.Provide("Crafting", API) end
-- 코어 0.1.1 이상에만 있음. 예전 코어면 /비서 줄만 빠지고 나머지는 그대로
if type(ns.AC.AddStatus) == "function" then ns.AC.AddStatus("Crafting", API.StatusLines, 60) end
