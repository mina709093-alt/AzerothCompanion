-- [장비] 화면 자료: 전리품 도우미 BiS 목표를 화면 줄로 바꿈 (읽기만, 화면 코드 없음)
--   자료 출처: 코어 서비스 "Loot"(= LootAssistAPI), 없으면 rawget(_G, "LootAssistAPI"). BiSList가 있어야 함(LootAssist 0.18.0).
--   계산은 사용자가 [계산]을 누를 때만 BiSStart로 겁니다. 모르는 값은 비워 두고 "자료 없음"으로 보입니다.
local _, ns = ...
if not ns.AC then return end

local G = {}
ns.Gear = G

G.TIERS = { { "final", "공격대 전" }, { "raid", "공격대" }, { "pre", "지금 구간" } }
G.TIER_OK = { final = true, raid = true, pre = true }

-- 경로 종류 표시: 글자와 색 (퀘스트 노랑, 던전 보라, 제작 주황)
G.PATH_TAG = {
  quest = { "퀘", "ffd100" },
  boss = { "던", "a335ee" },
  craft = { "제", "ff9a1f" },
}

-- 순위 배지 색: 1위 금색, 2위 은색, 3위 동색
G.RANK_COLOR = { "ffd100", "c0c0c0", "cd7f32" }

-- 품질 색(0 하급 ~ 5 전설)
local QUALITY_COLOR = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
G.QUALITY_COLOR = QUALITY_COLOR

-- 전리품 도우미 공개 함수. 없으면 nil, "NONE" / BiSList가 없는 옛 버전이면 nil, "OLD"
function G.Loot()
  local s = ns.Service("Loot")
  if type(s) ~= "table" then s = rawget(_G, "LootAssistAPI") end
  if type(s) ~= "table" then return nil, "NONE" end
  if type(s.BiSList) ~= "function" or type(s.BiSStart) ~= "function" then return nil, "OLD" end
  return s
end

function G.Tier(t)
  if G.TIER_OK[t] then return t end
  return "final"
end

-- 갈래 하나의 목록. 실패하면 nil, 이유("NONE"|"OLD"|"ERROR")
function G.List(tier)
  local L, why = G.Loot()
  if not L then return nil, why end
  local ok, r = pcall(L.BiSList, G.Tier(tier))
  if ok and type(r) == "table" then return r end
  return nil, "ERROR"
end

-- [계산]: "ready"|"busy"|"NEED_SPEC"|"NO_PATHS"|"NONE"|"OLD"|"ERROR"
function G.Start(tier)
  local L, why = G.Loot()
  if not L then return why end
  local ok, r = pcall(L.BiSStart, G.Tier(tier))
  if ok and type(r) == "string" then return r end
  return "ERROR"
end

-- 아이템 이름(게임 한글 이름 → 목록의 이름 → "아이템 N")
function G.Name(id, fallback)
  local CI = rawget(_G, "C_Item")
  if CI and type(CI.GetItemNameByID) == "function" and id then
    local ok, n = pcall(CI.GetItemNameByID, id)
    n = ok and ns.Str(n)
    if n and n ~= "" then return n end
  end
  return ns.Str(fallback) or ("아이템 " .. tostring(id))
end

-- 품질 번호(목록 값 → 게임 정보)
function G.Quality(id, q)
  if type(q) == "number" then return q end
  local CI = rawget(_G, "C_Item")
  if CI and type(CI.GetItemQualityByID) == "function" and id then
    local ok, v = pcall(CI.GetItemQualityByID, id)
    if ok then return ns.Num(v) end
  end
  return nil
end

-- 색을 입힌 이름 "|cff…[이름]|r"
function G.Colored(id, name, q)
  local c = QUALITY_COLOR[G.Quality(id, q) or 1] or "ffffff"
  return ("|cff%s[%s]|r"):format(c, G.Name(id, name))
end

-- 경로 종류 글자(첫 경로). 경로가 없으면 ""
function G.Tag(item)
  local p = item and type(item.paths) == "table" and item.paths[1]
  local t = p and G.PATH_TAG[p.type]
  if not t then return "" end
  return ("|cff%s%s|r"):format(t[2], t[1])
end

function G.RankBadge(rank)
  rank = tonumber(rank)
  if not rank then return "" end
  return ("|cff%s%d위|r"):format(G.RANK_COLOR[rank] or "a8a8a8", rank)
end

-- 칸 줄 하나: { group, label, wearing = 글, target = item, done = 칸을 채웠는지, state = 글 }
--   target = 다음 목표(아직 못 채운 칸) → 없으면 1위
function G.Row(row)
  local out = { group = row.group, label = ns.Str(row.label) or tostring(row.group), items = row.items or {} }
  local wear = {}
  for _, id in ipairs(row.equipped or {}) do wear[#wear + 1] = G.Colored(id) end
  out.wearing = (#wear > 0) and table.concat(wear, " ") or "|cff808080(없음)|r"
  local target
  for _, it in ipairs(out.items) do
    if row.target and it.id == row.target then target = it break end
  end
  out.target = target or out.items[1]
  out.done = (row.secured or 0) >= (row.need or 1)
  if out.done then
    out.state = "|cff33ff66확보|r"
  elseif (row.need or 1) > 1 then
    out.state = ("%d/%d"):format(row.secured or 0, row.need or 1)
  else
    out.state = out.target and out.target.stateText or ""
  end
  return out
end

-- 진행 글: "BiS 확보 3 / 착용 2 (칸 17개 중)"
function G.ProgressText(list)
  return ("BiS 확보 %d / 착용 %d (칸 %d개 중)"):format(list.secured or 0, list.worn or 0, list.need or 0)
end

-- 계산 전·실패 안내
G.WHY_TEXT = {
  NONE = "전리품 도우미(LootAssist)가 필요합니다.",
  OLD = "전리품 도우미를 0.18.0 이상으로 올려 주세요.",
  ERROR = "전리품 도우미에서 목록을 읽지 못했습니다.",
  NEED_SPEC = "주 특성을 먼저 골라 주세요(/전리품 창).",
  NO_PATHS = "전리품 도우미의 경로 기능을 불러오지 못했습니다.",
  busy = "계산하는 중입니다. 끝나면 이 화면이 바뀝니다(전투 중에는 쉽니다).",
}

-- (0.10.0) BiS × 제작 연결 ------------------------------------------------------------
-- 제작 경로(전리품 도우미 0.25.0 + 제작 비서 0.31.0이 채운 칸: hasProf·rank·learn·need·source·reagents·costText·makeable)

-- 후보의 첫 제작 경로(없으면 nil)
function G.CraftPath(item)
  for _, p in ipairs((item and item.paths) or {}) do
    if p.type == "craft" then return p end
  end
  return nil
end

-- 제작 비서의 BiS 연결 함수(0.31.0 이상). 없으면 nil
function G.CraftService()
  local CR = ns.Service("Crafting")
  if type(CR) == "table" and CR.BISLINK and type(CR.WantItem) == "function" and type(CR.OpenRecipe) == "function" then
    return CR
  end
  return nil
end

-- 상세 줄: { { 라벨, 값, 색 이름 } } (색 이름 = "success"|"warning"|"danger"|nil)
function G.CraftKV(p)
  local kv = {}
  if not p then return kv end
  local prof = ns.Str(p.profName) or "전문기술"
  if p.hasProf == false then
    kv[#kv + 1] = { "전문기술", prof .. " · 없음", "warning" }
  elseif ns.Num(p.rank) then
    kv[#kv + 1] = { "내 숙련", ("%s %d"):format(prof, p.rank) }
  end
  local learn = ns.Num(p.learn)
  if p.learned then
    kv[#kv + 1] = { "레시피", p.makeable and "배움 · 바로 제작 가능" or "배움", "success" }
  else
    local need = ns.Num(p.need)
    local v = learn and ("숙련 %d에 배움"):format(learn) or "배우는 숙련: 자료에 없음"
    if need and need > 0 then v = v .. (" · %d 남음"):format(need) end
    kv[#kv + 1] = { "레시피", v, (need and need > 0) and "warning" or nil }
    if ns.Str(p.source) then kv[#kv + 1] = { "배우는 곳", p.source } end
  end
  if type(p.reagents) == "table" and #p.reagents > 0 then
    local parts = {}
    for _, r in ipairs(p.reagents) do
      local name = ns.Str(r.name) or ("아이템 " .. tostring(r.id))
      parts[#parts + 1] = ("%s %d/%d"):format(name, ns.Num(r.have) or 0, ns.Num(r.n) or 0)
    end
    kv[#kv + 1] = { "재료(가진/필요)", table.concat(parts, ", ") }
  end
  if ns.Str(p.costText) then kv[#kv + 1] = { "사면", p.costText } end
  return kv
end

-- [구할 것에 넣기] → 채팅 안내 글
function G.CraftWant(itemID)
  local CR = G.CraftService()
  if not CR then return "제작 비서 0.31.0 이상이 필요합니다." end
  local ok, a, b = pcall(CR.WantItem, itemID)
  if not ok then return "구할 것에 넣지 못했습니다." end
  if a == true then
    return ("전문기술 › 재료 › 구할 것에 %d개를 넣었습니다(안 배운 레시피와 한 번 만들 재료)."):format(ns.Num(b) or 0)
  end
  return ns.Str(b) or "구할 것에 넣지 못했습니다."
end

-- [전문기술에서 보기]
function G.CraftOpen(itemID)
  local CR = G.CraftService()
  if not CR then return false end
  local ok, r = pcall(CR.OpenRecipe, itemID)
  return ok and r == true
end
