-- 파티 찾기: 채팅 한 줄 → 던전·의도·역할·확신도 (게임 함수를 쓰지 않는 순수 계산)
--   Parse(글) → { dungeons = { 이름 }, keys = { [열쇠] = true }, words = { 찾은 낱말 }, amb, intent, conf 0~1, roles, now, max, lvMin, lvMax }
--   intent: recruit 모집 / seek 파티 구하는 사람 / full 마감 / gone 출발 / sale 거래·버스 / guild 길드 / mention 언급
--   conf가 낮으면(P.SURE 미만) 화면은 분류 이름 대신 원문만 보여 줍니다.
local _, ns = ...
local X = ns.Dict
local P = {}
ns.Parse = P
P.SURE = 0.7
local find, sub, gsub, byte, lower = string.find, string.sub, string.gsub, string.byte, string.lower

-- 색 코드·링크·공격대 표시를 빼고, 영문은 소문자로
function P.Norm(s)
  s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
  s = gsub(s, "|cn[^:]*:", "")
  s = gsub(s, "|r", "")
  s = gsub(s, "|H.-|h.-|h", " \1 ")
  s = gsub(s, "|[TA].-|[ta]", " ")
  s = gsub(s, "{[^}]*}", " ")
  s = gsub(s, "\194\160", " ")
  s = lower(s)
  s = gsub(s, "[%[%]%(%)<>~!%?%.,\"_%*=;]", " ")
  s = gsub(s, "%s+", " ")
  return " " .. s .. " "
end

local function EdgeEn(s, a, b)
  local p, n = sub(s, a - 1, a - 1), sub(s, b + 1, b + 1)
  return not find(p, "[%w']") and not find(n, "%a")
end
local function EdgeKo(s, a) return (byte(s, a - 1) or 32) < 128 end

-- 찾은 자리를 지우면서(긴 말 먼저) 모읍니다. 뒤에 오는 짧은 말이 같은 글자를 다시 쓰지 못하게.
local function Take(s, w, edge)
  local from, hit = 1, false
  while true do
    local a, b = find(s, w, from, true)
    if not a then return s, hit end
    if not edge or edge(s, a, b) then
      s = sub(s, 1, a - 1) .. string.rep("\2", b - a + 1) .. sub(s, b + 1)
      hit = true
    end
    from = b + 1
  end
end

-- 사전 펼치기: 긴 낱말부터
local words
local function Build()
  words = {}
  -- 사용자가 넣은 줄임말(db.alias). 기본 사전과 길이가 같으면 이쪽이 먼저
  for w, id in pairs(ns.db and ns.db.alias or {}) do
    local keys = X.Keys(id)
    if type(w) == "string" and #keys > 0 then
      words[#words + 1] = { w = w, k = find(w, "[\128-\255]") and "ko" or "en", t = { name = X.Name(id), keys = keys, wide = #keys > 1 } }
    end
  end
  local function Add(list, kind, target, need)
    for _, w in ipairs(list or {}) do words[#words + 1] = { w = w, k = kind, t = target, need = need and need[w] } end
  end
  for _, d in ipairs(X.dungeons) do
    local t = { name = d[4], keys = { d[1] } }
    Add(d.ko, "ko", t) Add(d.koW, "weak", t) Add(d.en, "en", t, d.enNeed)
  end
  for _, g in ipairs(X.groups) do
    local t = { name = g[2], keys = g[3], wide = true, amb = g.amb }
    Add(g.ko, "ko", t) Add(g.koW, "weak", t) Add(g.en, "en", t)
  end
  for i, w in ipairs(words) do w.i = i end
  table.sort(words, function(a, b) if #a.w ~= #b.w then return #a.w > #b.w end return a.i < b.i end)
end

function P.Reset() words = nil end

local function Any(s, list) for _, w in ipairs(list) do if find(s, w) then return true end end return false end

local SALE = { "판매", "팝니다", "삽니다", "쩔", "버스", "대리", "%f[%w]wts%f[%W]", "%f[%w]wtb%f[%W]", "boost", "gdkp", "carry", "골드에" }
local GUILD = { "길드원", "길드.-모집", "recruiting", "신규길드", "guild" }
local FULL = { "풀파", "풀팟", "마감", "구했", "다 구함", "다구함", "다 ?찼", "꽉 ?찼", "모집 ?완료", "구함 ?완료", "구인 ?완료", "모집 ?끝", "완료", "%f[%w]full%f[%W]", "filled", "no more", "쫑", "파장" }
local GONE = { "출발합니다", "출발했", "출발함", "출발해요", "%f[%w]gone%f[%W]", "leaving now" }
local SEEK = { "파티 ?구[하합해함]", "팟 ?구[하합해함]", "파티 ?찾", "자리 ?있나", "자리 ?있을까", "자리 ?있으", "불러 ?주", "갈 ?파티 ?있", "가는 ?파티 ?있", "파티 ?있나", "파티 ?있을까", "껴주", "끼워", "데려가", "낄 ?자리", "참여하고", "가고 ?싶", "%f[%w]lfg%f[%W]", "lf group", "lf a group", "lf grp", "lf %S+ group", "lf %S+ %S+ group", "lf %S+ grp", "looking for group", "looking for a group", "looking for %S+ group", "any %S+ group", "any group", "lfp" }
local FIND = { "구함", "구합", "구해", "구인", "구하", "모집", "모십", "모셔", "오실", "가실", "하실", "한 ?분", "[%d두세네] ?분", "분만", "한 ?자리", "%d ?자리", "막자리", "막탐", "자리 ?남", " %d ?명", "아무나", " 급 ", "급구", "초대 ?드", "초대합", "%f[%w]ㄱㄱ", "%f[%w]lf ?%d+ ?m%f[%W]", "%f[%w]lfm%f[%W]", "%f[%w]lf ?%d*%f[%W]", "%f[%w]need", "anyone want", "anyone wanna", "anyone for", "anyone up for", "looking for", "last spot", "%f[%w]inv%f[%W]", "pst" }
local CLASS = { "warrior", "priest", "mage", "rogue", "hunter", "warlock", "paladin", "shaman", "druid", "전사", "사제", "법사", "도적", "냥꾼", "흑마", "기사", "주술", "드루" }
local HAND = { " 손 ", "손 ?들", "손%d", "저 ?손", " 손$" }

local function Roles(s)
  local r, any = {}, false
  for role, w in pairs(X.roles) do
    local n, hit, has = nil, false, false
    for _, k in ipairs(w.ko) do
      local a, b = find(s, k, 1, true)
      if a then
        hit = true
        local rest = sub(s, b + 1, b + 24)
        n = n or tonumber(string.match(rest, "^ ?(%d)%f[^%d/]")) or tonumber(string.match(sub(s, 1, a - 1), "%f[%d](%d) ?$"))
        if find(rest, "^%S* ?있[음어고습]") or find(rest, "^ ?보유") then has = true end
      end
      if hit then break end
    end
    if not hit then
      for _, k in ipairs(w.en) do
        local a, b = find(s, k, 1, true)
        if a and EdgeEn(s, a, b) then
          hit = true
          n = tonumber(string.match(sub(s, 1, a - 1), "%f[%d](%d) ?x? ?$"))
          if find(sub(s, a - 5, a - 1), "have ") or find(sub(s, a - 4, a - 1), "got ") then has = true end
          break
        end
      end
    end
    if hit then r[role] = { n = n, has = has or nil } any = true end
  end
  return any and r or nil
end

function P.Parse(raw)
  if not words then Build() end
  local s = P.Norm(raw)
  local out = { dungeons = {}, keys = {}, words = {} }
  local clean = s
  for _, w in ipairs(X.noise) do clean = (Take(clean, w)) end
  local seek, rec = Any(clean, SEEK), Any(clean, FIND)
  if not (seek or rec) and Any(clean, HAND) then seek = true end
  local rolesHint = Roles(clean)
  -- "힐러인데 / 탱커입니다"처럼 자기 역할을 밝히면 파티를 구하는 사람
  if rolesHint and not find(clean, "파티원") and (find(clean, "[탱힐딜]커?러? ?인데") or find(clean, "[탱힐딜]커?러? ?입니다") or find(clean, "[탱힐딜]커?러? ?이에요")) then seek = true end
  -- 영문: 직업·역할·레벨이 lf 앞에 오고 lf 뒤에는 역할이 없으면 파티를 구하는 사람
  do
    local a, b = find(clean, "%f[%w]lf%f[%W]")
    if not a then a, b = find(clean, "looking for", 1, true) end
    if a then
      local pre, post = sub(clean, 1, a - 1) .. " ", " " .. sub(clean, b + 1)
      if (Roles(pre) or Any(pre, CLASS)) and not Roles(post) then seek = true end
    end
  end
  local signal = seek or rec or rolesHint ~= nil or find(s, "%f[%d]%d%d? ?/ ?[1-4]?[05]%f[%D]") ~= nil
  local d = clean
  local weakOnly = true
  for _, w in ipairs(words) do
    local hit
    if w.k == "ko" then d, hit = Take(d, w.w)
    elseif w.k == "en" then
      if not w.need or signal then d, hit = Take(d, w.w, EdgeEn) end
    elseif signal then d, hit = Take(d, w.w, EdgeKo) end
    if hit then
      out.words[#out.words + 1] = w.w
      local t, new = w.t, false
      for _, k in ipairs(t.keys) do if not out.keys[k] then new = true end end
      if t.wide and not t.amb then -- 구역이 이미 나왔으면(수도원 + 도서관) 큰 이름은 덧붙이지 않음
        for _, k in ipairs(t.keys) do if out.keys[k] then new = false end end
      end
      if new then
        out.dungeons[#out.dungeons + 1] = t.name
        for _, k in ipairs(t.keys) do out.keys[k] = true end
        out.amb = out.amb or t.amb
      end
      if w.k ~= "weak" then weakOnly = false end
    end
  end
  out.roles = Roles(d)
  local a, b = string.match(s, "%f[%d](%d%d?) ?/ ?(%d%d?)%f[%D]")
  a, b = tonumber(a), tonumber(b)
  if a and (b == 5 or b == 10 or b == 20 or b == 25 or b == 40) and a <= b then out.now, out.max = a, b end
  local l1, l2 = string.match(s, "%f[%d]([1-6]?%d) ?[-~] ?([1-6]%d) ?[레렙l]")
  if l1 then out.lvMin, out.lvMax = tonumber(l1), tonumber(l2)
  else
    l1 = string.match(s, "%f[%d]([1-6]?%d) ?레벨") or string.match(s, "%f[%d]([1-6]?%d) ?렙") or string.match(s, "le?ve?l? ?([1-6]?%d)%f[%D]")
    if l1 then out.lvMin = tonumber(l1) end
  end
  local has = #out.dungeons > 0
  -- "힐 구했어요 탱만 구합니다": 구한 역할은 빼고 아직 모집 중
  local got = find(clean, "구했", 1, true)
  local still = got and find(clean, "구[하합함해]", got + 6)
  if still then
    local done = Roles(sub(clean, 1, got - 1) .. " ")
    for k in pairs(done or {}) do if out.roles and out.roles[k] and not (Roles(sub(clean, got)) or {})[k] then out.roles[k].has = true end end
  end
  local intent, conf
  if Any(clean, SALE) then intent, conf = "sale", 0.8
  elseif Any(clean, GUILD) then intent, conf = "guild", 0.8
  elseif (not still and Any(clean, FULL)) or (out.now and out.now == out.max) then intent, conf = "full", 0.85
  elseif Any(clean, GONE) and not rec then intent, conf = "gone", 0.75
  elseif seek then intent, conf = "seek", 0.8
  elseif rec then intent, conf = "recruit", 0.85
  elseif out.now then intent, conf = "recruit", 0.7
  elseif has and out.roles then intent, conf = "recruit", 0.5
  else intent, conf = "mention", 0.4 end
  -- "파티원·탱커를 구함"은 모집, "파티 구함"은 구직. 둘 다 걸리면 파티원/인원 표시가 있는 쪽으로
  if intent == "seek" and rec and (find(clean, "파티원") or find(clean, "%f[%w]lf ?%d+ ?m") or find(clean, "%f[%w]lfm%f[%W]")) then intent, conf = "recruit", 0.75 end
  -- 던전도 역할도 인원도 없으면 파티 글로 보지 않음(재봉사 구해요, need help ...)
  if intent == "recruit" and not has and not out.roles and not out.now and not find(clean, "같이") then intent, conf = "mention", 0.4 end
  if not has then conf = conf - 0.3 elseif weakOnly then conf = conf - 0.2 end
  if intent == "recruit" and not out.roles and not out.now and conf > 0.75 then conf = 0.75 end
  out.intent, out.conf = intent, conf
  return out
end
