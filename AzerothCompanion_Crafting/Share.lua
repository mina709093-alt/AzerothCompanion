-- 제작 정보 공유 (0.18.0)
--   게임에서 본 제작 정보 중 자료(Data/CraftData.lua·Data/RecipeSources.lua)에 없거나 다른 것만 파티/길드원과 주고받습니다.
--   보내는 길은 상수팩 공용 SangsuData(공간 "ACC")입니다. 새 메시지 접두어는 만들지 않습니다.
--   모은 것은 사용자가 요청할 때 문서 도구(docs/tools/acc_craft_merge.lua)로 Data/CraftFound.lua에 취합합니다.
--
-- 키 (자료와 다르거나 없는 것만)
--   r:<레시피>          자료에 없는 레시피, 또는 재료·결과물·회색 시작이 자료와 다른 레시피 (전문기술 창에서 읽은 recipes)
--   t:<NPC>:<레시피>    상급자가 가르치는데 자료에 그 상급자가 없거나 배우는 숙련이 다름 (trainers). 비용은 평판 할인 때문에 비교하지 않음
--   v:<NPC>:<도안>      상인이 파는데 자료에 그 상인이 없음 (vendors)
--   d:<NPC>:<도안>      몬스터를 루팅했더니 도안이 나왔는데 자료에 그 몬스터가 없음 (found.drop, 이 파일이 모음)
--   q:<퀘스트>:<도안>   퀘스트 보상에 도안이 있는데 자료에 그 퀘스트가 없음 (found.quest, 이 파일이 모음)
--   n:<NPC>             위 상급자·상인·몬스터의 위치 (자료에 그 NPC가 없을 때만)
-- 저장 (모두 없으면 만듦)
--   found = { drop = { [도안] = { [NPC] = { map, x, y, n, name, at } } }, quest = { [도안] = { [퀘스트] = 시각 } } }
--   shared = { r = {}, t = {}, v = {}, d = {}, q = {}, n = {} }  받은 것, 항목마다 rx = 보낸 사람. 덮어쓰지 않음
--   share = false 면 주고받기 끔 (없으면 켬)
-- 위치 x, y: 저장은 0~1(상급자 기록과 같음), 보낼 때 0~100(소수 한 자리).
local _, ns = ...
if not ns.AC then return end
local Num, Str, Safe = ns.Num, ns.Str, ns.Safe

local SH = {}
ns.Share = SH
SH.SPACE = "ACC"
SH.KINDS = { "r", "t", "v", "d", "q", "n" }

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

-- 저장 자료 ---------------------------------------------------------------------

local function DB() return ns.db or ns.InitDB() end

-- 표가 아니면 <칸>_old로 옮기고 새 표 (코어·InitDB와 같은 규칙)
local function Tbl(parent, k)
  local t = parent[k]
  if type(t) ~= "table" then
    if t ~= nil and parent[k .. "_old"] == nil then parent[k .. "_old"] = t end
    t = {}
    parent[k] = t
  end
  return t
end

function SH.Found()
  local f = Tbl(DB(), "found")
  Tbl(f, "drop")
  Tbl(f, "quest")
  return f
end

function SH.Shared()
  local s = Tbl(DB(), "shared")
  for _, k in ipairs(SH.KINDS) do Tbl(s, k) end
  return s
end

function SH.On()
  return ns.enabled == true and DB().share ~= false
end

-- 자료 찾기 ---------------------------------------------------------------------

local function CD()
  local d = ns.CraftData
  return type(d) == "table" and d or nil
end

local function CDRecipe(id)
  local d = CD()
  return d and type(d.recipes) == "table" and d.recipes[id] or nil
end

local function CDSrc(id)
  local d = CD()
  local s = d and type(d.sources) == "table" and d.sources[id]
  return type(s) == "table" and s or nil
end

-- 도안 아이템 → 그 도안으로 배우는 레시피 목록 (CraftData 6번째 칸)
local itemRids
local function RidsOfItem(item)
  if not itemRids then
    itemRids = {}
    local d = CD()
    for rid, c in pairs(d and type(d.recipes) == "table" and d.recipes or {}) do
      local it = type(c) == "table" and c[6]
      if type(it) == "number" then
        local l = itemRids[it]
        if not l then l = {} itemRids[it] = l end
        l[#l + 1] = rid
      end
    end
  end
  return itemRids[item] or {}
end
SH.RidsOfItem = RidsOfItem

-- 그 레시피들의 획득처 field(t·v·d·q)에 id가 있는지
local function CDHas(rids, field, id)
  for _, rid in ipairs(rids) do
    local s = CDSrc(rid)
    for _, e in ipairs(s and type(s[field]) == "table" and s[field] or {}) do
      if e == id or (type(e) == "table" and e[1] == id) then return true end
    end
  end
  return false
end

-- 자료에 위치가 있는 NPC인지
local function KnownNpc(npc)
  local rs = ns.RecipeSourceData
  if type(rs) == "table" then
    if type(rs.npc) == "table" and rs.npc[npc] then return true end
    if type(rs.trainer) == "table" and rs.trainer[npc] then return true end
  end
  local d = CD()
  return d and type(d.npc) == "table" and d.npc[npc] ~= nil or false
end
SH.KnownNpc = KnownNpc

-- 레시피 이름 → 번호 (이름이 둘 이상이면 false: 추측하지 않음)
local nameRid
local function NameMap()
  if not nameRid then
    nameRid = {}
    for id, r in pairs(DB().recipes or {}) do
      if type(id) == "number" and type(r) == "table" and type(r.name) == "string" then
        if nameRid[r.name] == nil then nameRid[r.name] = id else nameRid[r.name] = false end
      end
    end
  end
  return nameRid
end

local function ReagKey(list)
  local t = {}
  for _, p in ipairs(list) do
    if type(p) == "table" and p[1] and p[2] then t[#t + 1] = p[1] .. ":" .. p[2] end
  end
  table.sort(t)
  return table.concat(t, ",")
end

local function CDReagKey(arr)
  local t = {}
  for i = 1, #arr, 2 do
    if arr[i] and arr[i + 1] then t[#t + 1] = arr[i] .. ":" .. arr[i + 1] end
  end
  table.sort(t)
  return table.concat(t, ",")
end

-- 다름 판정 -----------------------------------------------------------------------

-- 이 레시피 기록을 보낼지: 자료에 없거나, 재료·결과물·회색 시작이 다름 (재료표를 읽은 것만)
function SH.RecipeDiff(id, r)
  if type(r) ~= "table" or r.dummy or r.special or type(r.name) ~= "string" then return false end
  if type(r.reagents) ~= "table" then return false end
  local c = CDRecipe(id)
  if type(c) ~= "table" then return true end
  if #r.reagents > 0 and type(c[3]) == "table" and ReagKey(r.reagents) ~= CDReagKey(c[3]) then return true end
  if Num(r.out) and Num(c[4]) and r.out ~= c[4] then return true end
  if Num(r.gray) and type(c[7]) == "table" and Num(c[7][3]) and r.gray ~= c[7][3] then return true end
  return false
end

-- 상급자 항목을 보낼지: 자료에 그 상급자가 없거나 배우는 숙련이 다름 (비용은 평판 할인이 있어 비교하지 않음)
function SH.TrainerDiff(npc, rid, s)
  local src = CDSrc(rid)
  for _, e in ipairs(src and type(src.t) == "table" and src.t or {}) do
    if type(e) == "table" and e[1] == npc then
      local skill = type(s) == "table" and Num(s.skill)
      return (skill and Num(e[3]) and skill ~= e[3]) and true or false
    end
  end
  return true
end

function SH.VendorDiff(npc, item)
  local rids = RidsOfItem(item)
  if #rids == 0 then return true end
  return not CDHas(rids, "v", npc)
end

function SH.DropDiff(npc, item)
  local rids = RidsOfItem(item)
  if #rids == 0 then return true end
  return not CDHas(rids, "d", npc)
end

function SH.QuestDiff(quest, item)
  local rids = RidsOfItem(item)
  if #rids == 0 then return true end
  return not CDHas(rids, "q", quest)
end

-- 내가 아는 NPC 위치 (상급자·상인 기록, 드랍 기록) → map, x(0~1), y, name, faction
local function MyNpcPlace(npc)
  local db = DB()
  for _, tbl in ipairs({ db.trainers, db.vendors }) do
    local t = type(tbl) == "table" and tbl[npc]
    if type(t) == "table" and Num(t.map) and Num(t.x) and Num(t.y) then
      return t.map, t.x, t.y, t.name, t.faction
    end
  end
  local f = type(db.found) == "table" and db.found.drop
  for _, byNpc in pairs(type(f) == "table" and f or {}) do
    local e = type(byNpc) == "table" and byNpc[npc]
    if type(e) == "table" and Num(e.map) and Num(e.x) and Num(e.y) then return e.map, e.x, e.y, e.name, nil end
  end
  return nil
end

-- 내 키 목록 ------------------------------------------------------------------------

-- 키 읽기: 종류별 모양이 맞을 때만 종류, 숫자, 숫자(r·n은 하나, 나머지는 둘)
local TWO = { t = true, v = true, d = true, q = true }
function SH.ParseKey(key)
  local kind, a, b = tostring(key):match("^(%a):(%d+):?(%d*)$")
  a, b = tonumber(a), tonumber(b)
  if not (kind and a) then return nil end
  if TWO[kind] then
    if not b then return nil end
  elseif kind == "r" or kind == "n" then
    if b then return nil end
  else
    return nil
  end
  return kind, a, b
end

SH.MAX_PAYLOAD = 220 -- SangsuData 한 줄 254바이트에서 머리(D|표식|ACC|키|)를 뺀 여유

function SH.Keys()
  local out = {}
  if not SH.On() then return out end
  local db = DB()
  for id, r in pairs(type(db.recipes) == "table" and db.recipes or {}) do
    if type(id) == "number" and SH.RecipeDiff(id, r) then
      local p = SH.Encode("r:" .. id)
      if p and #p <= SH.MAX_PAYLOAD then out[#out + 1] = "r:" .. id end -- 너무 길면 못 보내므로 목록에서도 뺌
    end
  end
  local npcs = {}
  local names = NameMap()
  for _, t in pairs(type(db.trainers) == "table" and db.trainers or {}) do
    local npc = type(t) == "table" and Num(t.npc)
    if npc and type(t.services) == "table" then
      for sname, s in pairs(t.services) do
        local rid = names[sname]
        if rid and SH.TrainerDiff(npc, rid, s) then
          out[#out + 1] = "t:" .. npc .. ":" .. rid
          npcs[npc] = true
        end
      end
    end
  end
  for _, v in pairs(type(db.vendors) == "table" and db.vendors or {}) do
    local npc = type(v) == "table" and Num(v.npc)
    if npc and type(v.items) == "table" then
      for item in pairs(v.items) do
        if type(item) == "number" and SH.VendorDiff(npc, item) then
          out[#out + 1] = "v:" .. npc .. ":" .. item
          npcs[npc] = true
        end
      end
    end
  end
  local f = SH.Found()
  for item, byNpc in pairs(f.drop) do
    for npc in pairs(type(byNpc) == "table" and byNpc or {}) do
      if type(item) == "number" and type(npc) == "number" and SH.DropDiff(npc, item) then
        out[#out + 1] = "d:" .. npc .. ":" .. item
        npcs[npc] = true
      end
    end
  end
  for item, byQuest in pairs(f.quest) do
    for quest in pairs(type(byQuest) == "table" and byQuest or {}) do
      if type(item) == "number" and type(quest) == "number" and SH.QuestDiff(quest, item) then
        out[#out + 1] = "q:" .. quest .. ":" .. item
      end
    end
  end
  for npc in pairs(npcs) do
    if not KnownNpc(npc) and MyNpcPlace(npc) then out[#out + 1] = "n:" .. npc end
  end
  return out
end

-- 이미 가진 키인지 (내 기록 또는 받은 것). 모르는 모양의 키는 "가짐"으로 보고 요청하지 않음
function SH.Has(key)
  local kind, a, b = SH.ParseKey(key)
  a, b = tonumber(a), tonumber(b)
  if not (kind and a) then return true end
  local db, s = DB(), SH.Shared()
  if kind == "r" then
    return (type(db.recipes) == "table" and db.recipes[a] ~= nil) or s.r[a] ~= nil
  elseif kind == "t" and b then
    if type(s.t[a]) == "table" and s.t[a][b] then return true end
    local t = type(db.trainers) == "table" and db.trainers[a]
    local r = type(db.recipes) == "table" and db.recipes[b]
    return type(t) == "table" and type(t.services) == "table" and type(r) == "table" and r.name ~= nil
      and t.services[r.name] ~= nil or false
  elseif kind == "v" and b then
    if type(s.v[a]) == "table" and s.v[a][b] then return true end
    local v = type(db.vendors) == "table" and db.vendors[a]
    return type(v) == "table" and type(v.items) == "table" and v.items[b] ~= nil or false
  elseif kind == "d" and b then
    if type(s.d[b]) == "table" and s.d[b][a] then return true end
    local e = SH.Found().drop[b]
    return type(e) == "table" and e[a] ~= nil or false
  elseif kind == "q" and b then
    if type(s.q[b]) == "table" and s.q[b][a] then return true end
    local e = SH.Found().quest[b]
    return type(e) == "table" and e[a] ~= nil or false
  elseif kind == "n" then
    return KnownNpc(a) or s.n[a] ~= nil or MyNpcPlace(a) ~= nil
  end
  return true
end

-- 보내기·받기 -----------------------------------------------------------------------

local function Clean(v) return (tostring(v or ""):gsub("[|~;:,%^]", " ")) end
local function N(v) return v ~= nil and tostring(v) or "" end
local function P100(v)
  v = Num(v)
  if not v then return "" end
  return tostring(math.floor(v * 1000 + 0.5) / 10)
end

local function Fields(s)
  local t = {}
  for part in ((s or "") .. "~"):gmatch("([^~]*)~") do t[#t + 1] = part end
  return t
end

function SH.Encode(key)
  local kind, a, b = SH.ParseKey(key)
  a, b = tonumber(a), tonumber(b)
  if not (kind and a) then return nil end
  local db = DB()
  if kind == "r" then
    local r = type(db.recipes) == "table" and db.recipes[a]
    if not SH.RecipeDiff(a, r) then return nil end
    local rg = {}
    for _, p in ipairs(r.reagents) do
      if type(p) == "table" and Num(p[1]) and Num(p[2]) then rg[#rg + 1] = p[1] .. ":" .. p[2] end
    end
    return table.concat({ Clean(r.prof), Clean(r.name), N(Num(r.out)), N(Num(r.qmin)), N(Num(r.qmax)), N(Num(r.gray)),
      table.concat(rg, ";") }, "~")
  elseif kind == "t" and b then
    local t = type(db.trainers) == "table" and db.trainers[a]
    local r = type(db.recipes) == "table" and db.recipes[b]
    local s = type(t) == "table" and type(t.services) == "table" and type(r) == "table" and r.name and t.services[r.name]
    if type(s) ~= "table" then return nil end
    return table.concat({ N(Num(s.skill)), N(Num(s.level)), N(Num(s.cost)), Clean(r.name), Clean(t.prof) }, "~")
  elseif kind == "v" and b then
    local v = type(db.vendors) == "table" and db.vendors[a]
    local it = type(v) == "table" and type(v.items) == "table" and v.items[b]
    if type(it) ~= "table" then return nil end
    return table.concat({ N(Num(it.cost)), Clean(it.recipe), Clean(it.name) }, "~")
  elseif kind == "d" and b then
    local byNpc = SH.Found().drop[b]
    local e = type(byNpc) == "table" and byNpc[a]
    if type(e) ~= "table" then return nil end
    return table.concat({ N(Num(e.n) or 1), Clean(e.name) }, "~")
  elseif kind == "q" and b then
    local byQuest = SH.Found().quest[b]
    if not (type(byQuest) == "table" and byQuest[a]) then return nil end
    return "1"
  elseif kind == "n" then
    local m, x, y, name, fac = MyNpcPlace(a)
    if not m then return nil end
    return table.concat({ N(m), P100(x), P100(y), Clean(name), Clean(fac) }, "~")
  end
  return nil
end

local function Sub(t, k)
  local x = t[k]
  if type(x) ~= "table" then x = {} t[k] = x end
  return x
end

local function Txt(v) if v ~= nil and v ~= "" then return v end return nil end

-- 받은 내용 합치기. 비어 있을 때만 넣음(덮어쓰지 않음). 넣었으면 true
function SH.Apply(key, payload, who)
  if not SH.On() then return false end
  local kind, a, b = SH.ParseKey(key)
  a, b = tonumber(a), tonumber(b)
  if not (kind and a) or SH.Has(key) then return false end
  local s = SH.Shared()
  local f = Fields(payload)
  who = Str(who) or "?"
  if kind == "r" then
    if not Txt(f[2]) then return false end
    local rg = {}
    for id, n in (f[7] or ""):gmatch("(%d+):(%d+)") do rg[#rg + 1] = { tonumber(id), tonumber(n) } end
    s.r[a] = { prof = tonumber(f[1]) or Txt(f[1]), name = f[2], out = tonumber(f[3]), qmin = tonumber(f[4]),
      qmax = tonumber(f[5]), gray = tonumber(f[6]), reagents = rg, rx = who }
  elseif kind == "t" and b then
    Sub(s.t, a)[b] = { skill = tonumber(f[1]), level = tonumber(f[2]), cost = tonumber(f[3]), name = Txt(f[4]),
      prof = Txt(f[5]), rx = who }
  elseif kind == "v" and b then
    Sub(s.v, a)[b] = { cost = tonumber(f[1]), recipe = Txt(f[2]), name = Txt(f[3]), rx = who }
  elseif kind == "d" and b then
    Sub(s.d, b)[a] = { n = tonumber(f[1]) or 1, name = Txt(f[2]), rx = who }
  elseif kind == "q" and b then
    Sub(s.q, b)[a] = { rx = who }
  elseif kind == "n" then
    local m, x, y = tonumber(f[1]), tonumber(f[2]), tonumber(f[3])
    if not (m and x and y) or x < 0 or x > 100 or y < 0 or y > 100 then return false end
    s.n[a] = { map = m, x = x, y = y, name = Txt(f[4]), faction = Txt(f[5]), rx = who }
  else
    return false
  end
  return true
end

-- 바뀜 알림 ---------------------------------------------------------------------------

-- 자료 표가 바뀌었을 때(시험 등) 찾기 캐시 비우기
function SH.ResetCache()
  itemRids, nameRid = nil, nil
end

function SH.Changed()
  nameRid = nil
  local SD = G("SangsuData")
  if type(SD) == "table" and type(SD.Changed) == "function" then pcall(SD.Changed, SD, SH.SPACE) end
end

ns.listeners = ns.listeners or {}
ns.listeners[#ns.listeners + 1] = function(what)
  if what == "recipes" or what == "trainers" or what == "vendors" or what == "found" then SH.Changed() end
end
ns.onEnable[#ns.onEnable + 1] = SH.Changed
ns.onDisable[#ns.onDisable + 1] = SH.Changed

-- 모으기: 몬스터 드랍 도안 -------------------------------------------------------------

local lootSeen = {} -- 이번 접속에서 이미 센 "시체 GUID:아이템"

local function IsRecipeItem(item)
  return ns.Merchant and ns.Merchant.IsRecipeItem and ns.Merchant.IsRecipeItem(item) or false
end

local function ItemOf(link)
  link = Str(link)
  return link and tonumber(link:match("item:(%d+)")) or nil
end

-- 기록. 자료에 이미 있으면 남기지 않음. 넣었으면 true
function SH.AddDrop(item, npc, name)
  if not (Num(item) and Num(npc)) or not SH.DropDiff(npc, item) then return false end
  local byNpc = Sub(SH.Found().drop, item)
  local e = byNpc[npc]
  if type(e) ~= "table" then
    e = { n = 0 }
    byNpc[npc] = e
    local pl = ns.Trainer and ns.Trainer.Place and ns.Trainer.Place()
    if pl then e.map, e.x, e.y = pl.map, pl.x, pl.y end
  end
  e.n = (Num(e.n) or 0) + 1
  e.name = e.name or Str(name)
  e.at = time()
  ns.Changed("found")
  return true
end

function SH.ScanLoot()
  if not SH.On() then return 0 end
  local num = Num(Try(G("GetNumLootItems")))
  if not num or num <= 0 then return 0 end
  local srcFn = G("GetLootSourceInfo")
  if type(srcFn) ~= "function" then return 0 end
  local tGuid = Str(Try(G("UnitGUID"), "target"))
  local got = 0
  for slot = 1, num do
    local item = ItemOf(Try(G("GetLootSlotLink"), slot))
    if item and IsRecipeItem(item) then
      -- 출처는 GUID1, 수량1, GUID2, 수량2 ... (여러 시체를 한꺼번에 루팅하면 여럿)
      local src = { pcall(srcFn, slot) }
      if src[1] then
        for i = 2, 40, 2 do
          if src[i] == nil then break end
          local guid = Str(src[i])
          local npc = guid and ns.Trainer and ns.Trainer.NpcID(guid)
          local seenKey = guid and (guid .. ":" .. item)
          if npc and not lootSeen[seenKey] then
            lootSeen[seenKey] = true
            local name = (tGuid and tGuid == guid) and Str(Try(G("UnitName"), "target")) or nil
            if SH.AddDrop(item, npc, name) then got = got + 1 end
          end
        end
      end
    end
  end
  return got
end

ns.On("LOOT_OPENED", function() SH.ScanLoot() end)

-- 모으기: 퀘스트 보상 도안 ------------------------------------------------------------

function SH.AddQuest(item, quest)
  if not (Num(item) and Num(quest)) or quest == 0 or not SH.QuestDiff(quest, item) then return false end
  local byQuest = Sub(SH.Found().quest, item)
  if byQuest[quest] then return false end
  byQuest[quest] = time()
  ns.Changed("found")
  return true
end

function SH.ScanQuest()
  if not SH.On() then return 0 end
  local quest = Num(Try(G("GetQuestID")))
  if not quest or quest == 0 then return 0 end
  local got = 0
  for _, kind in ipairs({ "reward", "choice" }) do
    local count = Num(Try(G(kind == "reward" and "GetNumQuestRewards" or "GetNumQuestChoices"))) or 0
    for i = 1, count do
      local item = ItemOf(Try(G("GetQuestItemLink"), kind, i))
      if item and IsRecipeItem(item) and SH.AddQuest(item, quest) then got = got + 1 end
    end
  end
  return got
end

ns.On("QUEST_DETAIL", function() SH.ScanQuest() end)
ns.On("QUEST_COMPLETE", function() SH.ScanQuest() end)

-- 상태·명령 ---------------------------------------------------------------------------

local LABEL = { r = "레시피", t = "상급자", v = "상인", d = "드랍", q = "퀘스트 보상", n = "NPC 위치" }

local function CountLine(counts)
  local parts = {}
  for _, k in ipairs(SH.KINDS) do
    if (counts[k] or 0) > 0 then parts[#parts + 1] = LABEL[k] .. " " .. counts[k] end
  end
  return #parts > 0 and table.concat(parts, " · ") or "없음"
end

-- { mine = { [종류] = 개수 }, got = { [종류] = 개수 }, mineN, gotN }
function SH.Counts()
  local mine, got, mineN, gotN = {}, {}, 0, 0
  for _, key in ipairs(SH.Keys()) do
    local k = key:sub(1, 1)
    mine[k] = (mine[k] or 0) + 1
    mineN = mineN + 1
  end
  local s = SH.Shared()
  local function add(k, n) got[k] = (got[k] or 0) + n gotN = gotN + n end
  for _ in pairs(s.r) do add("r", 1) end
  for _, k in ipairs({ "t", "v", "d", "q" }) do
    for _, sub in pairs(s[k]) do
      for _ in pairs(type(sub) == "table" and sub or {}) do add(k, 1) end
    end
  end
  for _ in pairs(s.n) do add("n", 1) end
  return { mine = mine, got = got, mineN = mineN, gotN = gotN }
end

ns.commands["공유"] = { order = 80, help = "제작 정보 공유 상태 (공유 끄기 · 공유 켜기)", fn = function(rest)
  local db = DB()
  rest = tostring(rest or "")
  if rest == "끄기" or rest == "off" then
    db.share = false
    SH.Changed()
    ns.Print("제작 정보 공유를 껐습니다. 새로 본 정보를 주고받지 않습니다.")
    return
  elseif rest == "켜기" or rest == "on" then
    db.share = nil
    SH.Changed()
    ns.Print("제작 정보 공유를 켰습니다.")
    return
  end
  local c = SH.Counts()
  ns.Print("제작 정보 공유: " .. (db.share == false and "끔" or (ns.enabled and "켬" or "모듈 꺼짐")))
  ns.PrintLine("자료에 없거나 다른 내 정보 " .. c.mineN .. "건: " .. CountLine(c.mine))
  ns.PrintLine("파티/길드원에게서 받은 정보 " .. c.gotN .. "건: " .. CountLine(c.got))
  local SD = G("SangsuData")
  if type(SD) == "table" and type(SD.Status) == "function" then
    local ok, line = pcall(SD.Status, SD)
    if ok and line then ns.PrintLine(line) end
  end
end }

-- SangsuData 등록 ---------------------------------------------------------------------

local SD = G("SangsuData")
if type(SD) == "table" and type(SD.Register) == "function" then
  SD:Register(SH.SPACE, {
    keys = SH.Keys, has = SH.Has, encode = SH.Encode, apply = SH.Apply,
    onReceived = function(total, from)
      if SH.On() then ns.Print(string.format("파티/길드원에게서 제작 정보 %d건을 받았습니다. (%s)", total, tostring(from))) end
    end,
  })
end
