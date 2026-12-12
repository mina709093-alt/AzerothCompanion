-- (0.20.0) 재료 가격: Auctionator가 있으면 그 공개 함수(Auctionator.API.v1)를 실행 중에 읽기만 합니다.
--   · 경매장 가격(마지막으로 훑은 값, 개당)과 Auctionator가 상인 창에서 기록한 상점 구매가(개당, 무제한 판매만)를 봅니다.
--   · 둘 다 알면 싼 쪽을 씁니다. 모르면 "확인 불가"로 세고 추측하지 않습니다.
--   · Auctionator가 없거나 함수가 없으면 아무것도 보여 주지 않습니다(가격 칸만 빠짐). 모든 호출은 pcall.
--   · 저장 자료는 만들지 않습니다.
local _, ns = ...
if not ns.AC then return end
local Num = ns.Num

local Pr = {}
ns.Price = Pr
Pr.CALLER = "AzerothCompanion_Crafting"   -- Auctionator가 요구하는 호출자 이름(애드온 이름)
Pr.OLD_DAYS = 7                            -- 경매가가 이보다 오래되면 "오래된 가격"

local function V1()
  local a = rawget(_G, "Auctionator")
  local api = type(a) == "table" and type(a.API) == "table" and a.API.v1
  if type(api) ~= "table" or type(api.GetAuctionPriceByItemID) ~= "function" then return nil end
  return api
end

local function Call(api, fn, itemID)
  if type(api[fn]) ~= "function" then return nil end
  local ok, v = pcall(api[fn], Pr.CALLER, itemID)
  if not ok then return nil end
  v = Num(v)
  if v and v > 0 then return v end
  return nil
end

function Pr.Available() return V1() ~= nil end

-- 개당 가격 → copper, 출처("ah" 경매장 | "vendor" 상점), 경매가 나이(일, 모르면 nil). 모르면 nil
function Pr.Unit(itemID)
  itemID = Num(itemID)
  local api = itemID and V1()
  if not api then return nil end
  local ah = Call(api, "GetAuctionPriceByItemID", itemID)
  local vendor = Call(api, "GetVendorPriceByItemID", itemID)
  if vendor and (not ah or vendor <= ah) then return vendor, "vendor", nil end
  if ah then
    local age = api.GetAuctionAgeByItemID and Num(select(2, pcall(api.GetAuctionAgeByItemID, Pr.CALLER, itemID)))
    return ah, "ah", age
  end
  return nil
end

-- (0.29.0) 되팔 때 개당 값 → copper, 출처("ah" | "vendor"). 모르면 nil
--   경매장: 시세 × 0.95(수수료) × Pr.SELL_TRUST(다 팔린다는 보장이 없어 절반만), 상점: 상인 판매가(GetItemInfo 11번째)
--   둘 중 큰 쪽. 오래된 경매가(Pr.OLD_DAYS 넘음)는 쓰지 않습니다.
Pr.SELL_TRUST = 0.5
local function VendorSell(itemID)
  local f = (type(C_Item) == "table" and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(function() return select(11, f(itemID)) end)
  v = ok and Num(v) or nil
  if v and v > 0 then return v end
  return nil
end
function Pr.SellValue(itemID)
  itemID = Num(itemID)
  if not itemID then return nil end
  local best, src
  local api = V1()
  if api then
    local ah = Call(api, "GetAuctionPriceByItemID", itemID)
    local age = ah and api.GetAuctionAgeByItemID and Num(select(2, pcall(api.GetAuctionAgeByItemID, Pr.CALLER, itemID)))
    if ah and not (age and age > Pr.OLD_DAYS) then best, src = ah * 0.95 * Pr.SELL_TRUST, "ah" end
  end
  local v = VendorSell(itemID)
  if v and (not best or v > best) then best, src = v, "vendor" end
  if best then return math.floor(best), src end
  return nil
end

-- 재료 줄 목록(id, short)의 부족분 예상 비용
--   → { total(copper), known(가격 아는 종류 수), unknown(모르는 종류 수), ah, vendor(출처별 종류 수), old(오래된 경매가 수) }
--   Auctionator가 없으면 nil
function Pr.Cost(rows)
  if not Pr.Available() then return nil end
  local o = { total = 0, known = 0, unknown = 0, ah = 0, vendor = 0, old = 0 }
  for _, r in ipairs(rows or {}) do
    local short = Num(r.short) or 0
    if short > 0 then
      local p, src, age = Pr.Unit(r.id)
      if p then
        o.total = o.total + p * short
        o.known = o.known + 1
        o[src] = o[src] + 1
        if src == "ah" and (not age or age > Pr.OLD_DAYS) then o.old = o.old + 1 end
      else
        o.unknown = o.unknown + 1
      end
    end
  end
  return o
end

-- 짧은 돈 글: 1골드 이상이면 코퍼는 뺌. "1골드 20실버", "35실버 2코퍼", "0코퍼"
function Pr.Money(copper)
  copper = math.floor((Num(copper) or 0) + 0.5)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "골드" end
  if s > 0 then parts[#parts + 1] = s .. "실버" end
  if g == 0 and (c > 0 or #parts == 0) then parts[#parts + 1] = c .. "코퍼" end
  return table.concat(parts, " ")
end

-- 한 재료 부족분 글: "약 60실버(경매)" · 모르면 nil
function Pr.ShortText(itemID, short)
  short = Num(short) or 0
  if short <= 0 then return nil end
  local p, src = Pr.Unit(itemID)
  if not p then return nil end
  return string.format("약 %s(%s)", Pr.Money(p * short), src == "vendor" and "상점" or "경매")
end

-- 합계 글: "부족분 예상 1골드 20실버(확인 불가 1종 · 오래된 경매가 1종)" · 부족이 없거나 Auctionator가 없으면 nil
function Pr.CostText(rows)
  local c = Pr.Cost(rows)
  if not c or c.known + c.unknown == 0 then return nil end
  if c.known == 0 then return "부족분 가격 확인 불가(경매장을 한 번 훑어 주세요)" end
  local tail = {}
  if c.unknown > 0 then tail[#tail + 1] = "확인 불가 " .. c.unknown .. "종" end
  if c.old > 0 then tail[#tail + 1] = "오래된 경매가 " .. c.old .. "종" end
  return "부족분 예상 " .. Pr.Money(c.total) .. (#tail > 0 and ("(" .. table.concat(tail, " · ") .. ")") or "")
end

-- (0.28.0, 5단계) Auctionator 쇼핑 목록 만들기 (Auctionator.API.v1.CreateShoppingList + ConvertToSearchString)
--   경매장 밖에서도 만들 수 있고, 같은 이름 목록이 있으면 Auctionator가 지우고 다시 만듭니다.
--   이름에 ; ^ " 가 있으면 Auctionator가 오류를 내므로 뺍니다. rows = { { name, n } } → true, 넣은 수 / false, 이유
function Pr.ShoppingAvailable()
  local api = V1()
  return api ~= nil and type(api.CreateShoppingList) == "function" and type(api.ConvertToSearchString) == "function"
end

local function Clean(name)
  if type(name) ~= "string" then return nil end
  name = name:gsub('[;%^"]', ""):match("^%s*(.-)%s*$")
  if name == "" or name:find("^아이템 #") then return nil end
  return name
end

function Pr.MakeShoppingList(listName, rows)
  if not Pr.ShoppingAvailable() then return false, "Auctionator가 없거나 쇼핑 목록 기능이 없습니다" end
  local api = V1()
  local terms = {}
  for _, r in ipairs(rows or {}) do
    local name = Clean(r.name)
    local n = Num(r.n)
    if name and n and n > 0 then
      local ok, str = pcall(api.ConvertToSearchString, Pr.CALLER, { searchString = name, isExact = true, quantity = math.floor(n) })
      if ok and type(str) == "string" then terms[#terms + 1] = str end
    end
  end
  if #terms == 0 then return false, "살 재료가 없습니다" end
  local ok, err = pcall(api.CreateShoppingList, Pr.CALLER, Clean(listName) or "상수팩", terms)
  if not ok then return false, tostring(err) end
  return true, #terms
end

