-- 레시피 획득 정보 (고도화 3단계)
--   "레시피 정보"(게임 GetAllRecipeIDs, Recipes.lua)와 "획득 경로"를 나눠서 봅니다.
--   획득 경로는 두 곳에서 옵니다.
--     · 게임에서 직접 본 것(신뢰도 A): 상급자 창 기록(Trainer.lua)
--     · Forever 빌드 자료(신뢰도 B): Data/RecipeSources.lua (QuestieDB GPL-3.0, docs/tools/acc_recipe_sources.lua로 생성)
--     · (0.19.0) 직접 모은 몬스터 드랍·퀘스트 보상(A), 취합 자료 Data/CraftFound.lua·친구에게 받은 것(B, via에 출처)
--   제작법 아이템과 레시피는 이름으로 맞춥니다(결과물 아이템 번호 → 없으면 한글 레시피 이름). 그래서 같은 결과물을 만드는
--   레시피가 이 전문기술에 둘 이상이면 "후보"로 표시합니다. 클래식 자료에 있다고 Forever에서 얻을 수 있다고 단정하지 않습니다.
--   K.For(레시피) → {
--     state = "confirmed"(상급자 확인) | "external"(외부 자료) | "partial"(외부 자료, 이름이 같은 레시피가 있어 후보)
--           | "research"(제작법 아이템은 있는데 획득처 자료 없음) | "trainerGuess"(상급자에게 배울 것으로 추정)
--           | "unverified"(Forever 획득 경로 미검증) | "none"(자료 없음),
--     grade = "A" | "B" | nil, kind = 대표 유형, items = { 제작법 아이템 }, worldN = 월드 드랍 몬스터 수,
--     sources = { { kind, grade, name, sub, npc, quest, uiMap, x, y(0~100), zone, faction, enemy, level } } }
--   (0.24.0) 빌드 자료 Data/CraftData.lua의 sources(레시피 번호로 바로 맞춤: 상급자·비용·배우는 숙련, 자동 습득, 상인·값,
--     드랍·확률, 퀘스트, 상자·오브젝트)도 외부 자료(B) 줄로 씁니다. 그래서 상급자 레시피가 "상급자 추정"·"미검증"으로 남지 않습니다.
--   유형(kind)과 PART 2-2 번호: trainer 1, vendor 2, drop 4, world 4(여러 몬스터), object 5, quest 6, unknown 13
local _, ns = ...
if not ns.AC then return end
local Num, Str = ns.Num, ns.Str

local K = {}
ns.Know = K

K.STATE_KO = {
  confirmed = "상급자 확인", external = "외부 자료", partial = "외부 자료(후보)", research = "추가 조사 필요",
  trainerGuess = "상급자 추정", unverified = "Forever 미검증", none = "정보 없음",
}
K.KIND_KO = { trainer = "상급자", vendor = "제작법 판매", drop = "제작법 드랍", world = "제작법 월드 드랍",
  object = "오브젝트", quest = "퀘스트 보상", unknown = "미확인" }
K.CODE = { trainer = 1, vendor = 2, drop = 4, world = 4, object = 5, quest = 6, unknown = 13 }
K.CLASSIC_MAX = 400000 -- 이보다 작은 레시피 번호는 고전 레시피(이 밖은 시즌·Forever 새 번호)
K.UNVERIFIED_CAT = { [2597] = true } -- 시즌 전용으로 보이는 레시피 분류(가죽세공 2026-11-30 관찰)
local KIND_ORDER = { trainer = 1, vendor = 2, quest = 3, object = 4, drop = 5, world = 6 }

-- 자료 ---------------------------------------------------------------------------

local data, byOut, byName

-- 자료 바꾸기(시험용). nil이면 Data/RecipeSources.lua
function K.SetData(d)
  data = d
  byOut, byName = nil, nil
end

local function Data()
  if data == nil then data = ns.RecipeSourceData or false end
  return data or nil
end

local function Index()
  if byOut then return byOut, byName end
  byOut, byName = {}, {}
  local d = Data()
  for rid, e in pairs(d and type(d.items) == "table" and d.items or {}) do
    if type(e) == "table" then
      for _, o in ipairs(type(e[3]) == "table" and e[3] or {}) do
        local t = byOut[o] or {}
        byOut[o] = t
        t[#t + 1] = rid
      end
      if type(e[2]) == "string" then
        local t = byName[e[2]] or {}
        byName[e[2]] = t
        t[#t + 1] = rid
      end
    end
  end
  for _, t in pairs(byOut) do table.sort(t) end
  for _, t in pairs(byName) do table.sort(t) end
  return byOut, byName
end

function K.HasData() return Data() ~= nil end

-- 지도 이름 (모르면 nil)
local function MapName(map)
  local CM = rawget(_G, "C_Map")
  if not (map and CM and CM.GetMapInfo) then return nil end
  local ok, info = pcall(CM.GetMapInfo, map)
  return ok and type(info) == "table" and Str(info.name) or nil
end

local function MyFaction()
  local f = rawget(_G, "UnitFactionGroup")
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, "player")
  v = ok and Str(v) or nil
  if v == "Alliance" then return "A" elseif v == "Horde" then return "H" end
  return nil
end

-- 같은 결과물(결과물이 없으면 같은 이름)을 만드는 레시피 수 (전문기술별). 레시피 기록이 바뀌면 다시 만듦
local sameIdx
local function SameKey(r) return tostring(r.prof) .. "|" .. (r.out and ("o" .. r.out) or ("n" .. tostring(r.name))) end
local function SameCount(r)
  if not sameIdx then
    sameIdx = {}
    for _, r2 in pairs(ns.db and ns.db.recipes or {}) do
      if type(r2) == "table" and not r2.dummy then
        local k = SameKey(r2)
        sameIdx[k] = (sameIdx[k] or 0) + 1
      end
    end
  end
  return sameIdx[SameKey(r)] or 0
end
ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what) if what == "recipes" then sameIdx = nil end end

-- 레시피 → 제작법 아이템 후보, 후보 여부
local function ItemsFor(id, r)
  local o, n = Index()
  local list = (r.out and o[r.out]) or (r.name and n[r.name]) or nil
  if not list then return {}, false end
  -- 같은 전문기술 것만 (전문기술을 모르는 Forever 설계도는 남김)
  local keep = {}
  local d = Data()
  for _, rid in ipairs(list) do
    local e = d.items[rid]
    local sl = e and Num(e[1])
    if sl == nil or sl <= 0 or sl == r.prof then keep[#keep + 1] = rid end
  end
  return keep, SameCount(r) > 1
end

-- 제작법 아이템에 획득처 자료가 하나라도 있는지
local function HasSource(e)
  return type(e[4]) == "table" or type(e[5]) == "table" or (Num(e[6]) or 0) > 0
    or type(e[7]) == "table" or type(e[9]) == "table"
end

local function NpcRow(kind, id, mine)
  local d = Data()
  local n = d.npc and d.npc[id]
  local row = { kind = kind, grade = "B", npc = id }
  if type(n) ~= "table" then
    row.name = "NPC " .. tostring(id)
    return row
  end
  row.name, row.sub = Str(n[1]) or ("NPC " .. id), Str(n[2])
  local fac = Str(n[3]) or ""
  row.faction = fac
  if mine and (fac == "A" or fac == "H") and fac ~= mine then row.enemy = true end
  local lo, hi = Num(n[4]), Num(n[5])
  if lo and hi and hi > 0 then row.level = (lo == hi) and tostring(lo) or (lo .. "-" .. hi) end
  local map, x, y = Num(n[6]), Num(n[7]), Num(n[8])
  if map and x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
    row.uiMap, row.x, row.y = map, x, y
    row.zone = MapName(map)
  end
  return row
end

local function ObjRow(id)
  local d = Data()
  local o = d.obj and d.obj[id]
  local row = { kind = "object", grade = "B", obj = id, name = type(o) == "table" and Str(o[1]) or ("오브젝트 " .. id) }
  if type(o) == "table" then
    local map, x, y = Num(o[2]), Num(o[3]), Num(o[4])
    if map and x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
      row.uiMap, row.x, row.y, row.zone = map, x, y, MapName(map)
    end
  end
  return row
end

local function QuestRow(id, mine)
  local d = Data()
  local q = d.quest and d.quest[id]
  local giver = type(q) == "table" and Num(q[5]) or nil
  local row = giver and giver > 0 and NpcRow("quest", giver, mine) or { kind = "quest", grade = "B" }
  row.quest = id
  row.giver = row.name
  row.name = type(q) == "table" and Str(q[1]) or ("퀘스트 " .. id)
  if type(q) == "table" and Num(q[2]) and q[2] > 0 then row.level = tostring(q[2]) end
  return row
end

-- 공유·취합 자료 (0.19.0) -----------------------------------------------------------
--   · 내가 직접 모은 것(A): found.drop(몬스터 드랍 도안)·found.quest(퀘스트 보상 도안) (Share.lua가 모음)
--   · 취합 자료(B): Data/CraftFound.lua (사용자가 요청할 때 docs/tools/acc_craft_merge.lua로 만듦). via = "취합 n명"
--   · 친구에게 받은 것(B): shared.t·v·d·q (Share.lua, 공유를 끄면 안 보임). via = "공유: 보낸 사람"
--   레시피와 도안은 빌드 자료의 제작법 아이템, CraftData 6번째 칸, 상인 항목의 레시피 이름으로 맞춥니다.
--   같은 종류·같은 NPC(퀘스트) 줄이 이미 있으면 넣지 않습니다. 직접 본 것(A)은 같은 빌드 자료(B) 줄을 대신합니다.

local function CF()
  local f = ns.CraftFound
  return type(f) == "table" and f or nil
end

local function T(t, k)
  local x = type(t) == "table" and t[k]
  return type(x) == "table" and x or nil
end

-- 레시피의 도안 번호 모음 (빌드 자료 제작법 아이템 + CraftData 6번째 칸)
local function ItemSet(id, items)
  local set = {}
  for _, it in ipairs(items) do set[it] = true end
  local c = T(T(ns.CraftData, "recipes"), id)
  if c and type(c[6]) == "number" then set[c[6]] = true end
  return set
end

local function Fac(v)
  v = Str(v)
  if v == "Alliance" then return "A" elseif v == "Horde" then return "H" end
  return v
end

local function In100(map, x, y)
  return Num(map) and Num(x) and Num(y) and x >= 0 and x <= 100 and y >= 0 and y <= 100
end

-- 빌드 자료에 없는 NPC의 이름·위치(0~100)·진영: 받은 위치 → 취합 → 내 기록 → 빌드 자료 상급자 → CraftData
local function Place(npc, hint)
  local db = ns.db or {}
  local cands = {}
  local sn = db.share ~= false and T(T(db.shared, "n"), npc)
  if sn then cands[#cands + 1] = { sn.name, sn.faction, sn.map, sn.x, sn.y } end
  local fn = T(T(CF(), "npc"), npc)
  if fn then cands[#cands + 1] = { fn.name, fn.faction, fn.map, fn.x, fn.y } end
  for _, tbl in ipairs({ db.trainers, db.vendors }) do
    local t = T(tbl, npc)
    if t and Num(t.x) and Num(t.y) then cands[#cands + 1] = { t.name, t.faction, t.map, t.x * 100, t.y * 100 } end
  end
  if hint and Num(hint.x) and Num(hint.y) then cands[#cands + 1] = { hint.name, nil, hint.map, hint.x * 100, hint.y * 100 } end
  local d = Data()
  local tr = d and T(d.trainer, npc)
  if tr then cands[#cands + 1] = { tr[1], tr[3], tr[4], tr[5], tr[6] } end
  local cn = T(T(ns.CraftData, "npc"), npc)
  if cn then cands[#cands + 1] = { cn[1], cn[2], cn[3], cn[4], cn[5] } end
  local name, fac
  for _, c in ipairs(cands) do
    name = name or Str(c[1])
    fac = fac or (Str(c[2]) ~= "" and Fac(c[2]) or nil)
  end
  for _, c in ipairs(cands) do
    if In100(c[3], Num(c[4]), Num(c[5])) then return name, fac, Num(c[3]), Num(c[4]), Num(c[5]) end
  end
  return name, fac
end

-- 공유·취합 NPC 줄. 빌드 자료에 있는 NPC면 그 줄(이름·위치·레벨)을 씀
local function CNpcRow(kind, npc, mine, hint)
  local d = Data()
  local row
  if d and T(d.npc, npc) then
    row = NpcRow(kind, npc, mine)
  else
    local name, fac, map, x, y = Place(npc, hint)
    row = { kind = kind, grade = "B", npc = npc, name = name or (hint and Str(hint.name)) or ("NPC " .. npc), faction = fac }
    if mine and (fac == "A" or fac == "H") and fac ~= mine then row.enemy = true end
    if map then row.uiMap, row.x, row.y, row.zone = map, x, y, MapName(map) end
  end
  return row
end

local function CQuestRow(quest, mine)
  local d = Data()
  if d and T(d.quest, quest) then return QuestRow(quest, mine) end
  local en = T(ns.CraftData, "quest") and ns.CraftData.quest[quest]
  return { kind = "quest", grade = "B", quest = quest, name = type(en) == "string" and en or ("퀘스트 " .. quest) }
end

-- (0.24.0) 빌드 자료(CraftData) 획득처 ----------------------------------------------------
K.CD_TRAINER_MAX = 4 -- 상급자 줄은 가까운(같은 지도) 것부터 이만큼만

local function CDSources(id)
  local s = T(T(ns.CraftData, "sources"), id)
  if not s then return nil end
  if s.a == true or T(s, "t") or T(s, "v") or T(s, "d") or T(s, "q") or T(s, "o") then return s end
  return nil
end
K.CDSources = CDSources

local function HereMap()
  local CM = rawget(_G, "C_Map")
  if not (CM and CM.GetBestMapForUnit) then return nil end
  local ok, m = pcall(CM.GetBestMapForUnit, "player")
  return ok and Num(m) or nil
end

-- out.sources에 CraftData 줄을 더함(같은 종류·같은 NPC가 이미 있으면 뺌) → 더한 줄 수
local function AddCraftData(out, id, mine)
  local s = CDSources(id)
  if not s then return 0 end
  local have = {}
  for _, r in ipairs(out.sources) do have[r.kind .. ":" .. tostring(r.npc or r.quest or r.name)] = true end
  local n = 0
  local function Add(row)
    local key = row.kind .. ":" .. tostring(row.npc or row.quest or row.name)
    if have[key] then return end
    have[key] = true
    row.data = true
    out.sources[#out.sources + 1] = row
    n = n + 1
  end
  if s.a == true then Add({ kind = "trainer", grade = "B", name = "전문기술을 배우면 자동", auto = true }) end
  -- 상급자: 다른 진영은 빼고, 지금 지도 → 좌표 있는 것 순으로 K.CD_TRAINER_MAX개
  local tr, here = {}, HereMap()
  for _, t in ipairs(T(s, "t") or {}) do
    if type(t) == "table" and Num(t[1]) then
      local row = CNpcRow("trainer", t[1], mine)
      if not row.enemy then
        row.cost, row.skill = Num(t[2]), Num(t[3])
        tr[#tr + 1] = row
      end
    end
  end
  for i, r in ipairs(tr) do r.i = i end
  table.sort(tr, function(a, b)
    local ha, hb = (here and a.uiMap == here) and 1 or 0, (here and b.uiMap == here) and 1 or 0
    if ha ~= hb then return ha > hb end
    if (a.x and 1 or 0) ~= (b.x and 1 or 0) then return a.x ~= nil end
    return a.i < b.i
  end)
  for i = 1, math.min(#tr, K.CD_TRAINER_MAX) do tr[i].i = nil Add(tr[i]) end
  if #tr > K.CD_TRAINER_MAX then out.moreTrainers = #tr - K.CD_TRAINER_MAX end
  for _, v in ipairs(T(s, "v") or {}) do
    if type(v) == "table" and Num(v[1]) then
      local row = CNpcRow("vendor", v[1], mine)
      row.cost, row.limited = Num(v[2]), Num(v[3]) and v[3] > 0 or nil
      Add(row)
    end
  end
  for _, q in ipairs(T(s, "q") or {}) do if Num(q) then Add(CQuestRow(q, mine)) end end
  for _, o in ipairs(T(s, "o") or {}) do
    if type(o) == "string" then Add({ kind = "object", grade = "B", name = o }) end
  end
  for _, dd in ipairs(T(s, "d") or {}) do
    if type(dd) == "table" and Num(dd[1]) then
      local row = CNpcRow("drop", dd[1], mine)
      local c = Num(dd[2])
      if c and c > 0 then row.chance = c * 100 end
      Add(row)
    end
  end
  return n
end

-- 원재료 목록 → { { kind, npc|quest, from = "own"|"merged"|"shared", n, rx, skill, level, cost, hint } }
--   빠른 판정(K.State)도 같은 목록을 씁니다.
local function CommunityRaw(id, r, items)
  local list = {}
  local set = ItemSet(id, items)
  local db = ns.db or {}
  local function Add(e) list[#list + 1] = e end
  -- 내가 모은 것(A)
  local fd = T(db.found, "drop")
  local fq = T(db.found, "quest")
  for item in pairs(set) do
    for npc, e in pairs(T(fd, item) or {}) do
      if type(npc) == "number" and type(e) == "table" then Add({ kind = "drop", npc = npc, from = "own", hint = e }) end
    end
    for quest in pairs(T(fq, item) or {}) do
      if type(quest) == "number" then Add({ kind = "quest", quest = quest, from = "own" }) end
    end
  end
  -- 취합 자료와 받은 것(B)
  local srcs = { { CF(), "merged", "trainers", "vendors", "drops", "quests" } }
  if db.share ~= false then srcs[2] = { db.shared, "shared", "t", "v", "d", "q" } end
  for _, s in ipairs(srcs) do
    local base, from = s[1], s[2]
    if type(base) == "table" then
      for npc, byRid in pairs(T(base, s[3]) or {}) do
        local e = type(npc) == "number" and T(byRid, id)
        if e then
          Add({ kind = "trainer", npc = npc, from = from, n = Num(e.n), rx = Str(e.rx), skill = Num(e.skill),
            level = Num(e.level), cost = Num(e.cost) })
        end
      end
      for npc, byItem in pairs(T(base, s[4]) or {}) do
        if type(npc) == "number" and type(byItem) == "table" then
          for item, e in pairs(byItem) do
            if type(e) == "table" and (set[item] or (r.name and Str(e.recipe) == r.name)) then
              Add({ kind = "vendor", npc = npc, from = from, n = Num(e.n), rx = Str(e.rx), cost = Num(e.cost) })
              break
            end
          end
        end
      end
      for item in pairs(set) do
        for npc, e in pairs(T(T(base, s[5]), item) or {}) do
          if type(npc) == "number" and type(e) == "table" then
            Add({ kind = "drop", npc = npc, from = from, n = Num(e.n), rx = Str(e.rx), hint = { name = e.name } })
          end
        end
        for quest, e in pairs(T(T(base, s[6]), item) or {}) do
          if type(quest) == "number" then
            Add({ kind = "quest", quest = quest, from = from, n = type(e) == "table" and Num(e.n) or nil,
              rx = type(e) == "table" and Str(e.rx) or nil })
          end
        end
      end
    end
  end
  return list
end

local function Via(e)
  if e.from == "merged" then return "취합 자료" .. (e.n and e.n > 0 and (" " .. e.n .. "명") or "") end
  if e.from == "shared" then return "공유: " .. (e.rx or "?") end
  return nil
end

-- 퀘스트 줄은 퀘스트 번호로(주는 NPC가 같아도 다른 퀘스트)
local function SrcKey(s)
  if s.kind == "quest" then return "quest:" .. tostring(s.quest or s.name) end
  return s.kind .. ":" .. tostring(s.npc or s.obj or s.name)
end

-- 공유·취합 줄을 out.sources에 더함 → 직접 모은 줄(A) 수
local function AddCommunity(out, id, r, items, mine)
  local raw = CommunityRaw(id, r, items)
  if #raw == 0 then return 0 end
  local have = {}
  for _, s in ipairs(out.sources) do have[SrcKey(s)] = s.grade end
  local own, drop = 0, {}
  for _, e in ipairs(raw) do
    local row = e.npc and CNpcRow(e.kind, e.npc, mine, e.hint) or CQuestRow(e.quest, mine)
    local key = SrcKey(row)
    local old = have[key]
    if e.from == "own" then
      if old ~= "A" then
        row.grade, row.found = "A", true
        if old == "B" then drop[key] = true end
        have[key] = "A"
        out.sources[#out.sources + 1] = row
        own = own + 1
      end
    elseif not old then
      row.via, row.community = Via(e), e.from
      if e.skill then row.skill = e.skill end
      if e.cost then row.cost = e.cost end
      if e.level and e.level > 1 and e.kind == "trainer" then row.level = tostring(e.level) end
      have[key] = "B"
      out.sources[#out.sources + 1] = row
    end
  end
  if next(drop) then
    local keep = {}
    for _, s in ipairs(out.sources) do
      if not (s.grade == "B" and drop[SrcKey(s)]) then keep[#keep + 1] = s end
    end
    out.sources = keep
  end
  return own
end
K.CommunityRaw = CommunityRaw

-- 판정 ---------------------------------------------------------------------------

function K.For(recipeID)
  local id = Num(recipeID)
  local r = id and ns.db and ns.db.recipes and ns.db.recipes[id]
  local out = { state = "none", sources = {}, items = {}, worldN = 0 }
  if type(r) ~= "table" then return out end
  local mine = MyFaction()

  -- 상급자 기록(A)
  local trainers = ns.Trainer and ns.Trainer.ForRecipe(id) or {}
  for _, s in ipairs(trainers) do
    local t = s.trainer
    local row = { kind = "trainer", grade = "A", name = t.name or "이름 미확인", npc = t.npc, skill = s.skill,
      cost = s.cost, level = s.level and s.level > 1 and tostring(s.level) or nil, trainer = t }
    if t.map and t.x and t.y then row.uiMap, row.x, row.y, row.zone = t.map, t.x * 100, t.y * 100, t.mapName end
    out.sources[#out.sources + 1] = row
  end

  -- 외부 자료(B)
  local d = Data()
  local items, candidate = {}, false
  if d then items, candidate = ItemsFor(id, r) end
  out.items, out.candidate = items, candidate
  local anyExternal = false
  for _, rid in ipairs(items) do
    local e = d.items[rid]
    for _, n in ipairs(type(e[4]) == "table" and e[4] or {}) do out.sources[#out.sources + 1] = NpcRow("vendor", n, mine) end
    for _, n in ipairs(type(e[9]) == "table" and e[9] or {}) do out.sources[#out.sources + 1] = QuestRow(n, mine) end
    for _, n in ipairs(type(e[7]) == "table" and e[7] or {}) do out.sources[#out.sources + 1] = ObjRow(n) end
    for _, n in ipairs(type(e[5]) == "table" and e[5] or {}) do out.sources[#out.sources + 1] = NpcRow("drop", n, mine) end
    local w = Num(e[6]) or 0
    if w > 0 then
      out.worldN = math.max(out.worldN, w)
      out.sources[#out.sources + 1] = { kind = "world", grade = "B", name = "여러 몬스터 " .. w .. "종" }
    end
  end
  -- (0.19.0) 직접 모은 드랍·퀘스트 보상(A), 취합 자료·친구에게 받은 것(B)
  local seenFound = AddCommunity(out, id, r, items, mine)
  -- (0.24.0) 빌드 자료 CraftData의 획득처(B)
  out.dataN = AddCraftData(out, id, mine)
  for _, s in ipairs(out.sources) do if s.grade == "B" then anyExternal = true end end

  -- (고도화 4단계) 상인 창에서 직접 본 제작법 판매(A). 같은 NPC가 외부 자료에도 있으면 외부 자료 줄은 뺌
  local seenVendors = ns.Merchant and ns.Merchant.ForRecipe(items, r.name) or {}
  if #seenVendors > 0 then
    local seenNpc = {}
    for _, sv in ipairs(seenVendors) do
      local v = sv.vendor
      local row = { kind = "vendor", grade = "A", name = v.name or "이름 미확인", npc = v.npc, cost = sv.cost,
        itemID = sv.itemID, seenAt = v.seenAt }
      if v.map and v.x and v.y then row.uiMap, row.x, row.y, row.zone = v.map, v.x * 100, v.y * 100, v.mapName end
      if v.npc then seenNpc[v.npc] = true end
      out.sources[#out.sources + 1] = row
    end
    local keep = {}
    for _, s in ipairs(out.sources) do
      if not (s.grade == "B" and s.kind == "vendor" and s.npc and seenNpc[s.npc]) then keep[#keep + 1] = s end
    end
    out.sources = keep
  end
  out.seenVendors = #seenVendors
  out.seenFound = seenFound

  -- 정렬: 상급자 → 판매 → 퀘스트 → 오브젝트 → 드랍 → 월드 드랍. 같은 종류면 직접 본 것(A) 먼저, 적 진영은 뒤로, 좌표 있는 것 먼저
  for i, s in ipairs(out.sources) do s.i = i end
  table.sort(out.sources, function(a, b)
    local ka, kb = KIND_ORDER[a.kind] or 9, KIND_ORDER[b.kind] or 9
    if ka ~= kb then return ka < kb end
    if a.grade ~= b.grade then return a.grade == "A" end
    if (a.via and 1 or 0) ~= (b.via and 1 or 0) then return a.via ~= nil end
    if (a.enemy and 1 or 0) ~= (b.enemy and 1 or 0) then return not a.enemy end
    if (a.x and 1 or 0) ~= (b.x and 1 or 0) then return a.x ~= nil end
    return a.i < b.i
  end)
  for _, s in ipairs(out.sources) do s.i = nil end

  if #trainers > 0 or #seenVendors > 0 or seenFound > 0 then
    out.state, out.grade = "confirmed", "A"
  elseif anyExternal then
    out.state, out.grade = (candidate and (out.dataN or 0) == 0) and "partial" or "external", "B"
  elseif #items > 0 then
    out.state = "research"
  elseif not d then
    out.state = "none"
  elseif id < K.CLASSIC_MAX and not K.UNVERIFIED_CAT[r.cat or -1] then
    out.state = "trainerGuess"
  else
    out.state = "unverified"
  end
  out.kind = out.sources[1] and out.sources[1].kind or (out.state == "trainerGuess" and "trainer" or "unknown")
  return out
end

-- 상태만 빨리 (계획 후보 거르기용, 획득처 줄을 만들지 않음). K.For(...).state와 같은 값
function K.State(recipeID)
  local id = Num(recipeID)
  local r = id and ns.db and ns.db.recipes and ns.db.recipes[id]
  if type(r) ~= "table" then return "none" end
  if ns.Trainer and ns.Trainer.ForRecipe(id)[1] then return "confirmed" end
  local d = Data()
  local items, candidate = {}, false
  if d then items, candidate = ItemsFor(id, r) end
  if ns.Merchant and ns.Merchant.ForRecipe(items, r.name)[1] then return "confirmed" end
  -- (0.19.0) 공유·취합 자료: 직접 모은 것이 있으면 확인, 아니면 외부 자료
  local comm = false
  for _, e in ipairs(CommunityRaw(id, r, items)) do
    if e.from == "own" then return "confirmed" end
    comm = true
  end
  if comm or CDSources(id) then
    if not d then return "external" end
  elseif not d then
    return "none"
  end
  for _, rid in ipairs(items) do
    if HasSource(d.items[rid]) then return (candidate and not CDSources(id)) and "partial" or "external" end
  end
  if CDSources(id) then return "external" end
  if comm then return candidate and "partial" or "external" end
  if #items > 0 then return "research" end
  if id < K.CLASSIC_MAX and not K.UNVERIFIED_CAT[r.cat or -1] then return "trainerGuess" end
  return "unverified"
end

-- 글 -----------------------------------------------------------------------------

local function Where(s)
  if s.x and s.y then return string.format("%s %.1f, %.1f", s.zone or ("지도 " .. tostring(s.uiMap)), s.x, s.y) end
  return "위치 미확인"
end
K.Where = Where

-- 획득처 한 줄: "제작법 판매 · 이름(지역 x, y)" (적 진영이면 뒤에 표시)
function K.SourceLine(s)
  if s.kind == "world" then return K.KIND_KO.world .. " · " .. s.name end
  if s.auto then return K.KIND_KO.trainer .. " · " .. s.name end
  local what = (K.KIND_KO[s.kind] or "?") .. " · " .. (s.name or "?")
  if s.chance then what = what .. string.format(s.chance % 1 == 0 and " %d%%" or " %.1f%%", s.chance) end
  if s.skill and s.kind == "trainer" then what = what .. " · 숙련도 " .. s.skill end
  if s.kind == "quest" and s.giver then what = what .. "(" .. s.giver .. ")" end
  local line = what .. " · " .. Where(s)
  if s.enemy then line = line .. " · 다른 진영" end
  if s.via then line = line .. " · " .. s.via end
  return line
end

-- 안 배운 레시피 습득처 한 줄(상급자 기록이 없을 때). short면 좁은 줄용
--   seenTrainer = 이 전문기술 상급자를 본 적이 있는지
function K.Text(recipeID, seenTrainer, short)
  local k = K.For(recipeID)
  local st = k.state
  local firstA
  for _, s in ipairs(k.sources) do if s.grade == "A" then firstA = s break end end
  if st == "confirmed" and firstA then
    -- (고도화 4단계) 상인 창에서 직접 본 판매 (상급자 기록은 Trainer.SourceText가 먼저 씀)
    -- (0.19.0) 직접 모은 드랍·퀘스트 보상도. 공유 상급자(B)가 정렬로 앞에 와도 직접 본 줄을 씀
    local s = firstA
    local line = K.SourceLine(s)
    if s.cost and ns.Trainer then line = line .. " · " .. ns.Trainer.Money(s.cost) end
    if not short then line = line .. " · 직접 봄" end
    return line, k
  elseif st == "external" or st == "partial" then
    local s = k.sources[1]
    local more = #k.sources - 1
    local line = K.SourceLine(s) .. (more > 0 and (" 외 " .. more .. "곳") or "")
    if st == "partial" then line = line .. " · 후보" end
    if not short and not s.via then line = line .. " · 외부 자료(Forever 미검증)" end
    return line, k
  elseif st == "research" then
    return short and "제작법 아이템 · 획득처 자료 없음" or "제작법 아이템은 있지만 획득처 자료가 없습니다(추가 조사 필요)", k
  elseif st == "trainerGuess" then
    if seenTrainer then
      return short and "본 상급자 목록에 없음 · 상위 상급자 추정" or "본 상급자 목록에 없음(상위 단계 상급자에게 배울 것으로 추정)", k
    end
    return short and "상급자 추정 · 습득처 미확인" or "습득처 미확인(상급자에게 배울 것으로 추정, 이 전문기술 상급자 창을 한 번 열어 주세요)", k
  elseif st == "unverified" then
    return short and "Forever 획득 경로 미검증" or "Forever에서 얻는 방법이 확인되지 않았습니다(자료 없음)", k
  end
  return nil, k
end

-- 상급자 추천 (고도화 4단계) ----------------------------------------------------------
--   외부 자료(B)의 상급자 중 부제에 이 전문기술 이름 앞 두 글자가 든 사람. 다른 진영 상급자는 뺍니다.
--   부제의 단계(수습/숙련/전문/대가)로 "이 레시피를 배울 만한 단계 이상"만 남기고, 같은 지도를 먼저 둡니다.
--   어느 상급자가 이 레시피를 가르치는지는 자료에 없어서 "가르치는 범위 미확인"입니다.
K.TIERS = { { "수습", 1 }, { "숙련", 2 }, { "전문", 3 }, { "대가", 4 } }
K.TRAINER_MAX = 8

local function TierOf(sub)
  for _, t in ipairs(K.TIERS) do
    if sub:find(t[1], 1, true) then return t[2] end
  end
  return nil
end

-- 배우는 숙련도(모르면 회색 숙련도에서 대략) → 필요한 단계 1~4
function K.NeedTier(learnAt, gray)
  local s = Num(learnAt)
  if not s then
    s = Num(gray)
    if not s then return 1 end
    s = s - 40 -- 회색은 배우는 숙련도보다 대략 40 높음(추정)
  end
  if s < 75 then return 1 elseif s < 150 then return 2 elseif s < 225 then return 3 end
  return 4
end

local function MyMap()
  local CM = rawget(_G, "C_Map")
  if not (CM and CM.GetBestMapForUnit) then return nil end
  local ok, m = pcall(CM.GetBestMapForUnit, "player")
  return ok and Num(m) or nil
end

-- → { { npc, name, sub, tier, uiMap, x, y, zone, grade = "B" } }, 필요한 단계
function K.Trainers(profKey, recipeID)
  local d = Data()
  local out = {}
  local e = ns.Char and ns.Char().profs[profKey]
  local pname = type(e) == "table" and Str(e.name) or nil
  if not (d and type(d.trainer) == "table" and pname and #pname >= 6) then return out, 1 end
  local word = pname:sub(1, 6) -- 한글 두 글자(UTF-8 3바이트씩)
  local r = ns.db and ns.db.recipes and ns.db.recipes[Num(recipeID) or -1]
  local learnAt = ns.Trainer and ns.Trainer.LearnAt(recipeID)
  if not learnAt and ns.Plan and ns.Plan.Static then
    local st = ns.Plan.Static(recipeID)
    learnAt = st and st.learn -- (0.24.0) 빌드 자료의 배우는 숙련도
  end
  local need = K.NeedTier(learnAt, type(r) == "table" and r.gray or nil)
  local mine, here = MyFaction(), MyMap()
  for id, t in pairs(d.trainer) do
    local sub = type(t) == "table" and Str(t[2])
    if sub and sub:find(word, 1, true) then
      local fac = Str(t[3]) or ""
      local tier = TierOf(sub)
      local friendly = not mine or fac == "" or fac:find(mine, 1, true)
      if friendly and (tier == nil or tier >= need) then
        local row = { npc = id, name = Str(t[1]) or ("NPC " .. id), sub = sub, tier = tier, grade = "B", kind = "trainer" }
        local map, x, y = Num(t[4]), Num(t[5]), Num(t[6])
        if map and x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
          row.uiMap, row.x, row.y, row.zone = map, x, y, MapName(map)
        end
        out[#out + 1] = row
      end
    end
  end
  table.sort(out, function(a, b)
    local ha, hb = (here and a.uiMap == here) and 1 or 0, (here and b.uiMap == here) and 1 or 0
    if ha ~= hb then return ha > hb end
    if (a.tier or 9) ~= (b.tier or 9) then return (a.tier or 9) < (b.tier or 9) end
    return a.npc < b.npc
  end)
  while #out > K.TRAINER_MAX do table.remove(out) end
  return out, need
end

-- 내 메모·[정보 틀림] 표시 (고도화 5단계) -----------------------------------------------
--   저장: notes[레시피] = { text, bad, at } (계정 공용, 이 컴퓨터에만. 다른 사람에게 보내지 않음)
--   글도 표시도 없으면 칸을 지웁니다.
K.NOTE_MAX = 120

local function Notes(create)
  local db = ns.db
  if not db then return nil end
  if type(db.notes) ~= "table" then
    if not create then return nil end
    db.notes = {}
  end
  return db.notes
end

function K.Note(recipeID)
  local n = Notes(false)
  local e = n and n[Num(recipeID) or -1]
  return type(e) == "table" and e or nil
end

local function Put(id, text, bad)
  local n = Notes(true)
  if not n then return false end
  if (text == nil or text == "") and not bad then
    n[id] = nil
  else
    n[id] = { text = text, bad = bad or nil, at = time() }
  end
  ns.Changed("notes")
  return true
end

-- 메모 글 바꾸기 (빈 글이면 메모 지움, 틀림 표시는 그대로)
function K.SetNote(recipeID, text)
  local id = Num(recipeID)
  if not id then return false end
  text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
  if #text > K.NOTE_MAX then
    -- 바이트로 자르되 한글 글자 중간에서 자르지 않음(잘린 첫 바이트가 이어지는 바이트면 그 글자 앞까지)
    local i = K.NOTE_MAX
    while i > 0 and (text:byte(i + 1) or 0) >= 128 and (text:byte(i + 1) or 0) < 192 do i = i - 1 end
    text = text:sub(1, i)
  end
  local old = K.Note(id)
  return Put(id, text ~= "" and text or nil, old and old.bad)
end

-- [정보 틀림] 켜기·끄기 → 새 값
function K.ToggleBad(recipeID)
  local id = Num(recipeID)
  if not id then return nil end
  local old = K.Note(id)
  local bad = not (old and old.bad)
  Put(id, old and old.text, bad)
  return bad
end
