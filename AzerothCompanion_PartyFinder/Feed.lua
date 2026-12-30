-- 파티 찾기: 모은 글(합치기·안 읽음·유지 시간)
--   posts = 최신이 앞. 글 하나 = { id, guid, name, text, show(화면용), ck 채널 열쇠, cn 채널 이름, t 시각, n 올린 횟수,
--     r 분류 결과, alert 알릴 글, unread, alertAt 마지막으로 알린 시각, closed 마감·출발, cls 직업, lv 레벨 }
--   같은 사람(guid)이 같은 던전을 다시 올리면 한 줄로 합칩니다.
local _, ns = ...
--   held  = 조건을 바꿔서 지금은 안 맞는 글. 조건을 되돌리면 다시 나옵니다(유지 시간은 같음).
local D = { posts = {}, held = {}, MAX = 200, SAVE = 60 }
ns.Feed = D
local seq = 0
local ord = 0 -- 목록 순서(클수록 위)

-- 화면에 보일 글: 색·링크 표시를 벗기고 남은 |는 지움(글자가 깨지거나 색이 번지지 않게)
function D.Show(text)
  local s = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
  s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|[TA].-|[ta]", ""):gsub("|", "")
  return (s:gsub("[\r\n]", " "))
end

local function KeySig(r)
  local t = {}
  for k in pairs(r.keys) do t[#t + 1] = k end
  table.sort(t)
  return table.concat(t, ",")
end

-- 다시 알릴 만큼 내용이 바뀌었는지 볼 때 쓰는 값(의도·역할·인원)
local function Sig(r)
  local s = { r.intent, tostring(r.now or "") }
  for _, k in ipairs({ "tank", "heal", "dps" }) do
    local x = r.roles and r.roles[k]
    s[#s + 1] = x and not x.has and (k .. tostring(x.n or "")) or "-"
  end
  return table.concat(s, "/")
end

local function Closed(r) return r.intent == "full" or r.intent == "gone" end

-- 이 글이 알림 대상인지(잡담·마감 글은 설정에서 켜야 알림)
local function Alerts(m, r)
  if not m.alert then return false end
  if r.intent == "mention" or Closed(r) then return ns.db.alert.talk and true or false end
  return true
end

-- 새 글. m = { guid, name, text, ck, cn, cls, lv }. 돌려주는 값: 글, "new" | "again"(다시 알림) | "merged" | nil(조건에 안 맞음)
function D.Add(m)
  local now = ns.Now()
  local r = ns.Parse.Parse(m.text)
  -- 마감·출발을 알리면 같은 사람이 전에 올린 모집 글을 마감으로
  if Closed(r) then
    for _, p in ipairs(D.posts) do
      if p.guid == m.guid and not p.closed then
        local same = next(r.keys) == nil
        for k in pairs(r.keys) do if p.r.keys[k] then same = true end end
        if same then p.closed = true end
      end
    end
  end
  if ns.Act.Blocked(m.guid) then return nil end
  local hit = ns.Filter.Match(m.text, r)
  if not hit then return nil end
  local sig, ks = Sig(r), KeySig(r)
  ord = ord + 1
  for i = #D.held, 1, -1 do
    local p = D.held[i]
    if p.guid == m.guid and p.ks == ks and (ks ~= "" or p.text == m.text) then table.remove(D.held, i) end
  end
  for i, p in ipairs(D.posts) do
    if p.guid == m.guid and p.ks == ks and (ks ~= "" or p.text == m.text) then
      local changed = p.sig ~= sig
      p.n = p.n + 1
      if p.fix and p.text == m.text then r.intent, r.conf = p.fix, 1 sig = Sig(r) changed = p.sig ~= sig else p.fix = nil end
      p.text, p.show, p.t, p.r, p.sig, p.hit = m.text, D.Show(m.text), now, r, sig, hit
      p.ck, p.cn = m.ck, m.cn
      p.lv, p.cls = m.lv or p.lv, m.cls or p.cls
      p.closed = Closed(r)
      p.ord = ord
      table.remove(D.posts, i)
      table.insert(D.posts, 1, p)
      local wait = (tonumber(ns.db.again) or 0) * 60
      local again = changed or (wait > 0 and now - p.alertAt >= wait)
      if again then
        p.unread, p.alert, p.alertAt = true, Alerts(hit, r), now
        return p, "again"
      end
      return p, "merged"
    end
  end
  seq = seq + 1
  local p = { id = seq, guid = m.guid, name = m.name, text = m.text, show = D.Show(m.text), ck = m.ck, cn = m.cn, t = now, n = 1,
    r = r, ks = ks, sig = sig, hit = hit, alert = Alerts(hit, r), unread = true, alertAt = now, closed = Closed(r),
    cls = m.cls, lv = m.lv, ord = ord }
  table.insert(D.posts, 1, p)
  while #D.posts > D.MAX do table.remove(D.posts) end
  return p, "new"
end

-- 유지 시간이 지난 글 지우기. 지운 것이 있으면 true
function D.Prune()
  local old = ns.Now() - (tonumber(ns.db.keep) or 15) * 60
  local gone = false
  for i = #D.posts, 1, -1 do
    if D.posts[i].t < old then table.remove(D.posts, i) gone = true end
  end
  for i = #D.held, 1, -1 do if D.held[i].t < old then table.remove(D.held, i) end end
  return gone
end

-- 설정에서 마감·찬 역할 글을 숨기기로 했을 때 이 글을 숨기는지. st, n = D.Party()(여러 글을 볼 때 한 번만 계산)
function D.Party()
  if not ns.db.hideDone then return nil end
  local st, _, n = ns.Group.State()
  return st, n
end
function D.Hidden(p, st, n) return st ~= nil and (p.closed or ns.Group.Filled(p, st, n)) and not p.reply end

-- 안 읽은 글 수: 전체, 그중 알릴 글(아이콘 숫자)
function D.Unread()
  local all, alert = 0, 0
  local st, n = D.Party()
  for _, p in ipairs(D.posts) do
    if p.unread and not D.Hidden(p, st, n) then
      all = all + 1
      if p.alert then alert = alert + 1 end
    end
  end
  return all, alert
end

function D.Get(id) for _, p in ipairs(D.posts) do if p.id == id then return p end end end

function D.Read(id)
  local p = D.Get(id)
  if not (p and p.unread) then return false end
  p.unread, p.reply = false, nil
  return true
end
function D.ReadAll() for _, p in ipairs(D.posts) do p.unread, p.reply = false, nil end end

-- 내가 연락한 사람이 답장함: 그 사람의 가장 최근 글을 안 읽음으로(아이콘에 표시). 글이 이미 지워졌으면 nil
function D.Reply(guid)
  for _, p in ipairs(D.posts) do
    if p.guid == guid then
      p.unread, p.alert, p.reply = true, true, true
      return p
    end
  end
end
function D.Replied() for _, p in ipairs(D.posts) do if p.reply then return p end end end
function D.Clear() D.posts, D.held = {}, {} end

-- 조건을 바꾸면 이미 모은 글도 새 조건으로 다시 거릅니다. 그때 조건에 안 맞아 모으지 않은 글은 되살릴 수 없습니다.
function D.Refilter()
  local all = {}
  for _, p in ipairs(D.posts) do all[#all + 1] = p end
  for _, p in ipairs(D.held) do all[#all + 1] = p end
  table.sort(all, function(a, b) return a.ord > b.ord end)
  D.posts, D.held = {}, {}
  for _, p in ipairs(all) do
    local hit = not ns.Act.Blocked(p.guid) and ns.Filter.Match(p.text, p.r)
    if hit and #D.posts < D.MAX then
      p.hit, p.alert = hit, Alerts(hit, p.r)
      D.posts[#D.posts + 1] = p
    elseif #D.held < D.MAX then
      D.held[#D.held + 1] = p
    end
  end
end

-- 줄임말을 바꾼 뒤 모은 글을 다시 분류
function D.Reparse()
  for _, list in ipairs({ D.posts, D.held }) do
    for _, p in ipairs(list) do
      p.r = ns.Parse.Parse(p.text)
      if p.fix then p.r.intent, p.r.conf = p.fix, 1 end
      p.ks, p.sig = KeySig(p.r), Sig(p.r)
    end
  end
  D.Refilter()
  ns.Changed()
end

-- 사용자가 글 하나의 분류(모집·파티 구함·마감·잡담)를 고침. 같은 사람이 같은 글을 다시 올려도 유지
function D.Fix(p, intent)
  p.fix = intent
  p.r.intent, p.r.conf = intent, 1
  p.sig, p.closed = Sig(p.r), Closed(p.r)
  p.alert = Alerts(p.hit, p.r)
  ns.Changed()
end

-- /reload·재접속 대비: 최근 글만, 유지 시간이 지난 글은 버림
function D.Save()
  D.Prune()
  local out = {}
  for i = 1, math.min(#D.posts, D.SAVE) do
    local p = D.posts[i]
    out[i] = { g = p.guid, name = p.name, text = p.text, ck = p.ck, cn = p.cn, t = p.t, n = p.n, a = p.alertAt,
      u = p.unread or nil, cls = p.cls, lv = p.lv, closed = p.closed or nil, fix = p.fix }
  end
  ns.db.posts = out
end

function D.Restore()
  D.posts, D.held = {}, {}
  for _, s in ipairs(ns.db.posts) do
    if type(s) == "table" and type(s.text) == "string" and type(s.g) == "string" and type(s.name) == "string" and tonumber(s.t) then
      local r = ns.Parse.Parse(s.text)
      if type(s.fix) == "string" then r.intent, r.conf = s.fix, 1 end
      local hit = not ns.Act.Blocked(s.g) and ns.Filter.Match(s.text, r)
      if hit then
        seq = seq + 1
        D.posts[#D.posts + 1] = { id = seq, guid = s.g, name = s.name, text = s.text, show = D.Show(s.text), ck = s.ck, cn = s.cn,
          t = s.t, n = s.n or 1, r = r, ks = KeySig(r), sig = Sig(r), hit = hit, alert = Alerts(hit, r), unread = s.u == true,
          alertAt = s.a or s.t, closed = s.closed == true, cls = s.cls, lv = s.lv, fix = s.fix, ord = -#D.posts }
      end
    end
  end
  ns.db.posts = {}
  D.Prune()
end
