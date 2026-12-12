-- 2단계: 레시피·재료 모으기
--   전문기술 창이 열려 있고(내 전문기술, 자료가 바뀌는 중이 아님) Scan.lua가 숙련도를 읽은 뒤 R.Start(전문기술 키, 창 정보)를 부릅니다.
--   C_TradeSkillUI.GetAllRecipeIDs는 안 배운 레시피도 줍니다(1단계 진단: 요리 132개 중 learned=false 포함).
--   레시피마다 GetRecipeInfo(이름·배움·지금 색·회색 시작·오르는 양)와 GetRecipeSchematic(결과물·재료)을 읽습니다.
--   · 한 번에 R.CHUNK(40)개씩, 0.05초 간격으로 나눠 읽습니다(게임이 멈칫하지 않게).
--   · 재료표(schematic)는 바뀌지 않으므로 이번 접속에서 한 번만 읽습니다. 색·배움은 다시 읽을 때마다 갱신합니다.
--   · 제작할 때마다 목록 갱신이 오므로, 같은 전문기술·같은 숙련도면 R.MIN_GAP(10)초 안에는 다시 읽지 않습니다.
--   · 중간에 창을 닫거나, 다른 전문기술로 바꾸거나, 자료가 바뀌는 중이면 멈추고 예전 기록을 그대로 둡니다(끝까지 읽어야 바꿈).
--   저장
--     AzerothCompanionCraftDB.recipes[레시피] = { prof, name, out, qmin, qmax, gray, ups, cat, sla, reagents = { { 아이템, 개수 }, ... }, at }
--       (계정 공용. 선택 재료 칸 required=false는 넣지 않음)
--     chars[키].recipes[전문기술 키] = { learned = { [레시피] = true }, color = { [레시피] = 0~3 }, total, learnedN, rank, at }
--       color는 그때 숙련도(rank) 기준의 창 색입니다(Enum.TradeskillRelativeDifficulty: 0 주황, 1 노랑, 2 초록, 3 회색). 배운 레시피만.
--     items[아이템] = 이름 (C_Item.GetItemNameByID로 얻은 이름 기억)
--   게임 창의 필터·선택은 바꾸지 않습니다(읽기만).
local _, ns = ...
if not ns.AC then return end
local Safe, Num, Str, TSCall = ns.Safe, ns.Num, ns.Str, ns.TSCall

local R = {}
ns.Recipes = R
R.CHUNK = 40
R.DELAY = 0.05
R.MIN_GAP = 10

local function Tables()
  local db = ns.db or ns.InitDB()
  if type(db.recipes) ~= "table" then db.recipes = {} end
  if type(db.items) ~= "table" then db.items = {} end
  return db
end

-- 아이템 이름 ---------------------------------------------------------------------

local wanted = {}  -- 이름을 기다리는 아이템

function R.ItemName(id)
  if type(id) ~= "number" then return nil end
  local db = Tables()
  local CI = rawget(_G, "C_Item")
  if type(CI) == "table" and type(CI.GetItemNameByID) == "function" then
    local ok, name = pcall(CI.GetItemNameByID, id)
    name = ok and Str(name) or nil
    if name and name ~= "" then
      db.items[id] = name
      wanted[id] = nil
      return name
    end
    if not wanted[id] and type(CI.RequestLoadItemDataByID) == "function" then
      wanted[id] = true
      pcall(CI.RequestLoadItemDataByID, id)
    end
  end
  return db.items[id]
end

-- 이름이 도착하면 화면을 0.3초 뒤 한 번 갱신
local namesPending = false
local function OnItemLoaded(_, itemID)
  if type(itemID) ~= "number" or not wanted[itemID] then return end
  R.ItemName(itemID)
  if namesPending then return end
  namesPending = true
  local After = C_Timer and C_Timer.After
  local function run() namesPending = false ns.Changed("items") end
  if type(After) == "function" then After(0.3, run) else run() end
end
ns.On("ITEM_DATA_LOAD_RESULT", OnItemLoaded)
ns.On("GET_ITEM_INFO_RECEIVED", OnItemLoaded)

-- 레시피 하나 읽기 ------------------------------------------------------------------

-- (0.29.0) 쿨다운이 있는 레시피면 남은 초(0이면 지금은 쓸 수 있음), 없으면 nil
--   C_TradeSkillUI.GetRecipeCooldown → cooldown, isDayCooldown, charges, maxCharges
function R.Cooldown(id)
  local t = rawget(_G, "C_TradeSkillUI")
  local fn = type(t) == "table" and t.GetRecipeCooldown
  if type(fn) ~= "function" then return nil end
  local ok, cd, isDay, _, maxCharges = pcall(fn, id)
  if not ok then return nil end
  cd, maxCharges = Num(cd), Num(maxCharges)
  if (cd and cd > 0) or isDay == true or (maxCharges and maxCharges > 0) then return cd or 0 end
  return nil
end

-- (0.29.0) 필요한 것(작업대·도구 등) 이름 목록. 없으면 nil
--   C_TradeSkillUI.GetRecipeRequirements → { { name, met }, ... }
function R.Requirements(id)
  local t = rawget(_G, "C_TradeSkillUI")
  local fn = type(t) == "table" and t.GetRecipeRequirements
  if type(fn) ~= "function" then return nil end
  local ok, list = pcall(fn, id)
  if not ok or type(list) ~= "table" then return nil end
  local out = {}
  for _, q in ipairs(list) do
    local n = type(q) == "table" and Str(q.name)
    if n then out[#out + 1] = n end
  end
  return out[1] and out or nil
end

local schematicRead = {} -- 이번 접속에서 재료표를 읽은 레시피

-- → 레시피 표(재료표를 이번에 읽었으면 reagents 등 포함), 배움, 지금 색
function R.ReadOne(id, profKey)
  local info = TSCall("GetRecipeInfo", id)
  if type(info) ~= "table" then return nil end
  local name = Str(info.name)
  if not name then return nil end
  local r = {
    prof = profKey, name = name,
    gray = Num(info.maxTrivialLevel), ups = Num(info.numSkillUps),
    cat = Num(info.categoryID), sla = Num(info.skillLineAbilityID),
  }
  if info.isDummyRecipe == true then r.dummy = true end
  if info.isEnchantingRecipe == true then r.enchant = true end
  if info.isSalvageRecipe == true or info.isGatheringRecipe == true or info.isRecraft == true then r.special = true end
  local learned = info.learned == true
  local color = learned and Num(info.relativeDifficulty) or nil
  -- (0.29.0) 쿨다운·필요한 것(작업대·도구)을 게임에서 읽음. 한 번 본 값은 남김(Finish가 덮어쓰기만 하므로)
  local cd = R.Cooldown(id)
  if cd then r.cd, r.cdUntil = true, cd > 0 and (time() + cd) or nil end
  local req = R.Requirements(id)
  if req then r.req = req end

  local db = Tables()
  if not schematicRead[id] or not db.recipes[id] then
    local s = TSCall("GetRecipeSchematic", id, false)
    if type(s) == "table" then
      schematicRead[id] = true
      r.out = Num(s.outputItemID)
      r.qmin, r.qmax = Num(s.quantityMin), Num(s.quantityMax)
      local list = {}
      if type(s.reagentSlotSchematics) == "table" then
        for _, slot in ipairs(s.reagentSlotSchematics) do
          if type(slot) == "table" and slot.required ~= false then
            local first = type(slot.reagents) == "table" and slot.reagents[1]
            local item = type(first) == "table" and Num(first.itemID) or nil
            local n = Num(slot.quantityRequired)
            if item and n and n > 0 then list[#list + 1] = { item, n } end
          end
        end
      end
      r.reagents = list
    end
  end
  return r, learned, color
end

-- 나눠 읽기 ---------------------------------------------------------------------

local job          -- 지금 읽는 중인 것
local token = 0
local lastScan = {} -- [전문기술 키] = { at, rank }

local function WindowID()
  local w = ns.Scan and ns.Scan.ReadWindow()
  return w and w.id
end

local Step

local function Later(fn)
  local After = C_Timer and C_Timer.After
  if type(After) == "function" then After(R.DELAY, fn) else fn() end
end

local function Finish(j)
  job = nil
  local db = Tables()
  local now = time()
  local total, learnedN = 0, 0
  for _, id in ipairs(j.ids) do
    local r = j.got[id]
    if r then
      total = total + 1
      local old = db.recipes[id]
      if type(old) ~= "table" then old = {} db.recipes[id] = old end
      for k, v in pairs(r) do old[k] = v end
      old.at = now
      if j.learned[id] then learnedN = learnedN + 1 end
      if type(old.out) == "number" then R.ItemName(old.out) end
      if type(old.reagents) == "table" then
        for _, rg in ipairs(old.reagents) do R.ItemName(rg[1]) end
      end
    end
  end
  local rec = ns.Char()
  if type(rec.recipes) ~= "table" then rec.recipes = {} end
  rec.recipes[j.key] = { learned = j.learned, color = j.color, total = total, learnedN = learnedN, rank = j.rank, at = now }
  lastScan[j.key] = { at = now, rank = j.rank }
  ns.Changed("recipes")
  return true
end

Step = function(myToken)
  local j = job
  if not j or j.token ~= myToken then return end
  if not (ns.enabled and ns.tradeOpen) or TSCall("IsDataSourceChanging") == true or WindowID() ~= j.winID then
    job = nil -- 끝까지 못 읽었으므로 예전 기록 유지
    return
  end
  local last = math.min(#j.ids, j.i + R.CHUNK - 1)
  for k = j.i, last do
    local id = j.ids[k]
    local ok, r, learned, color = pcall(R.ReadOne, id, j.key)
    if ok and r then
      j.got[id] = r
      if learned then j.learned[id] = true end
      if color then j.color[id] = color end
    elseif not ok then
      ns.errors = ns.errors + 1
      ns.lastError = "레시피 " .. tostring(id) .. ": " .. tostring(r)
    end
  end
  j.i = last + 1
  if j.i > #j.ids then
    Finish(j)
  else
    Later(function() Safe("레시피 읽기", Step, myToken) end)
  end
end

-- 전문기술 창에서 레시피 읽기 시작. force면 시간 간격을 무시합니다.
function R.Start(key, w, force)
  if key == nil then return false, "no_key" end
  local winID = w and w.id or WindowID()
  if not winID then return false, "no_window" end
  if job and job.key == key and job.winID == winID then return false, "running" end
  local prev = lastScan[key]
  local rank = w and w.rank
  if not force and prev and prev.rank == rank and (time() - prev.at) < R.MIN_GAP then return false, "recent" end
  local raw = TSCall("GetAllRecipeIDs")
  if type(raw) ~= "table" then return false, "no_recipes" end
  local ids = {}
  for _, id in ipairs(raw) do
    id = Num(id)
    if id then ids[#ids + 1] = id end
  end
  if #ids == 0 then return false, "no_recipes" end
  token = token + 1
  job = { token = token, key = key, winID = winID, rank = rank, ids = ids, i = 1, got = {}, learned = {}, color = {} }
  Step(token)
  return true
end

function R.Busy() return job ~= nil end

-- 새 레시피를 배우면 바로 표시하고, 다음 창 읽기는 간격을 무시합니다.
ns.On("NEW_RECIPE_LEARNED", function(_, recipeID)
  local id = Num(recipeID)
  local db = Tables()
  local r = id and db.recipes[id]
  if not r then return end
  local rec = ns.Char()
  local set = type(rec.recipes) == "table" and rec.recipes[r.prof]
  if type(set) == "table" and type(set.learned) == "table" and not set.learned[id] then
    set.learned[id] = true
    set.learnedN = (set.learnedN or 0) + 1
  end
  lastScan[r.prof] = nil
  ns.Changed("recipes")
end)

ns.onDisable[#ns.onDisable + 1] = function() job = nil end

-- 화면용 ------------------------------------------------------------------------

-- 전문기술 하나의 요약: { total, learnedN, rank, at } 또는 nil
function R.Summary(key)
  local rec = ns.Char()
  local s = type(rec.recipes) == "table" and rec.recipes[key]
  if type(s) ~= "table" then return nil end
  return { total = s.total, learnedN = s.learnedN, rank = s.rank, at = s.at }
end

-- 레시피 목록. filter = "all" | "learned" | "unlearned"
--   → { { id, name, learned, color, gray, ups, out, outName, qmin, qmax, reagents = { { id, n, name }, ... } }, ... }
--   배운 것 먼저, 그다음 회색 시작 숙련도가 낮은 순, 이름순
function R.List(key, filter)
  local db = Tables()
  local rec = ns.Char()
  local s = type(rec.recipes) == "table" and rec.recipes[key]
  local learned = type(s) == "table" and type(s.learned) == "table" and s.learned or {}
  local colors = type(s) == "table" and type(s.color) == "table" and s.color or {}
  local out = {}
  for id, r in pairs(db.recipes) do
    if type(r) == "table" and r.prof == key and not r.dummy then
      local isL = learned[id] == true
      if filter == nil or filter == "all" or (filter == "learned" and isL) or (filter == "unlearned" and not isL) then
        local rg = {}
        for i, x in ipairs(type(r.reagents) == "table" and r.reagents or {}) do
          rg[i] = { id = x[1], n = x[2], name = db.items[x[1]] }
        end
        out[#out + 1] = {
          id = id, name = r.name, learned = isL, color = colors[id], gray = r.gray, ups = r.ups,
          out = r.out, outName = r.out and db.items[r.out], qmin = r.qmin, qmax = r.qmax, reagents = rg,
          cd = r.cd, cdUntil = r.cdUntil, req = r.req,
        }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.learned ~= b.learned then return a.learned end
    if (a.gray or 0) ~= (b.gray or 0) then return (a.gray or 0) < (b.gray or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return out
end
