-- (0.2.0) [지금 할 일] 자료: 여러 모듈이 내놓은 정보를 묶음 5개로 모음 (읽기만, 화면 코드 없음)
--   지금 퀘스트   : 코어 서비스 "Quest"(KQuestGuide) Steps(3)
--   장비 퀘스트   : LootAssistAPI.BiSList("pre") 칸별 다음 목표 중 퀘스트 보상
--   지금 제작     : 코어 서비스 "Crafting" Goals()·Plan() + BiSList("pre")의 안 배운 제작품
--   던전·노릴 것  : BiSList("pre") 다음 목표 중 던전 보스 드롭(던전별)
--   최종 목표     : BiSList("final") 못 채운 칸의 다음 목표
--   묶음 = { key, title, lines = { { text, itemID } }, empty = 비었을 때 이유, go = 이동할 화면 }
--   자동으로 하는 것은 없습니다(안내 시작·목표 바꾸기 없음). 모르는 값은 쓰지 않습니다.
local _, ns = ...
if not ns.AC then return end
local G = ns.Gear

local N = {}
ns.Now = N
N.MAX = 3
N.KIND = { accept = "수락", turnin = "제출", doing = "수행", travel = "이동" }
-- (0.3.0) 줄을 누르면 열 곳 (UI.Go): view = 상황 비서 화면, kqg = /kqg 하위 명령(frame이 열려 있으면 안 부름), slash = 다른 명령
N.CLICK = {
  quest = { kqg = "", frame = "KQGFrame", label = "퀘스트 길잡이 창" },
  gear = { view = "gear", label = "[장비] 화면" },
  craft = { slash = "AZEROTHCOMPANIONCRAFT", label = "제작 비서 창(열기·닫기)" },
}

-- 정수로(숫자가 아니거나 비밀값이면 nil). %d에 넣기 전에 씀
local function int(v)
  v = tonumber(ns.Num(v) or (type(v) == "string" and ns.Str(v)) or nil)
  return v and math.floor(v) or nil
end
N.Int = int

local function mapName(id)
  local CM = rawget(_G, "C_Map")
  if not (id and CM and type(CM.GetMapInfo) == "function") then return nil end
  local ok, info = pcall(CM.GetMapInfo, id)
  return ok and type(info) == "table" and ns.Str(info.name) or nil
end

-- 던전 이름: 인스턴스 번호로 게임 지역 이름(KQuestGuide Dungeon.lua와 같은 방법), 못 받으면 nil(→ 자료의 키)
function N.DungeonName(instance)
  local f = rawget(_G, "GetRealZoneText")
  if not (ns.Num(instance) and type(f) == "function") then return nil end
  local ok, n = pcall(f, instance)
  n = ok and ns.Str(n)
  if n and n ~= "" then return n end
  return nil
end

-- 지금 퀘스트 ---------------------------------------------------------------------
function N.Quests()
  local out = { key = "quest", title = "지금 퀘스트", lines = {}, click = N.CLICK.quest }
  local Q = ns.Service("Quest")
  if not (Q and type(Q.Steps) == "function") then
    out.empty = "퀘스트 길잡이(KQuestGuide)가 없거나 아직 연결되지 않았습니다."
    return out
  end
  local ok, steps = pcall(Q.Steps, N.MAX)
  if not ok or type(steps) ~= "table" or #steps == 0 then
    out.empty = "지금 안내할 단계가 없습니다."
    return out
  end
  for _, s in ipairs(steps) do
    if type(s) == "table" then
      local name = ns.Str(s.name) or "이름 모름"
      if type(s.quests) == "table" and #s.quests > 1 then name = name .. (" 외 %d개"):format(#s.quests - 1) end
      local where = {}
      if ns.Str(s.npc) and s.npc ~= "" then where[#where + 1] = s.npc end
      local m = mapName(ns.Num(s.map))
      if m then where[#where + 1] = m end
      local t = ("[%s] %s"):format(N.KIND[s.kind] or "이동", name)
      if #where > 0 then t = t .. " |cffa8a8a8· " .. table.concat(where, ", ") .. "|r" end
      out.lines[#out.lines + 1] = { text = t, why = ("길잡이 동선의 %d번째 단계입니다."):format(#out.lines + 1) }
    end
  end
  return out
end

-- BiS 목록 도우미 -----------------------------------------------------------------
-- 칸별 다음 목표(못 채운 칸만): { { row, item } } (칸 순서)
local function targets(list)
  local out = {}
  for _, row in ipairs((list and list.groups) or {}) do
    if row.target and (row.secured or 0) < (row.need or 1) then
      for _, it in ipairs(row.items or {}) do
        if it.id == row.target then out[#out + 1] = { row = row, item = it } break end
      end
    end
  end
  return out
end
N.Targets = targets

local function firstPath(item, kind)
  for _, p in ipairs((item and item.paths) or {}) do
    if p.type == kind then return p end
  end
  return nil
end

local function slotItem(t)
  return ("%s %s %s"):format(ns.Str(t.row.label) or "?", G.RankBadge(t.item.rank), G.Colored(t.item.id, t.item.name, t.item.quality))
end

-- (0.3.0) 이유 한 줄: "지금 구간 BiS 손 1위 · 퀘스트 보상" (줄 툴팁에 씀)
function N.BisWhy(t, tier, how)
  local rank = int(t.item and t.item.rank)
  local s = ("%s BiS %s %s"):format(tier, ns.Str(t.row and t.row.label) or "?", rank and (rank .. "위") or "후보")
  if how then s = s .. " · " .. how end
  return s .. "."
end

-- BiS 목록을 못 쓰면 이유 글
local function bisWhy(list, why)
  if not list then return G.WHY_TEXT[why] or tostring(why) end
  if not list.ready then
    local blocked = ns.Auto and ns.Auto.On() and ns.Auto.Blocked(list.tier)
    if blocked then return blocked end
    if ns.Auto and ns.Auto.On() then
      return ("%s BiS를 계산하는 중입니다(자동 계산). 잠시 뒤 채워집니다. 전투 중에는 쉽니다."):format(list.label or "")
    end
    return ("%s BiS를 아직 계산하지 않았습니다. [장비]에서 [%s] 탭을 고르고 [계산]을 누르세요.")
      :format(list.label or "", list.tier == "pre" and "지금 구간" or "공격대 전")
  end
  return nil
end

-- 장비 퀘스트 ---------------------------------------------------------------------
function N.GearQuests(pre, why)
  local out = { key = "gearquest", title = "장비 퀘스트 (지금 구간 BiS)", lines = {}, go = "gear", click = N.CLICK.gear }
  out.empty = bisWhy(pre, why)
  if out.empty then return out end
  local found = {}
  for _, t in ipairs(targets(pre)) do
    local p = firstPath(t.item, "quest")
    if p and p.done ~= true then found[#found + 1] = { t = t, p = p, lvl = int(p.level) or 999 } end
  end
  table.sort(found, function(a, b)
    if a.lvl ~= b.lvl then return a.lvl < b.lvl end
    return (a.t.item.id or 0) < (b.t.item.id or 0)
  end)
  for i = 1, math.min(N.MAX, #found) do
    local f = found[i]
    local q = ("%s [%s]"):format(ns.Str(f.p.name) or "이름 모름", tostring(f.p.quest or "?"))
    if int(f.p.level) then q = q .. (" %d레벨"):format(int(f.p.level)) end
    out.lines[#out.lines + 1] = { text = q .. " → " .. slotItem(f.t), itemID = f.t.item.id, why = N.BisWhy(f.t, "지금 구간", "퀘스트 보상"),
      short = (ns.Str(f.p.name) or "퀘스트") .. " → " .. G.Colored(f.t.item.id, f.t.item.name, f.t.item.quality) }
  end
  if #found > N.MAX then out.more = #found - N.MAX end
  if #out.lines == 0 then out.empty = "지금 구간 다음 목표 중 퀘스트 보상이 없습니다." end
  return out
end

-- 던전·노릴 아이템 -----------------------------------------------------------------
function N.Dungeons(pre, why)
  local out = { key = "dungeon", title = "던전과 노릴 아이템 (지금 구간 BiS)", lines = {}, go = "gear", click = N.CLICK.gear }
  out.empty = bisWhy(pre, why)
  if out.empty then return out end
  local by, order = {}, {}
  for _, t in ipairs(targets(pre)) do
    local p = firstPath(t.item, "boss")
    if p and p.dungeon then
      local d = by[p.dungeon]
      if not d then
        d = { key = p.dungeon, levels = p.levels, instance = p.instance, list = {} }
        by[p.dungeon] = d
        order[#order + 1] = d
      end
      d.list[#d.list + 1] = { t = t, p = p }
    end
  end
  table.sort(order, function(a, b)
    local la = type(a.levels) == "table" and tonumber(a.levels[1]) or 999
    local lb = type(b.levels) == "table" and tonumber(b.levels[1]) or 999
    if la ~= lb then return la < lb end
    return tostring(a.key) < tostring(b.key)
  end)
  for i = 1, math.min(N.MAX, #order) do
    local d = order[i]
    local head = N.DungeonName(d.instance) or tostring(d.key)
    local lv = type(d.levels) == "table" and d.levels or nil
    local lo = lv and int(lv[1])
    if lo then
      local hi = int(lv[#lv])
      head = head .. ((hi and hi ~= lo) and (" (%d~%d)"):format(lo, hi) or (" (%d)"):format(lo))
    end
    local f = d.list[1]
    local t = ("%s: %s → %s"):format(head, ns.Str(f.p.boss) or "보스 모름", slotItem(f.t))
    if #d.list > 1 then t = t .. (" |cffa8a8a8외 %d개|r"):format(#d.list - 1) end
    out.lines[#out.lines + 1] = { text = t, itemID = f.t.item.id,
      short = (N.DungeonName(d.instance) or tostring(d.key)) .. " · " .. G.Colored(f.t.item.id, f.t.item.name, f.t.item.quality),
      why = N.BisWhy(f.t, "지금 구간", (ns.Str(f.p.boss) or "보스") .. " 드롭") .. (#d.list > 1 and (" 이 던전에서 노릴 목표가 %d개 더 있습니다."):format(#d.list - 1) or "") }
  end
  if #order > N.MAX then out.more = #order - N.MAX end
  if #out.lines == 0 then out.empty = "지금 구간 다음 목표 중 던전 드롭이 없습니다." end
  return out
end

-- 지금 제작 -----------------------------------------------------------------------
-- 제작 비서가 켜져 있는지(오류면 꺼진 것으로)
function N.CraftOn(CR)
  local ok, on = pcall(CR.Enabled)
  return ok and on and true or false
end

function N.Crafts(pre)
  local out = { key = "craft", title = "지금 제작", lines = {}, click = N.CLICK.craft }
  local CR = ns.Service("Crafting")
  local why
  if not CR then
    why = "제작 비서가 없습니다."
  elseif type(CR.Enabled) == "function" and not N.CraftOn(CR) then
    why = "제작 비서가 꺼져 있습니다."
  else
    local okG, goals = pcall(CR.Goals)
    for _, g in ipairs((okG and type(goals) == "table") and goals or {}) do
      if #out.lines >= N.MAX then break end
      if not g.done then
        local t = ("%s %s/%s → 목표 %s"):format(ns.Str(g.name) or "?", tostring(g.rank or "?"), tostring(g.max or "?"),
          tostring(g.target or "?"))
        local okP, plan = pcall(CR.Plan, g.key)
        local s = okP and type(plan) == "table" and type(plan.steps) == "table" and plan.steps[1]
        if s then
          t = t .. (" · 다음: %s"):format(ns.Str(s.name) or "?")
          if int(s.crafts) then t = t .. (" 약 %d회"):format(int(s.crafts)) end
          if s.learned == false then t = t .. " (먼저 배워야 함)" end
        end
        out.lines[#out.lines + 1] = { text = t, why = ("제작 목표: 숙련 %s까지 올립니다. 다음 단계는 제작 비서 계획에서 가져왔습니다."):format(tostring(g.target or "?")) }
      end
    end
  end
  -- (0.10.0) 지금 바로 만들 수 있는 BiS(배운 레시피 + 재료 있음, 전리품 도우미 0.25.0 + 제작 비서 0.31.0)를 맨 앞에
  if pre and pre.ready then
    local first = {}
    for _, t in ipairs(targets(pre)) do
      local p = firstPath(t.item, "craft")
      if p and p.makeable then
        first[#first + 1] = { text = ("|cff8fd3c1바로 제작|r %s · %s 재료 있음"):format(slotItem(t), ns.Str(p.profName) or "?"),
          itemID = t.item.id, why = N.BisWhy(t, "지금 구간", "배운 레시피이고 재료가 가방·은행에 있음") }
      end
    end
    for i = #first, 1, -1 do table.insert(out.lines, 1, first[i]) end
    while #out.lines > N.MAX do table.remove(out.lines) end
  end
  -- 안 배운 BiS 제작품(제작 비서 자료가 경로를 줄 때만)
  if pre and pre.ready then
    for _, t in ipairs(targets(pre)) do
      if #out.lines >= N.MAX then break end
      local p = firstPath(t.item, "craft")
      if p and not p.learned and p.hasProf ~= false then
        local need = int(p.learn) and ("숙련 %d에 배움"):format(int(p.learn)) or "배우는 숙련: 자료에 없음"
        if int(p.need) and int(p.need) > 0 then need = need .. (" · %d 남음"):format(int(p.need)) end
        local line = ("%s → 제작: %s %s"):format(slotItem(t), ns.Str(p.profName) or "?", need)
        if ns.Str(p.source) then line = line .. " |cffa8a8a8· " .. p.source .. "|r" end
        out.lines[#out.lines + 1] = { text = line,
          itemID = t.item.id, why = N.BisWhy(t, "지금 구간", "직접 만들 수 있는 제작품") }
      end
    end
  end
  if #out.lines == 0 then out.empty = why or "제작 목표가 없습니다(/제작에서 목표를 정합니다)." end
  return out
end

-- 최종 목표 -----------------------------------------------------------------------
function N.Final(fin, why)
  local out = { key = "final", title = "최종 목표 (공격대 전 BiS)", lines = {}, go = "gear", click = N.CLICK.gear }
  out.empty = bisWhy(fin, why)
  if out.empty then return out end
  local all = targets(fin)
  for i = 1, math.min(N.MAX, #all) do
    local t = all[i]
    local p = t.item.paths and t.item.paths[1]
    local line = slotItem(t)
    if p and p.text then line = line .. " |cffa8a8a8· " .. p.text .. "|r" end
    out.lines[#out.lines + 1] = { text = line, itemID = t.item.id, why = N.BisWhy(t, "공격대 전", "최종 목표") }
  end
  if #all > N.MAX then out.more = #all - N.MAX end
  if #out.lines == 0 then
    out.empty = ("BiS 확보 %d / 칸 %d개 — 모든 칸을 채웠습니다."):format(int(fin.secured) or 0, int(fin.need) or 0)
  end
  return out
end

-- 묶음 5개(화면 순서). (0.9.2) max = 묶음마다 줄 수(카드 페이지는 더 많이, 없으면 N.MAX)
function N.All(max)
  local old = N.MAX
  if type(max) == "number" and max >= 1 then N.MAX = math.floor(max) end
  local ok, res = pcall(function()
    local pre, whyP = G.List("pre")
    local fin, whyF = G.List("final")
    return {
      N.Quests(),
      N.GearQuests(pre, whyP),
      N.Crafts(pre),
      N.Dungeons(pre, whyP),
      N.Final(fin, whyF),
    }
  end)
  N.MAX = old
  if not ok then error(res, 0) end
  return res
end
