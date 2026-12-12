-- 상인 창 제작법 기록 (고도화 4단계)
--   상인 창을 열면 그 상인이 파는 제작법 아이템(아이템 분류 9)만 기억합니다. 게임에서 직접 본 것이라 신뢰도 A입니다.
--   재료·직업용품 상인 기록은 ReagentSource가 하므로 여기서는 제작법 아이템만 봅니다(겹치지 않게).
--   상인 위치 = 상인 창을 연 순간의 내 위치(상급자 기록과 같은 방식, Trainer.Place).
--   제작법 아이템 이름("도안: 녹색 가죽 허리띠")에서 앞말을 뺀 것을 recipe로 남겨 레시피 이름과 맞춥니다.
--   저장: vendors[NPC 번호 또는 "name:이름"] = { name, npc, map, x, y, mapName, faction, seenAt,
--           items = { [제작법 아이템] = { name, recipe, cost } } } (계정 공용)
--   게임 상인 창은 읽기만 합니다(사기·되팔기 함수 안 부름).
local _, ns = ...
if not ns.AC then return end
local Num, Str, Safe = ns.Num, ns.Str, ns.Safe

local MC = {}
ns.Merchant = MC
MC.DELAY = 0.3
MC.RECIPE_CLASS = 9

local function Vendors()
  local db = ns.db or ns.InitDB()
  if type(db.vendors) ~= "table" then db.vendors = {} end
  return db.vendors
end
MC.All = Vendors

local function G(name) return rawget(_G, name) end

local function Try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  table.remove(r, 1)
  for i = 1, #r do if ns.IsSecret(r[i]) then r[i] = nil end end
  return unpack(r)
end

-- 제작법 아이템인지: 분류 번호(C_Item.GetItemInfoInstant 6번째)가 9, 또는 제작법 자료(Data/RecipeSources.lua)에 있음
function MC.IsRecipeItem(itemID)
  itemID = Num(itemID)
  if not itemID then return false end
  local d = ns.RecipeSourceData
  if type(d) == "table" and type(d.items) == "table" and d.items[itemID] then return true end
  local CI = G("C_Item")
  local inst = (CI and CI.GetItemInfoInstant) or G("GetItemInfoInstant")
  if inst then
    local classID = select(6, Try(inst, itemID))
    return Num(classID) == MC.RECIPE_CLASS
  end
  return false
end

-- "도안: 녹색 가죽 허리띠" → "녹색 가죽 허리띠"
function MC.RecipeName(itemName)
  itemName = Str(itemName)
  if not itemName then return nil end
  return itemName:match("^[^:]-:%s*(.+)$")
end

local function Price(i)
  local CMF = G("C_MerchantFrame")
  if CMF and CMF.GetItemInfo then
    local info = Try(CMF.GetItemInfo, i)
    if type(info) == "table" then return Num(info.price) end
  end
  local _, _, price = Try(G("GetMerchantItemInfo"), i)
  return Num(price)
end

-- 상인 창 읽기 → 기록, 키 또는 nil, 이유
function MC.Read()
  local n = Num(Try(G("GetMerchantNumItems")))
  if not n or n <= 0 then return nil, "no_items" end
  local items, count = {}, 0
  for i = 1, n do
    local link = Str(Try(G("GetMerchantItemLink"), i))
    local itemID = link and tonumber(link:match("item:(%d+)"))
    if itemID and MC.IsRecipeItem(itemID) then
      local name = link:match("%[(.-)%]") or (ns.Recipes and ns.Recipes.ItemName(itemID))
      items[itemID] = { name = name, recipe = MC.RecipeName(name), cost = Price(i) }
      count = count + 1
    end
  end
  if count == 0 then return nil, "no_recipes" end
  local npcName = Str(Try(G("UnitName"), "npc"))
  local id = ns.Trainer and ns.Trainer.NpcID(Try(G("UnitGUID"), "npc"))
  local key = id or (npcName and ("name:" .. npcName)) or nil
  if not key then return nil, "no_npc" end
  local rec = { name = npcName, npc = id, items = items, n = count, seenAt = time() }
  local pl = ns.Trainer and ns.Trainer.Place and ns.Trainer.Place()
  if pl then rec.map, rec.x, rec.y, rec.mapName = pl.map, pl.x, pl.y, pl.mapName end
  rec.faction = Str(Try(G("UnitFactionGroup"), "player"))
  return rec, key
end

function MC.Save()
  local rec, key = MC.Read()
  if not rec then return false, key end
  Vendors()[key] = rec
  ns.Changed("vendors")
  return true, key
end

local pending = false
local function SaveSoon()
  if pending then return end
  pending = true
  local After = C_Timer and C_Timer.After
  local function run()
    pending = false
    if ns.enabled and MC.open then Safe("상인 기록", MC.Save) end
  end
  if type(After) == "function" then After(MC.DELAY, run) else run() end
end

MC.open = false
ns.On("MERCHANT_SHOW", function() MC.open = true SaveSoon() end)
ns.On("MERCHANT_UPDATE", function() if MC.open then SaveSoon() end end)
ns.On("MERCHANT_CLOSED", function() MC.open = false end)

-- 이 제작법 아이템들 또는 이 레시피 이름을 파는 본 상인: { { key, vendor, itemID, cost } } (최근에 본 것 먼저)
function MC.ForRecipe(itemIDs, recipeName)
  local want = {}
  for _, rid in ipairs(itemIDs or {}) do want[rid] = true end
  local out = {}
  for key, v in pairs(Vendors()) do
    if type(v) == "table" and type(v.items) == "table" then
      for itemID, it in pairs(v.items) do
        if want[itemID] or (recipeName and type(it) == "table" and it.recipe == recipeName) then
          out[#out + 1] = { key = key, vendor = v, itemID = itemID, cost = type(it) == "table" and it.cost or nil }
          break
        end
      end
    end
  end
  table.sort(out, function(a, b) return (a.vendor.seenAt or 0) > (b.vendor.seenAt or 0) end)
  return out
end
