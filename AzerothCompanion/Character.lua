-- 캐릭터 기록: AzerothCompanion.Character
--   AzerothCompanionDB.chars["이름-서버"]에 캐릭터마다 기본 정보·장비·가방·은행·전문기술·특성을 남깁니다.
--   칸마다 seenAt(마지막으로 확인한 시각, time())이 있어서 "지금 값"과 "예전에 본 값"을 구분할 수 있습니다.
--   은행은 은행 창이 열려 있을 때만 읽습니다(닫힌 은행은 게임이 알려 주지 않음).
-- 공개 함수
--   version = 1
--   MyKey()                → "이름-서버"
--   GetCharacter(key)      → 그 캐릭터 기록 복사본 (key가 없으면 나) 또는 nil
--   ListCharacters()       → { { key, name, realm, class, level, race, faction, seenAt }, ... } 이름순
--   CountItem(itemID)      → { [key] = { bags, bank, equip, total, bankSeenAt } }, 모든 캐릭터 합계
-- 칸 모양
--   info        = { name, realm, class(직업 토큰), className, level, race, raceToken, faction, seenAt }
--   equip       = { items = { [슬롯] = { id, link } }, seenAt }
--   bags, bank  = { counts = { [아이템] = 개수 }, links = { [아이템] = 링크 }, slots = 칸 수, free = 빈칸 수, seenAt }
--   professions = { list = { { name, rank, max, skillLine }, ... }, source, seenAt }
--   spec        = { 결과 = LootAssistAPI.GetSpec() 복사본, seenAt }  (LootAssist가 없으면 칸 없음)
-- 알림: CHARACTER_CHANGED(칸 이름)
local _, ns = ...
local AC = ns.AC
local Copy, IsSecret, Safe = ns.Copy, ns.IsSecret, ns.Safe

local C = { version = 1 }
AC.Character = C

local function Clean(v)
  if v == nil or IsSecret(v) then return nil end
  return v
end

local function MyKey()
  local name = Clean(UnitName and UnitName("player")) or "?"
  local realm = Clean(GetRealmName and GetRealmName()) or ""
  return name .. "-" .. realm, name, realm
end
C.MyKey = MyKey

local function Record()
  local db = ns.db
  if not db then return nil end
  local key = MyKey()
  local rec = db.chars[key]
  if type(rec) ~= "table" then
    rec = {}
    db.chars[key] = rec
  end
  return rec
end

local function Changed(field)
  AC.Publish("CHARACTER_CHANGED", field)
end

-- 기본 정보 ---------------------------------------------------------------------

local function ScanInfo()
  local rec = Record()
  if not rec then return end
  local _, name, realm = MyKey()
  local className, classToken = UnitClass("player")
  local raceName, raceToken = UnitRace("player")
  local faction = UnitFactionGroup("player")
  rec.info = {
    name = name, realm = realm,
    class = Clean(classToken), className = Clean(className),
    level = Clean(UnitLevel("player")),
    race = Clean(raceName), raceToken = Clean(raceToken),
    faction = Clean(faction),
    seenAt = time(),
  }
  Changed("info")
end

-- 장비 --------------------------------------------------------------------------

local function IdOfLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function ScanEquip()
  local rec = Record()
  if not rec then return end
  local items = {}
  for slot = 0, 19 do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    link = ok and Clean(link) or nil
    local id
    if GetInventoryItemID then
      local ok2, v = pcall(GetInventoryItemID, "player", slot)
      id = ok2 and Clean(v) or nil
    end
    id = id or IdOfLink(link)
    if id then items[slot] = { id = id, link = link } end
  end
  rec.equip = { items = items, seenAt = time() }
  Changed("equip")
end

-- 가방과 은행 -------------------------------------------------------------------

local CT = C_Container
local function NumSlots(bag)
  local fn = (CT and CT.GetContainerNumSlots) or rawget(_G, "GetContainerNumSlots")
  if not fn then return 0 end
  local ok, n = pcall(fn, bag)
  n = ok and Clean(n) or nil
  return type(n) == "number" and n or 0
end

-- 칸 하나: 아이템 번호, 개수, 링크 (새 API C_Container → 예전 전역 함수)
local function SlotItem(bag, slot)
  local id, count, link
  if CT and CT.GetContainerItemInfo then
    local ok, info = pcall(CT.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then
      id, count, link = Clean(info.itemID), Clean(info.stackCount), Clean(info.hyperlink)
    end
  elseif rawget(_G, "GetContainerItemInfo") then
    local ok, _, c, _, _, _, _, l, _, _, i = pcall(GetContainerItemInfo, bag, slot)
    if ok then id, count, link = Clean(i), Clean(c), Clean(l) end
  end
  if not link then
    local fn = (CT and CT.GetContainerItemLink) or rawget(_G, "GetContainerItemLink")
    if fn then
      local ok, l = pcall(fn, bag, slot)
      link = ok and Clean(l) or nil
    end
  end
  if not id then
    local fn = (CT and CT.GetContainerItemID) or rawget(_G, "GetContainerItemID")
    if fn then
      local ok, v = pcall(fn, bag, slot)
      id = ok and Clean(v) or nil
    end
    id = id or IdOfLink(link)
  end
  if type(id) ~= "number" then return nil end
  if type(count) ~= "number" or count < 1 then count = 1 end
  return id, count, link
end

local function ScanContainers(bagList)
  local counts, links, slots, free = {}, {}, 0, 0
  for _, bag in ipairs(bagList) do
    local n = NumSlots(bag)
    slots = slots + n
    for s = 1, n do
      local id, count, link = SlotItem(bag, s)
      if id then
        counts[id] = (counts[id] or 0) + count
        if link and not links[id] then links[id] = link end
      else
        free = free + 1
      end
    end
  end
  return { counts = counts, links = links, slots = slots, free = free, seenAt = time() }
end

local NUM_BAGS = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
local BANK_MAIN = tonumber(rawget(_G, "BANK_CONTAINER")) or -1
local NUM_BANK_BAGS = tonumber(rawget(_G, "NUM_BANKBAGSLOTS")) or 7
-- 전문기술 가방(Forever: 보통 5번). 예전에는 은행 칸으로 잘못 보고 있었습니다. 이 칸이 없는 클라이언트면 0개.
local INV = type(rawget(_G, "Constants")) == "table" and Constants.InventoryConstants
local NUM_PROF = type(INV) == "table" and tonumber(INV.NumReagentBagSlots) or 0
C.BAGS, C.PROF_BAGS, C.BANK = {}, {}, { BANK_MAIN }
for b = 0, NUM_BAGS do C.BAGS[#C.BAGS + 1] = b end
for b = NUM_BAGS + 1, NUM_BAGS + NUM_PROF do C.PROF_BAGS[#C.PROF_BAGS + 1] = b end
for b = NUM_BAGS + NUM_PROF + 1, NUM_BAGS + NUM_BANK_BAGS do C.BANK[#C.BANK + 1] = b end

local bankOpen = false

local function ScanBags()
  local rec = Record()
  if not rec then return end
  local bags = ScanContainers(C.BAGS)
  -- 전문기술 가방은 개수만 더합니다(칸 수·빈칸은 아무 아이템이나 넣는 일반 가방만)
  local prof = ScanContainers(C.PROF_BAGS)
  for id, n in pairs(prof.counts) do
    bags.counts[id] = (bags.counts[id] or 0) + n
    bags.links[id] = bags.links[id] or prof.links[id]
  end
  rec.bags = bags
  Changed("bags")
end

local function ScanBank()
  if not bankOpen then return end
  local rec = Record()
  if not rec then return end
  rec.bank = ScanContainers(C.BANK)
  Changed("bank")
end

-- 전문기술 ----------------------------------------------------------------------

-- 예전 기술 목록에서 전문기술로 보는 머리줄 이름
local PROF_HEADERS = { ["전문 기술"] = true, ["보조 기술"] = true, ["Professions"] = true, ["Secondary Skills"] = true }
do
  local a, b = rawget(_G, "TRADE_SKILLS"), rawget(_G, "SECONDARY_SKILLS")
  if type(a) == "string" then PROF_HEADERS[a] = true end
  if type(b) == "string" then PROF_HEADERS[(b:gsub("[:：]%s*$", ""))] = true end
end

local function ReadProfessions()
  local list = {}
  -- 1) 새 방식: GetProfessions / GetProfessionInfo
  if GetProfessions and GetProfessionInfo then
    local ok, p1, p2, p3, p4, p5, p6 = pcall(GetProfessions)
    if ok then
      local idxs = { p1, p2, p3, p4, p5, p6 } -- 중간이 비어 있을 수 있음 (첫 전문기술 없음 등)
      for i = 1, 6 do
        local idx = idxs[i]
        local ok2, name, _, rank, maxRank, _, _, skillLine
        if idx then ok2, name, _, rank, maxRank, _, _, skillLine = pcall(GetProfessionInfo, idx) end
        if ok2 and Clean(name) and type(Clean(rank)) == "number" then
          list[#list + 1] = { name = name, rank = rank, max = Clean(maxRank), skillLine = Clean(skillLine) }
        end
      end
      if #list > 0 then return list, "GetProfessionInfo" end
    end
  end
  -- 2) 예전 방식: 기술 목록에서 "전문 기술"·"보조 기술" 머리줄 아래
  if GetNumSkillLines and GetSkillLineInfo then
    local ok, n = pcall(GetNumSkillLines)
    if ok and type(n) == "number" then
      local under = false
      for i = 1, n do
        local ok2, name, isHeader, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
        if ok2 and Clean(name) then
          if isHeader then
            under = PROF_HEADERS[name] == true
          elseif under and type(Clean(rank)) == "number" then
            list[#list + 1] = { name = name, rank = rank, max = Clean(maxRank) }
          end
        end
      end
      if #list > 0 then return list, "GetSkillLineInfo" end
    end
  end
  return list, nil
end

local function ScanProfessions()
  local rec = Record()
  if not rec then return end
  local list, source = ReadProfessions()
  rec.professions = { list = list, source = source, seenAt = time() }
  Changed("professions")
end

-- 특성 (LootAssist 공개 함수) ---------------------------------------------------

local function ScanSpec()
  local rec = Record()
  if not rec then return end
  local api = rawget(_G, "LootAssistAPI")
  if type(api) ~= "table" or type(api.version) ~= "number" or api.version < 1 or type(api.GetSpec) ~= "function" then return end
  local ok, spec = pcall(api.GetSpec)
  if not ok then return end
  rec.spec = type(spec) == "table" and Copy(spec) or {}
  rec.spec.seenAt = time()
  Changed("spec")
end

local SCAN = { info = ScanInfo, equip = ScanEquip, bags = ScanBags, bank = ScanBank, professions = ScanProfessions, spec = ScanSpec }
function C.Rescan(field)
  for k, fn in pairs(SCAN) do
    if field == nil or field == k then Safe("캐릭터 " .. k, fn) end
  end
end

-- 공개 함수 ---------------------------------------------------------------------

function C.GetCharacter(key)
  local db = ns.db
  if not db then return nil end
  return Copy(db.chars[key or MyKey()])
end

function C.ListCharacters()
  local out = {}
  local db = ns.db
  if not db then return out end
  for key, rec in pairs(db.chars) do
    if type(rec) == "table" then
      local info = type(rec.info) == "table" and rec.info or {}
      local last = 0
      for _, f in pairs(rec) do
        if type(f) == "table" and type(f.seenAt) == "number" and f.seenAt > last then last = f.seenAt end
      end
      out[#out + 1] = { key = key, name = info.name, realm = info.realm, class = info.class, level = info.level,
        race = info.race, faction = info.faction, seenAt = last > 0 and last or nil }
    end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end

function C.CountItem(itemID)
  local out, all = {}, 0
  itemID = tonumber(itemID)
  local db = ns.db
  if not (db and itemID) then return out, 0 end
  for key, rec in pairs(db.chars) do
    if type(rec) == "table" then
      local function In(f) return type(f) == "table" and type(f.counts) == "table" and f.counts[itemID] or 0 end
      local equip = 0
      if type(rec.equip) == "table" and type(rec.equip.items) == "table" then
        for _, it in pairs(rec.equip.items) do if it.id == itemID then equip = equip + 1 end end
      end
      local bags, bank = In(rec.bags), In(rec.bank)
      local total = bags + bank + equip
      if total > 0 then
        out[key] = { bags = bags, bank = bank, equip = equip, total = total,
          bankSeenAt = type(rec.bank) == "table" and rec.bank.seenAt or nil }
        all = all + total
      end
    end
  end
  return out, all
end

-- 이벤트 ------------------------------------------------------------------------

local f = CreateFrame("Frame")
local useDelayed = pcall(f.RegisterEvent, f, "BAG_UPDATE_DELAYED")
if not useDelayed then f:RegisterEvent("BAG_UPDATE") end
C._useDelayed = useDelayed -- 시험용
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED",
  "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "SKILL_LINES_CHANGED" }) do
  pcall(f.RegisterEvent, f, e)
end

-- 가방·은행은 바로 읽지 않고 묶어서 읽습니다: 첫 알림에서 0.5초를 재고, 그사이 온 알림은 한 번으로 합칩니다.
-- (줍기·팔기가 이어져도 0.5초에 한 번만 읽어서 프레임이 끊기지 않게 함. 읽기만 하고 가방은 바꾸지 않음)
local bagDirty, bankDirty, wait = false, false, 0
local BATCH = 0.5
C.BATCH = BATCH
local function Mark(bag, bank)
  if not (bagDirty or bankDirty) then wait = BATCH end
  if bag then bagDirty = true end
  if bank and bankOpen then bankDirty = true end
end
local function Flush()
  if bagDirty then bagDirty = false Safe("가방", ScanBags) end
  if bankDirty then bankDirty = false Safe("은행", ScanBank) end
end
f:SetScript("OnUpdate", function(_, elapsed)
  if not (bagDirty or bankDirty) then return end
  wait = wait - (type(elapsed) == "number" and elapsed or 0)
  if wait <= 0 then Safe("가방 묶음", Flush) end
end)

local function IsBankBag(bag)
  return bag == BANK_MAIN or (type(bag) == "number" and bag > NUM_BAGS + NUM_PROF and bag <= NUM_BAGS + NUM_BANK_BAGS)
end

local function OnEvent(event, arg1)
  if not ns.db then return end
  if event == "BAG_UPDATE_DELAYED" then
    Mark(true, true)
  elseif event == "BAG_UPDATE" then
    if IsBankBag(arg1) then Mark(false, true) else Mark(true, false) end
  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    ScanEquip()
  elseif event == "PLAYER_LEVEL_UP" then
    ScanInfo()
    if C_Timer and C_Timer.After then C_Timer.After(1, function() Safe("정보", ScanInfo) end) end -- 새 레벨이 늦게 들어올 때
  elseif event == "BANKFRAME_OPENED" then
    bankOpen = true
    ScanBank()
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
    bankDirty = false
  elseif event == "PLAYERBANKSLOTS_CHANGED" then
    Mark(false, true)
  elseif event == "SKILL_LINES_CHANGED" then
    ScanProfessions()
  elseif event == "PLAYER_ENTERING_WORLD" then
    ScanInfo()
    ScanEquip()
    Mark(true, false)
  end
end
-- 코어 오류가 게임이나 다른 애드온을 막지 않게 처리기 전체를 감쌉니다.
f:SetScript("OnEvent", function(_, event, arg1) Safe("캐릭터 " .. tostring(event), OnEvent, event, arg1) end)

ns.onLogin[#ns.onLogin + 1] = function()
  C.Rescan()
  -- 특성: LootAssist가 준비된 뒤 다시 읽고, 특성이 바뀌면 알려 달라고 합니다
  if C_Timer and C_Timer.After then C_Timer.After(3, function() Safe("특성", ScanSpec) end) end
  local api = rawget(_G, "LootAssistAPI")
  if type(api) == "table" and type(api.version) == "number" and api.version >= 1 and type(api.OnChange) == "function" then
    pcall(api.OnChange, function(why) if why == "spec" then Safe("특성", ScanSpec) end end)
  end
end

-- /비서 상태 줄
local FIELDS = { { "equip", "장비" }, { "bags", "가방" }, { "bank", "은행" }, { "professions", "전문기술" }, { "spec", "특성" } }
ns.status[#ns.status + 1] = { order = 20, fn = function()
  local list = C.ListCharacters()
  local lines = { string.format("저장된 캐릭터: %d명", #list) }
  local rec = ns.db and ns.db.chars[MyKey()]
  if type(rec) == "table" then
    local parts = {}
    for _, p in ipairs(FIELDS) do
      local fld = rec[p[1]]
      local at = type(fld) == "table" and fld.seenAt
      parts[#parts + 1] = p[2] .. " " .. (at and date("%m/%d %H:%M", at) or "기록 없음")
    end
    lines[#lines + 1] = "  마지막 확인: " .. table.concat(parts, ", ")
  end
  return lines
end }

AC.Provide("Character", C)
