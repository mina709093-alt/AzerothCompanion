-- 아이템 용도·보호 목록: AzerothCompanion.Items
--   "이 아이템은 어디에 쓰니 팔거나 버리지 마세요"를 애드온끼리 같이 알기 위한 표입니다.
--   예: 퀘스트 가이드가 퀘스트 아이템을, 제작 매니저가 재료를 표시하면 가방 정리·마력 추출 쪽이 보호합니다.
-- 저장: AzerothCompanionDB.tags[아이템 번호][owner] = { reason, qty, char(표시한 캐릭터), at(시각) }
-- 공개 함수
--   version = 1
--   Tag(itemID, owner, reason, qty)  → true 또는 false, 이유. 같은 owner가 다시 부르면 덮어씀. qty는 필요 수량(없으면 0)
--   Untag(itemID, owner)             → 지웠으면 true
--   Tags(itemID)                     → { { owner, reason, qty, char, at }, ... } owner 이름순 복사본
--   IsProtected(itemID)              → 표시가 하나라도 있으면 true
--   Need(itemID)                     → { need = 필요 합계, have = 이 캐릭터 보유, haveAll = 모든 캐릭터 보유, short = 모자란 수 }
-- 알림: ITEM_TAGS_CHANGED(아이템 번호)
local _, ns = ...
local AC = ns.AC
local IsSecret = ns.IsSecret

local I = { version = 1 }
AC.Items = I

local function ItemID(v)
  if IsSecret(v) then return nil end
  if type(v) == "string" then v = v:match("item:(%d+)") or v end
  v = tonumber(v)
  if v and v > 0 and v == math.floor(v) then return v end
  return nil
end

local function Store()
  return ns.db and ns.db.tags
end

function I.Tag(itemID, owner, reason, qty)
  local id = ItemID(itemID)
  local tags = Store()
  if not id then return false, "item" end
  if type(owner) ~= "string" or owner == "" then return false, "owner" end
  if not tags then return false, "not_ready" end
  qty = tonumber(qty) or 0
  if qty < 0 then qty = 0 end
  local t = tags[id]
  if type(t) ~= "table" then
    t = {}
    tags[id] = t
  end
  local char = AC.Character and AC.Character.MyKey() or nil
  t[owner] = { reason = type(reason) == "string" and reason or nil, qty = qty, char = char, at = time() }
  AC.Publish("ITEM_TAGS_CHANGED", id)
  return true
end

function I.Untag(itemID, owner)
  local id = ItemID(itemID)
  local tags = Store()
  local t = id and tags and tags[id]
  if type(t) ~= "table" or t[owner] == nil then return false end
  t[owner] = nil
  if next(t) == nil then tags[id] = nil end
  AC.Publish("ITEM_TAGS_CHANGED", id)
  return true
end

function I.Tags(itemID)
  local id = ItemID(itemID)
  local tags = Store()
  local t = id and tags and tags[id]
  local out = {}
  if type(t) ~= "table" then return out end
  for owner, e in pairs(t) do
    if type(e) == "table" then
      out[#out + 1] = { owner = owner, reason = e.reason, qty = e.qty or 0, char = e.char, at = e.at }
    end
  end
  table.sort(out, function(a, b) return a.owner < b.owner end)
  return out
end

function I.IsProtected(itemID)
  local id = ItemID(itemID)
  local tags = Store()
  local t = id and tags and tags[id]
  return type(t) == "table" and next(t) ~= nil
end

function I.Need(itemID)
  local id = ItemID(itemID)
  local need = 0
  for _, e in ipairs(I.Tags(id)) do need = need + (tonumber(e.qty) or 0) end
  local have, haveAll = 0, 0
  if id and AC.Character then
    local per, all = AC.Character.CountItem(id)
    local mine = per[AC.Character.MyKey()]
    have = mine and mine.total or 0
    haveAll = all or 0
  end
  local short = need - have
  if short < 0 then short = 0 end
  return { need = need, have = have, haveAll = haveAll, short = short }
end

-- /비서 상태 줄
ns.status[#ns.status + 1] = { order = 40, fn = function()
  local n = 0
  for _ in pairs(Store() or {}) do n = n + 1 end
  return { string.format("용도 표시한 아이템: %d개", n) }
end }

AC.Provide("Items", I)
