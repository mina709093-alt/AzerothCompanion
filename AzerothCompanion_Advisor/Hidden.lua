-- (0.3.0) [숨은 퀘스트] 자료: 퀘스트 길잡이가 이미 계산한 것을 묶음 3개로 모음 (읽기만, 화면 코드 없음)
--   직업 퀘스트    : 코어 서비스 "Quest"(KQuestGuide 0.64.0) ClassQuests(n)
--   숨은·추천 퀘스트: Quest.Recommended(n) (가방·침낭·탈것·열쇠 같은 오래 도움 되는 퀘스트)
--   지금 레벨 던전  : Quest.Dungeons(n) (던전 창과 같은 "지금 가기 좋음/곧" 판정, 퀘스트 준비 요약)
--   묶음 = { key, title, lines = { { text, tip = { 툴팁 줄 } } }, empty = 비었을 때 이유, more = 남은 개수, click = 누르면 열 곳 }
--   자동으로 하는 것은 없습니다(안내 시작 없음). 완료 여부를 모르면 "확인 불가"로 씁니다.
local _, ns = ...
if not ns.AC then return end

local H = {}
ns.Hidden = H
H.MAX = 4
-- 줄을 누르면 열 곳 (UI.Go, Now.lua N.CLICK과 같은 모양)
H.CLICK = {
  class = { kqg = "직업", label = "채팅에 직업 퀘스트 목록(길 안내: /kqg 직업 번호)" },
  rec = { kqg = "추천", label = "모험 › 추천 화면" }, -- (KQG 0.93.0) 예전 추천 창은 없어지고 메인 창 페이지만 있음
  dungeon = { kqg = "던전", frame = "KQGDungeonFrame", label = "던전 퀘스트 창" },
}

local GRAY = "|cffa8a8a8"
local function int(v)
  v = tonumber(ns.Num(v))
  return v and math.floor(v) or nil
end

local function myLevel()
  local f = rawget(_G, "UnitLevel")
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, "player")
  return ok and int(v) or nil
end

-- 퀘스트 서비스와 함수: fn 또는 nil, 이유
local function questFn(name)
  local Q = ns.Service("Quest")
  if type(Q) ~= "table" then return nil, "퀘스트 길잡이가 켜져 있지 않습니다." end
  if type(Q[name]) ~= "function" then return nil, "퀘스트 길잡이 0.64.0 이상이 필요합니다." end
  return Q[name]
end

-- 서비스 호출: 목록, 전체 개수 (오류면 nil, 이유)
local function call(name, max)
  local fn, why = questFn(name)
  if not fn then return nil, why end
  local ok, list, total = pcall(fn, max or H.MAX)
  if not ok or type(list) ~= "table" then
    ns.errors = (ns.errors or 0) + 1
    ns.lastError = "숨은 퀘스트 " .. name .. ": " .. tostring(list)
    return nil, "자료를 읽는 중 오류가 났습니다(/상황 상태)."
  end
  return list, int(total) or #list
end

local function finish(out, list, total)
  if total and total > #list then out.more = total - #list end
  return out
end

-- 직업 퀘스트 -----------------------------------------------------------------
H.CLASS_TAG = { ready = "제출", doing = "진행", go = "받기", check = "확인", pre = "선행", soon = "곧" }
H.CLASS_TIP = {
  ready = "목표를 다 했습니다. 제출하러 가면 됩니다.",
  doing = "받아서 진행 중입니다.",
  go = "지금 받을 수 있습니다.",
  check = "이번 접속에서 NPC에게 갔지만 퀘스트가 보이지 않았습니다. 다시 확인해 보세요.",
  pre = "먼저 해야 할 퀘스트가 있습니다.",
  soon = "몇 레벨 뒤에 받을 수 있습니다.",
}
function H.Class(max)
  local out = { key = "class", title = "직업 퀘스트", lines = {}, click = H.CLICK.class }
  local list, total = call("ClassQuests", max)
  if not list then out.empty = total return out end
  for _, it in ipairs(list) do
    local name = ns.Str(it.name) or ("퀘스트 " .. tostring(int(it.id) or "?"))
    local tag = H.CLASS_TAG[it.state] or "?"
    local text = ("[%s] %s"):format(tag, name)
    local where = ns.Str(it.where)
    if where then text = text .. GRAY .. " · " .. where .. "|r" end
    out.lines[#out.lines + 1] = { text = text, tip = { name, H.CLASS_TIP[it.state], where },
      name = name, tag = tag, state = it.state, where = where, id = int(it.id) }
  end
  if #out.lines == 0 then out.empty = "지금 할 수 있는 직업 퀘스트가 없습니다." end
  return finish(out, list, total)
end

-- 숨은·추천 퀘스트 ------------------------------------------------------------
H.REC_STATE = { progress = "진행 중", none = "안 받음", unknown = "확인 불가" }
function H.Recommended(max)
  local out = { key = "rec", title = "숨은·추천 퀘스트 (가방·침낭·탈것·열쇠 등)", lines = {}, click = H.CLICK.rec }
  local list, total = call("Recommended", max)
  if not list then out.empty = total return out end
  local lv = myLevel()
  for _, e in ipairs(list) do
    local title = ns.Str(e.title) or ns.Str(e.key) or "?"
    local parts = {}
    local cat = ns.Str(e.catName)
    local text = cat and ("[%s] %s"):format(cat, title) or title
    local minL = int(e.minL)
    local gname = ns.Str(e.gradeName) -- (KQG 0.93.0) 추천 등급
    if gname then parts[#parts + 1] = gname end
    if lv and minL and minL > lv then
      parts[#parts + 1] = minL .. "레벨부터"
    elseif int(e.total) and int(e.total) > 1 then
      parts[#parts + 1] = ("%d/%d단계"):format(int(e.doneN) or 0, int(e.total))
    end
    if e.state == "unknown" then parts[#parts + 1] = "완료 확인 불가" end
    local reward = ns.Str(e.reward)
    if reward and reward ~= "" then parts[#parts + 1] = "보상 " .. reward end
    if #parts > 0 then text = text .. GRAY .. " · " .. table.concat(parts, " · ") .. "|r" end
    local tags = {}
    for _, g in ipairs(type(e.tags) == "table" and e.tags or {}) do
      if ns.Str(g) then tags[#tags + 1] = "[" .. g .. "]" end
    end
    out.lines[#out.lines + 1] = { text = text, tip = { title, ns.Str(e.reason) or ns.Str(e.why), #tags > 0 and table.concat(tags, " ") or nil,
      H.REC_STATE[e.state] }, name = title, tag = cat, state = e.state, key = ns.Str(e.key), info = parts, why = ns.Str(e.why),
      tags = #tags > 0 and table.concat(tags, " ") or nil, reward = reward,
      grade = ns.Str(e.grade), reason = ns.Str(e.reason) }
  end
  if #out.lines == 0 then out.empty = "남은 추천 퀘스트가 없습니다." end
  return finish(out, list, total)
end

-- 지금 레벨 던전 ---------------------------------------------------------------
function H.Dungeons(max)
  local out = { key = "dungeon", title = "지금 레벨 던전 (던전 퀘스트 준비)", lines = {}, click = H.CLICK.dungeon }
  local list, total = call("Dungeons", max)
  if not list then out.empty = total return out end
  for _, d in ipairs(list) do
    local name = ns.Str(d.name) or ns.Str(d.key) or "?"
    local parts = {}
    if d.fit == "good" then
      local rec = int(d.rec)
      parts[#parts + 1] = rec and ("권장 %d"):format(rec) or "지금 가기 좋음"
    else
      parts[#parts + 1] = ns.Str(d.fitText) or "곧"
    end
    if int(d.total) and int(d.total) > 0 then parts[#parts + 1] = ("퀘스트 %d/%d"):format(int(d.done) or 0, int(d.total)) end
    local ready = ns.Str(d.readyText)
    if ready then parts[#parts + 1] = ready end
    out.lines[#out.lines + 1] = { text = name .. GRAY .. " · " .. table.concat(parts, " · ") .. "|r",
      tip = { name, ns.Str(d.fitText), ready }, name = name, key = ns.Str(d.key), fit = d.fit, info = parts,
      done = int(d.done), total = int(d.total), ready = ready, fitText = ns.Str(d.fitText) }
  end
  if #out.lines == 0 then out.empty = "지금 레벨에 맞는 던전이 없습니다." end
  return finish(out, list, total)
end

function H.All(max)
  return { H.Class(max), H.Recommended(max), H.Dungeons(max) }
end
