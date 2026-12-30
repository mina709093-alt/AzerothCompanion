-- 파티 찾기: 조건(던전·키워드·제외 단어) 비교
--   게임 함수를 쓰지 않습니다. 조건을 바꾸면 F.Dirty()로 미리 계산한 표를 비웁니다.
local _, ns = ...
local F = {}
ns.Filter = F
local find, sub, byte, lower = string.find, string.sub, string.byte, string.lower

-- 글 안에서 낱말 찾기. case = 대소문자 구분, part = 낱말 일부만 맞아도 됨
--   part가 아니면 앞뒤가 띄어쓰기·문장 부호여야 합니다(한글은 붙은 글자도 낱말의 일부로 봄).
function F.Word(text, low, w, case, part)
  if w == "" then return false end
  local hay, pin = case and text or low, case and w or lower(w)
  local from = 1
  while true do
    local a, b = find(hay, pin, from, true)
    if not a then return false end
    if part then return true end
    local p, n = byte(hay, a - 1) or 32, byte(hay, b + 1) or 32
    local wordP = p >= 128 or find(string.char(p), "%w") ~= nil
    local wordN = n >= 128 or find(string.char(n), "%w") ~= nil
    if a == 1 then wordP = false end
    if not wordP and not wordN then return true end
    from = b + 1
  end
end

local cache
function F.Dirty() cache = nil end

local function Cache()
  if cache then return cache end
  local c = { dung = {}, words = {}, no = {} }
  for _, cd in ipairs(ns.db.conds) do
    if cd.on then
      if cd.k == "d" then c.dung[#c.dung + 1] = { cd = cd, keys = ns.Dict.Keys(cd.id) }
      elseif cd.k == "w" then c.words[#c.words + 1] = cd
      elseif cd.k == "x" then c.no[#c.no + 1] = cd end
    end
  end
  cache = c
  return c
end

-- 켠 조건 수(제외 단어 빼고)
function F.Count()
  local c = Cache()
  return #c.dung + #c.words
end

-- 글이 조건에 맞는지. 맞으면 { alert = 알릴 조건에 걸렸는지, words = 강조할 키워드 }, 아니면 nil
--   켠 조건이 하나도 없으면 던전 이름이 든 모집·구직 글을 모두 모읍니다.
function F.Match(text, r)
  local c = Cache()
  local low = lower(text)
  for _, x in ipairs(c.no) do if F.Word(text, low, x.text, false, true) then return nil end end
  if ns.db.hideSale and (r.intent == "sale" or r.intent == "guild") then return nil end
  if #c.dung + #c.words == 0 then
    if r.dungeons[1] and r.intent ~= "mention" then return { alert = true, words = {} } end
    return nil
  end
  local out = { alert = false, words = {} }
  local hitD, hitW = false, false
  for _, d in ipairs(c.dung) do
    for _, k in ipairs(d.keys) do
      if r.keys[k] then
        hitD = true
        if d.cd.alert ~= false then out.alert = true end
        break
      end
    end
  end
  for _, w in ipairs(c.words) do
    if F.Word(text, low, w.text, w.case, w.part ~= false) then
      hitW = true
      if w.alert ~= false then out.alert = true end
      out.words[#out.words + 1] = w.text
    end
  end
  local ok
  if ns.db.mode == "all" and #c.dung > 0 and #c.words > 0 then
    ok = hitD and #out.words == #c.words
  elseif ns.db.mode == "all" and #c.words > 0 then
    ok = #out.words == #c.words
  else
    ok = hitD or hitW
  end
  return ok and out or nil
end

-- 조건 다루기 -----------------------------------------------------------------

function F.Find(k, v)
  for i, cd in ipairs(ns.db.conds) do
    if cd.k == k and (k == "d" and cd.id == v or k ~= "d" and lower(cd.text) == lower(v)) then return cd, i end
  end
end

function F.Label(cd)
  if cd.k == "d" then return ns.Dict.Name(cd.id) end
  return (cd.k == "x" and "제외: " or "") .. cd.text
end

local function Done()
  F.Dirty()
  ns.Feed.Refilter()
  ns.Changed()
end
F.Done = Done

-- 더하기. 이미 있으면 켭니다. 빈 글은 false
function F.Add(k, v)
  if type(v) ~= "string" then return false end
  v = v:gsub("^%s+", ""):gsub("%s+$", ""):gsub("|", "")
  if v == "" then return false end
  local cd = F.Find(k, v)
  if not cd then
    cd = k == "d" and { k = "d", id = v } or { k = k, text = v }
    if k ~= "x" then cd.alert = true end
    if k == "w" then cd.case, cd.part = false, true end
    ns.db.conds[#ns.db.conds + 1] = cd
  end
  cd.on = true
  Done()
  return cd
end

function F.Remove(cd)
  for i, x in ipairs(ns.db.conds) do
    if x == cd then table.remove(ns.db.conds, i) Done() return true end
  end
  return false
end

function F.Set(cd, field, v)
  cd[field] = v
  Done()
end
