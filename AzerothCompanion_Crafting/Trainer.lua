-- 상급자 기록 (5단계)
--   이 클라이언트는 GetRecipeSourceText가 빈 글자만 줘서 습득처를 게임에서 바로 알 수 없습니다.
--   대신 전문기술 상급자 창을 열면 그 상급자가 가르치는 항목(이름 = 레시피 이름)과 배우는 숙련도·레벨·비용을 기억합니다.
--   상급자 위치는 상급자 창을 연 순간의 내 위치입니다(직접 가서 본 위치라 "확인된 좌표"로 씀).
--   게임 창의 필터는 바꾸지 않습니다. 필터에 가려진 항목은 기록되지 않을 수 있습니다.
--   저장: trainers[NPC 번호 또는 "name:이름"] = { name, prof(전문기술 이름), map, x, y, mapName, faction, seenAt, n,
--           services = { [항목 이름] = { skill, level, cost, status } } }
local _, ns = ...
if not ns.AC then return end
local Num, Str, Safe = ns.Num, ns.Str, ns.Safe

local T = {}
ns.Trainer = T
T.DELAY = 0.3

local function Trainers()
  local db = ns.db or ns.InitDB()
  if type(db.trainers) ~= "table" then db.trainers = {} end
  return db.trainers
end
T.All = Trainers

local function G(name) return rawget(_G, name) end

-- 비밀값이면 nil
local function Try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  table.remove(r, 1)
  for i = 1, #r do if ns.IsSecret(r[i]) then r[i] = nil end end
  return unpack(r)
end

-- NPC 번호 (신형 "Creature-0-서버-인스턴스-구역-번호-..." GUID)
function T.NpcID(guid)
  guid = Str(guid)
  if not guid then return nil end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

local function Place()
  local CM = G("C_Map")
  if not (CM and CM.GetBestMapForUnit and CM.GetPlayerMapPosition) then return nil end
  local m = Num(Try(CM.GetBestMapForUnit, "player"))
  if not m then return nil end
  local pos = Try(CM.GetPlayerMapPosition, m, "player")
  if type(pos) ~= "table" then return nil end
  local x, y = pos.x, pos.y
  if pos.GetXY then x, y = Try(pos.GetXY, pos) end
  x, y = Num(x), Num(y)
  if not (x and y) or (x == 0 and y == 0) then return nil end
  local info = CM.GetMapInfo and Try(CM.GetMapInfo, m)
  return { map = m, x = x, y = y, mapName = type(info) == "table" and Str(info.name) or nil }
end

T.Place = Place -- (고도화 4단계) 상인 창 기록도 같은 방식으로 위치를 씀

-- 상급자 창 읽기 → 기록 또는 nil, 이유
function T.Read()
  local num = Num(Try(G("GetNumTrainerServices")))
  if not num or num <= 0 then return nil, "no_services" end
  local services, profCount, n = {}, {}, 0
  for i = 1, num do
    local name, status = Try(G("GetTrainerServiceInfo"), i)
    name = Str(name)
    if name and name ~= "" then
      local profName, skill = Try(G("GetTrainerServiceSkillReq"), i)
      local cost = Try(G("GetTrainerServiceCost"), i)
      local level = Try(G("GetTrainerServiceLevelReq"), i)
      profName = Str(profName)
      if profName and profName ~= "" then profCount[profName] = (profCount[profName] or 0) + 1 end
      services[name] = { skill = Num(skill), level = Num(level), cost = Num(cost), status = Str(status) }
      n = n + 1
    end
  end
  -- 가르치는 전문기술 = 조건에 가장 많이 나온 이름 (전문기술 상급자가 아니면 없음)
  local prof, best = nil, 0
  for p, c in pairs(profCount) do
    if c > best or (c == best and prof and p < prof) then prof, best = p, c end
  end
  if not prof then return nil, "not_profession" end
  local rec = { prof = prof, services = services, n = n, seenAt = time() }
  local npcName = Str(Try(G("UnitName"), "npc"))
  rec.name = npcName
  local id = T.NpcID(Try(G("UnitGUID"), "npc"))
  local key = id or (npcName and ("name:" .. npcName)) or nil
  if not key then return nil, "no_npc" end
  local pl = Place()
  if pl then rec.map, rec.x, rec.y, rec.mapName = pl.map, pl.x, pl.y, pl.mapName end
  rec.faction = Str(Try(G("UnitFactionGroup"), "player"))
  rec.npc = id
  return rec, key
end

function T.Save()
  local rec, key = T.Read()
  if not rec then return false, key end
  Trainers()[key] = rec
  ns.Changed("trainers")
  return true, key
end

local pending = false
local function SaveSoon()
  if pending then return end
  pending = true
  local After = C_Timer and C_Timer.After
  local function run()
    pending = false
    if ns.enabled and T.open then Safe("상급자 기록", T.Save) end
  end
  if type(After) == "function" then After(T.DELAY, run) else run() end
end

T.open = false
ns.On("TRAINER_SHOW", function() T.open = true SaveSoon() end)
ns.On("TRAINER_UPDATE", function() if T.open then SaveSoon() end end)
ns.On("TRAINER_CLOSED", function() T.open = false end)

-- 찾기 ------------------------------------------------------------------------

local function ProfNameOf(key)
  local e = ns.Char().profs[key]
  return type(e) == "table" and e.name or nil
end

-- 이 레시피를 가르치는 상급자들: { { key, trainer, skill, level, cost, status } } (가장 최근에 본 것 먼저)
function T.ForRecipe(recipeID)
  local db = ns.db
  local r = db and db.recipes and db.recipes[recipeID]
  if type(r) ~= "table" or not r.name then return {} end
  local pname = ProfNameOf(r.prof)
  local out = {}
  for key, t in pairs(Trainers()) do
    if type(t) == "table" and type(t.services) == "table" and (pname == nil or t.prof == pname) then
      local s = t.services[r.name]
      if type(s) == "table" then
        out[#out + 1] = { key = key, trainer = t, skill = s.skill, level = s.level, cost = s.cost, status = s.status }
      end
    end
  end
  table.sort(out, function(a, b) return (a.trainer.seenAt or 0) > (b.trainer.seenAt or 0) end)
  return out
end

-- 배우는 숙련도(본 상급자 기록에서). 없으면 nil
function T.LearnAt(recipeID)
  local list = T.ForRecipe(recipeID)
  return list[1] and list[1].skill or nil
end

-- 이 전문기술의 상급자를 하나라도 봤는지
function T.SeenFor(profKey)
  local pname = ProfNameOf(profKey)
  if not pname then return false end
  for _, t in pairs(Trainers()) do
    if type(t) == "table" and t.prof == pname then return true end
  end
  return false
end

-- 숙련도 단계 항목(예: "수습 가죽세공"): 이름이 전문기술 이름으로 끝나고 레시피가 아닌 것
--   → { { name, skill, level, cost, status, trainer } } 배우는 숙련도 순
function T.Ranks(profKey)
  local pname = ProfNameOf(profKey)
  local out, seen = {}, {}
  if not pname then return out end
  local db = ns.db
  local recipeNames = {}
  for _, r in pairs(db and db.recipes or {}) do
    if type(r) == "table" and r.prof == profKey and r.name then recipeNames[r.name] = true end
  end
  for _, t in pairs(Trainers()) do
    if type(t) == "table" and t.prof == pname and type(t.services) == "table" then
      for name, s in pairs(t.services) do
        if not recipeNames[name] and not seen[name] and name:sub(-#pname) == pname and name ~= pname then
          seen[name] = true
          out[#out + 1] = { name = name, skill = s.skill or 0, level = s.level, cost = s.cost, status = s.status, trainer = t }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.skill ~= b.skill then return a.skill < b.skill end
    return a.name < b.name
  end)
  return out
end

-- 글 만들기 -------------------------------------------------------------------

function T.Money(copper)
  copper = Num(copper)
  if not copper then return "비용 미확인" end
  if copper == 0 then return "무료" end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "골드" end
  if s > 0 then parts[#parts + 1] = s .. "실버" end
  if c > 0 then parts[#parts + 1] = c .. "코퍼" end
  return table.concat(parts, " ")
end

-- "이름(지역 45.2, 33.8)" · 위치를 못 읽었으면 "이름(위치 미확인)"
function T.Where(t)
  local name = t.name or "이름 미확인"
  if t.map and t.x and t.y then
    return string.format("%s(%s %.1f, %.1f)", name, t.mapName or ("지도 " .. t.map), t.x * 100, t.y * 100)
  end
  return name .. "(위치 미확인)"
end

-- 안 배운 레시피 습득처 한 줄
function T.SourceText(recipeID, profKey, short)
  local list = T.ForRecipe(recipeID)
  local s = list[1]
  if s then
    local lv = (s.level and s.level > 1) and (" · 레벨 " .. s.level) or ""
    return string.format("상급자 %s · 숙련도 %s%s · %s", T.Where(s.trainer), tostring(s.skill or "?"), lv, T.Money(s.cost))
  end
  -- (고도화 3단계) 상급자 기록이 없으면 레시피 획득 정보(Know.lua: 외부 자료·추정·미검증)
  local seen = T.SeenFor(profKey)
  local known = ns.Know and ns.Know.Text(recipeID, seen, short)
  if known then return known end
  if seen then return short and "본 상급자 목록에 없음" or "본 상급자 목록에 없음(제작법 아이템일 수 있음)" end
  return short and "습득처 미확인" or "습득처 미확인(이 전문기술 상급자 창을 한 번 열어 주세요)"
end

-- /제작 상급자 : 기억한 상급자 목록
ns.commands["상급자"] = { order = 30, help = "기억한 전문기술 상급자 목록(상급자 창을 열면 모입니다)", fn = function()
  local list = {}
  for key, t in pairs(Trainers()) do
    if type(t) == "table" then list[#list + 1] = { key = key, t = t } end
  end
  table.sort(list, function(a, b) return (a.t.seenAt or 0) > (b.t.seenAt or 0) end)
  if #list == 0 then
    ns.Print("아직 기억한 상급자가 없습니다. 전문기술 상급자에게 말을 걸어 창을 열어 주세요.")
    return
  end
  ns.Print("기억한 상급자 " .. #list .. "명")
  for _, e in ipairs(list) do
    ns.PrintLine(string.format("%s · %s · 항목 %d개 · %s", e.t.prof or "?", T.Where(e.t), e.t.n or 0, ns.Ago(e.t.seenAt)))
  end
end }
