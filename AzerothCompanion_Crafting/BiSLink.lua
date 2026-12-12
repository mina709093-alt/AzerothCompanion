-- (0.31.0) BiS 연결: 전리품 도우미(LootAssist) BiS 목록과 상황 비서(Advisor) [칸별 목표]·[지금 할 일]이 읽는 함수
--   코어 서비스 "Crafting"(Service.lua의 API 표, version 1 그대로)에 함수만 더합니다. 예전 함수의 모양은 바꾸지 않습니다.
--   API.BISLINK = 1 이 있으면 아래 함수가 있습니다.
--     ProfState(skillLine)      → { key, name, rank, max, has } (이 캐릭터가 그 전문기술을 가졌는지)
--                                  전문기술 기록이 하나도 없으면 nil(= 모름. 부르는 쪽은 "없다"로 판단하지 않음)
--     RecipeBrief(레시피)        → { id, name, prof, profName, key, has, rank, max, learnAt, need, learned, teach, source,
--                                    reagents = { { id, n, name, have, short } } 또는 nil(자료에 없음), short(부족 종류 수),
--                                    cost(부족분 copper) · costText(Auctionator 있을 때만), makeable, makeN } 또는 nil
--     ItemCraft(결과물)          → 그 아이템을 만드는 레시피 중 대표 하나의 RecipeBrief + recipes(레시피 수) 또는 nil
--                                  대표: 배운 것 > 내 전문기술 > 배우는 숙련이 낮은 것 > 번호
--     WantItem(결과물)           → true, 넣은 수 / false, 이유 : 안 배운 레시피 + 재료(한 번 만들 만큼)를 [구할 것]에 넣음
--     OpenRecipe(결과물)         → true / false : 제작 화면에서 그 레시피(없으면 그 전문기술 추천)를 엶
--   추측하지 않음: 모르는 값(숙련·가격·재료)은 nil로 두고, 화면은 "자료에 없음"으로 씁니다.
local _, ns = ...
if not ns.AC then return end
local API = ns.API
if type(API) ~= "table" then return end
local Num, Copy = ns.Num, ns.Copy

API.BISLINK = 1

local PROF_NAME = API.PROF_NAME or {}

local function Char() return ns.Char() end

-- 이 캐릭터의 전문기술 기록에서 skillLine 찾기 → 키, 기록, 기록이 하나라도 있는지
local function FindProf(skillLine)
  local profs = Char().profs
  local any = false
  for k, e in pairs(type(profs) == "table" and profs or {}) do
    if type(e) == "table" and not e.gone then
      any = true
      if k == skillLine or e.skillLine == skillLine or e.windowID == skillLine
        or (e.name ~= nil and PROF_NAME[skillLine] ~= nil and e.name == PROF_NAME[skillLine]) then
        return k, e, true
      end
    end
  end
  return nil, nil, any
end

local function ProfState(skillLine)
  skillLine = Num(skillLine)
  if not skillLine then return nil end
  local key, e, any = FindProf(skillLine)
  if not any then return nil end
  if not key then return { key = skillLine, name = PROF_NAME[skillLine], has = false } end
  return { key = key, name = e.name or PROF_NAME[skillLine], rank = Num(e.rank), max = Num(e.max), has = true }
end

function API.ProfState(skillLine)
  if not (ns.enabled and ns.db) then return nil end
  local ok, r = pcall(ProfState, skillLine)
  return ok and r or nil
end

local function Learned(key, id)
  local rr = Char().recipes
  local s = type(rr) == "table" and rr[key]
  return type(s) == "table" and type(s.learned) == "table" and s.learned[id] == true or false
end

local function ItemName(id)
  local db = ns.db
  local n = db and db.items and db.items[id]
  if n then return n end
  if ns.Recipes and ns.Recipes.ItemName then
    local ok, v = pcall(ns.Recipes.ItemName, id)
    if ok and type(v) == "string" then return v end
  end
  return nil
end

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

local function Money(c)
  if ns.Trainer and ns.Trainer.Money then return ns.Trainer.Money(c) end
  return tostring(c)
end

-- 빌드 자료(CraftData)만 있는 레시피의 배우는 곳 한 줄. 모르면 nil
local function DataSource(id, teach)
  local s = ns.CraftData and ns.CraftData.sources and ns.CraftData.sources[id]
  if type(s) ~= "table" then
    return teach and "제작법 아이템 · 획득처 자료 없음" or nil
  end
  if s.a == true then return "전문기술을 배우면 자동" end
  if type(s.t) == "table" and s.t[1] then
    local cost, skill
    for _, t in ipairs(s.t) do
      if type(t) == "table" then
        if Num(t[2]) and (not cost or t[2] < cost) then cost = t[2] end
        skill = skill or Num(t[3])
      end
    end
    local line = ("상급자 %d곳"):format(#s.t)
    if skill then line = line .. " · 숙련도 " .. skill end
    if cost then line = line .. " · " .. Money(cost) end
    return line
  end
  if type(s.v) == "table" and type(s.v[1]) == "table" then
    local v = s.v[1]
    local line = "제작법 판매 · " .. (NpcName(v[1]) or ("NPC " .. tostring(v[1])))
    if Num(v[2]) then line = line .. " · " .. Money(v[2]) end
    if #s.v > 1 then line = line .. (" 외 %d곳"):format(#s.v - 1) end
    return line
  end
  if type(s.q) == "table" and s.q[1] then
    return "퀘스트 · " .. (QuestName(s.q[1]) or ("퀘스트 " .. tostring(s.q[1])))
  end
  if type(s.d) == "table" and s.d[1] then
    local best
    for _, d in ipairs(s.d) do
      if type(d) == "table" and (not best or (Num(d[2]) or 0) > (Num(best[2]) or 0)) then best = d end
    end
    if best then
      local line = "제작법 드랍 · " .. (NpcName(best[1]) or ("몹 " .. tostring(best[1])))
      if Num(best[2]) then line = line .. string.format(best[2] % 1 == 0 and " %d%%" or " %.1f%%", best[2]) end
      if #s.d > 1 then line = line .. (" 외 %d곳"):format(#s.d - 1) end
      return line
    end
  end
  if type(s.o) == "table" and type(s.o[1]) == "string" then return s.o[1] end
  return teach and "제작법 아이템 · 획득처 자료 없음" or nil
end

-- 배우는 곳 한 줄(게임에서 본 레시피면 제작 비서 상세와 같은 글)
local function SourceLine(id, key, teach)
  local seen = ns.db and ns.db.recipes and ns.db.recipes[id]
  if type(seen) == "table" and ns.Trainer and ns.Trainer.SourceText then
    local ok, s = pcall(ns.Trainer.SourceText, id, key, true)
    if ok and type(s) == "string" and s ~= "" then return s end
  end
  return DataSource(id, teach)
end

local function Brief(id)
  id = Num(id)
  if not id then return nil end
  local seen = ns.db and ns.db.recipes and ns.db.recipes[id]
  if type(seen) ~= "table" then seen = nil end
  local cd = ns.CraftData and ns.CraftData.recipes and ns.CraftData.recipes[id]
  if not seen and not cd then return nil end
  local prof = (seen and seen.prof) or (cd and cd[1])
  local st = ProfState(prof)
  local key = (st and st.key) or prof
  local b = { id = id, prof = prof, key = key, name = seen and seen.name or nil,
    profName = (st and st.name) or PROF_NAME[prof] or tostring(prof),
    has = st and st.has, rank = st and st.rank, max = st and st.max,
    learnAt = (cd and Num(cd[2])) or (ns.Trainer and ns.Trainer.LearnAt and ns.Trainer.LearnAt(id)) or nil,
    teach = cd and cd[6] or nil }
  if b.teach == false then b.teach = nil end
  b.learned = Learned(key, id)
  if b.has and b.learnAt and b.rank then b.need = math.max(0, b.learnAt - b.rank) end
  if not b.learned then b.source = SourceLine(id, key, b.teach) end
  -- 재료(게임에서 본 것 먼저, 없으면 빌드 자료)
  local raw
  if seen and type(seen.reagents) == "table" and #seen.reagents > 0 then
    raw = {}
    for i, r in ipairs(seen.reagents) do raw[i] = { r[1], r[2] } end
  elseif cd and type(cd[3]) == "table" then
    raw = {}
    for i = 1, #cd[3], 2 do raw[#raw + 1] = { cd[3][i], cd[3][i + 1] } end
  end
  if raw then
    b.reagents, b.short = {}, 0
    local makeN
    for _, r in ipairs(raw) do
      local rid, n = Num(r[1]), Num(r[2]) or 1
      if rid then
        local c = ns.Stock and ns.Stock.Count(rid) or { have = 0 }
        local have = Num(c.have) or 0
        local row = { id = rid, n = n, name = ItemName(rid), have = have, short = math.max(0, n - have) }
        if row.short > 0 then b.short = b.short + 1 end
        local k = n > 0 and math.floor(have / n) or 0
        if not makeN or k < makeN then makeN = k end
        b.reagents[#b.reagents + 1] = row
      end
    end
    b.makeN = makeN or 0
    if ns.Price and ns.Price.Cost then
      local ok, c = pcall(ns.Price.Cost, b.reagents)
      if ok and type(c) == "table" and c.known > 0 then b.cost = c.total end
      local okT, t = pcall(ns.Price.CostText, b.reagents)
      if okT and type(t) == "string" then b.costText = t end
    end
  end
  b.makeable = (b.has == true and b.learned and b.reagents ~= nil and b.short == 0 and (b.makeN or 0) > 0) or false
  return b
end
ns.BiSBrief = Brief -- 시험용

function API.RecipeBrief(recipeID)
  if not (ns.enabled and ns.db) then return nil end
  local ok, b = pcall(Brief, recipeID)
  if not ok then ns.Safe("BiS 레시피 요약", error, b) return nil end
  return b and Copy(b) or nil
end

-- 결과물 → 대표 레시피
local function Best(itemID)
  local list = API.ForItem(itemID)
  if type(list) ~= "table" or #list == 0 then return nil end
  local best, bb
  for _, e in ipairs(list) do
    local b = Brief(e.id)
    if b then
      local better = not best
      if best then
        if b.learned ~= bb.learned then better = b.learned
        elseif (b.has == true) ~= (bb.has == true) then better = b.has == true
        elseif (b.learnAt or 9999) ~= (bb.learnAt or 9999) then better = (b.learnAt or 9999) < (bb.learnAt or 9999)
        else better = b.id < bb.id end
      end
      if better then best, bb = e, b end
    end
  end
  if bb then bb.recipes = #list end
  return bb
end

function API.ItemCraft(itemID)
  if not (ns.enabled and ns.db) then return nil end
  local ok, b = pcall(Best, Num(tonumber(itemID)))
  if not ok then ns.Safe("BiS 제작 요약", error, b) return nil end
  return b and Copy(b) or nil
end

-- [구할 것에 넣기]: 안 배운 레시피 + 재료 한 번 만들 만큼(이미 있으면 큰 쪽)
function API.WantItem(itemID)
  if not (ns.enabled and ns.db and ns.Want) then return false, "제작 비서가 꺼져 있습니다" end
  local ok, b = pcall(Best, Num(tonumber(itemID)))
  if not ok or not b then return false, "만드는 레시피 자료가 없습니다" end
  if b.has ~= true then
    return false, ("%s 전문기술이 없어서 구할 것에 넣지 않았습니다"):format(b.profName or "그")
  end
  local n = 0
  if not b.learned then
    local okA = ns.Want.Add(b.key, "recipe", b.id)
    if okA then n = n + 1 end
  end
  for _, r in ipairs(b.reagents or {}) do
    local cur = 0
    local l = Char().want and Char().want[b.key]
    for _, e in ipairs(type(l) == "table" and l or {}) do
      if type(e) == "table" and e.kind == "item" and e.id == r.id then cur = Num(e.n) or 0 end
    end
    local okA = ns.Want.Add(b.key, "item", r.id, math.max(cur, r.n))
    if okA then n = n + 1 end
  end
  return true, n
end

-- [제작에서 보기]: 게임에서 본 레시피면 [레시피]에서 그 줄, 아니면 그 전문기술 [추천]
function API.OpenRecipe(itemID)
  if not (ns.enabled and ns.db and ns.UI and ns.UI.Open) then return false end
  local ok, b = pcall(Best, Num(tonumber(itemID)))
  if not ok or not b then return false end
  local seen = ns.db.recipes and ns.db.recipes[b.id]
  if b.has == true and type(seen) == "table" then
    return pcall(ns.UI.Open, "recipe", { key = b.key, id = b.id }) and true or false
  end
  if b.has == true then ns.UI.prof = b.key end
  return pcall(ns.UI.Open, "home") and true or false
end
