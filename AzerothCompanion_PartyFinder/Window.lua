-- 파티 찾기: 창 (조건 줄 · 모집 글 목록 · 자세히 / 조건 고치기 / 채널)
--   코어의 B안 부품(S.*, Kit.*)만 씁니다. [–]와 ESC는 아이콘으로 최소화이고, 감시는 [감시 중지]로만 멈춥니다.
--   읽음 = 창이 열린 채로 그 줄이 1초 이상 보였거나 줄을 눌렀을 때. 창을 연 것만으로는 읽음이 되지 않습니다.
local _, ns = ...
local V = { W = 860, H = 540, MIN_W = 760, MIN_H = 400, READ_SEC = 1 }
ns.Window = V
local HEAD, PAD, CHIP_H = 38, 14, 26
local f -- 창
local DRAW = {} -- 오른쪽 칸마다 다시 그리는 함수

local INTENT = { recruit = "모집", seek = "파티 구함", full = "마감", gone = "출발", sale = "거래", guild = "길드 모집" }

-- 글 꾸미기 -------------------------------------------------------------------

local function Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5) end

function V.Ago(t)
  local s = math.max(0, ns.Now() - t)
  if s < 10 then return "방금" end
  if s < 60 then return math.floor(s) .. "초 전" end
  return math.floor(s / 60) .. "분 전"
end

-- 걸린 낱말(던전 이름·키워드)에 색 넣기. 낱말마다 처음 나온 곳 하나씩
function V.Mark(p)
  local T = ns.S().T
  local text, low = p.show, string.lower(p.show)
  local spots = {}
  for _, list in ipairs({ p.r.words, p.hit.words }) do
    for _, w in ipairs(list) do
      local a, b = string.find(low, string.lower(w), 1, true)
      if a then
        local free = true
        for _, x in ipairs(spots) do if a <= x[2] and b >= x[1] then free = false end end
        if free then spots[#spots + 1] = { a, b } end
      end
    end
  end
  table.sort(spots, function(x, y) return x[1] > y[1] end)
  for _, x in ipairs(spots) do
    text = text:sub(1, x[1] - 1) .. Hex(T.accentText) .. text:sub(x[1], x[2]) .. "|r" .. text:sub(x[2] + 1)
  end
  return text
end

function V.Sure(p) return p.r.conf >= ns.Parse.SURE and INTENT[p.r.intent] ~= nil end

function V.Roles(p)
  local out = {}
  for _, x in ipairs(ns.Group.ROLES) do
    local r = p.r.roles and p.r.roles[x[1]]
    if r and not r.has then out[#out + 1] = x[2] .. (r.n and (" " .. r.n) or "") end
  end
  return table.concat(out, ", ")
end

function V.WhoText(p)
  local a = p.lv and ("레벨 " .. p.lv) or "레벨 모름"
  return p.cls and (a .. " " .. p.cls) or a
end

local function Item(p, st, n)
  local T = ns.S().T
  local sub = { p.name, p.cn or "?" }
  if p.lv then sub[#sub + 1] = V.WhoText(p) end
  if V.Sure(p) then
    local r = V.Roles(p)
    if r ~= "" then sub[#sub + 1] = r end
  end
  if p.r.now then sub[#sub + 1] = p.r.now .. "/" .. p.r.max end
  if p.n > 1 then sub[#sub + 1] = p.n .. "번 올림" end
  local state = ns.Act.StateText(p.guid)
  if state then table.insert(sub, 2, Hex(p.reply and T.info or T.accentText) .. state .. "|r") end
  local filled = ns.Group.Filled(p, st, n)
  local pill
  if p.closed then pill = { "마감", T.muted }
  elseif filled then pill = { "찬 역할", T.muted }
  elseif V.Sure(p) then pill = { INTENT[p.r.intent], p.r.intent == "seek" and T.info or T.accentText } end
  return { key = p.id, title = V.Mark(p), sub = table.concat(sub, " · "), right = V.Ago(p.t), pill = pill,
    dot = p.unread and (p.reply and T.info or p.alert and T.accent or T.muted) or nil, dim = p.closed or filled, color = p.unread and T.text or T.text2 }
end

-- 조건 줄 ---------------------------------------------------------------------

local function Tip(b, a, c)
  b:HookScript("OnEnter", function(self)
    local GT = rawget(_G, "GameTooltip")
    local h, t = a or self.tipA, c or self.tipB -- 글을 안 주면 그릴 때마다 바뀌는 단추의 글
    if not GT or not h then return end
    GT:SetOwner(self, "ANCHOR_BOTTOM")
    GT:AddLine(h, 1, 1, 1)
    if t then GT:AddLine(t, 0.8, 0.8, 0.8, true) end
    GT:Show()
  end)
  b:HookScript("OnLeave", function()
    local GT = rawget(_G, "GameTooltip")
    if GT then GT:Hide() end
  end)
end

local function Chip(i)
  local b = f.chips[i]
  if b then return b end
  b = ns.S().NewButton(f, "", "secondary", 60, CHIP_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self, btn) if self.fn then ns.Safe("조건 단추", self.fn, btn) end end)
  Tip(b)
  f.chips[i] = b
  return b
end

-- 단추들을 왼쪽부터 놓고 넘치면 다음 줄로. 돌려주는 값: 쓴 높이
local function DrawChips()
  local list = {}
  for _, ps in ipairs(ns.db.presets) do
    if ps.fav then
      list[#list + 1] = { "★ " .. ps.name, ns.Presets.Active(ps) and "selected" or "secondary", function(btn)
        if btn == "RightButton" then V.Pane("preset", ps) else ns.Presets.Use(ps) end
      end, "조건 묶음", "클릭: 이 묶음으로 바꾸기 · 오른쪽 클릭: 묶음 고치기" }
    end
  end
  for _, cd in ipairs(ns.db.conds) do
    list[#list + 1] = { ns.Filter.Label(cd), cd.on and "selected" or "secondary", function(btn)
      if btn == "RightButton" then V.Pane("cond", cd) else ns.Filter.Set(cd, "on", not cd.on) end
    end, "조건", "클릭: 켬·끔 · 오른쪽 클릭: 고치기·지우기" }
  end
  local tail = { { "+ 던전·키워드", "secondary", function() V.Pane(V.pane ~= "cond" and "cond" or nil) end } }
  tail[2] = { "채널 " .. ns.Watch.Count() .. "개", "secondary", function() V.Pane(V.pane ~= "chan" and "chan" or nil) end }
  local _, _, joined = ns.Group.State()
  tail[4] = { "내 파티 " .. joined .. "명", "secondary", function() V.Pane(V.pane ~= "party" and "party" or nil) end }
  tail[3] = { ns.db.mode == "all" and "던전+키워드 모두 맞으면" or "하나라도 맞으면", "secondary", function()
    ns.db.mode = ns.db.mode == "all" and "any" or "all"
    ns.Filter.Done()
  end }
  tail[5] = { "조건 묶음", "secondary", function() V.Pane(V.pane ~= "preset" and "preset" or nil) end }
  for _, x in ipairs(tail) do list[#list + 1] = x end
  local w = (tonumber(f:GetWidth()) or V.W) - PAD * 2
  local x, row, used = 0, 0, 0
  for i, d in ipairs(list) do
    local b = Chip(i)
    b.fn, b.tipA, b.tipB = d[3], d[4], d[5]
    b:SetLabel(d[1])
    b:SetKind(d[2])
    local bw = math.max(48, (tonumber(b.cText:GetStringWidth()) or 0) + 20)
    if x > 0 and x + bw > w then x, row = 0, row + 1 end
    b:SetWidth(bw)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + x, -(HEAD + 10 + row * (CHIP_H + 6)))
    b:Show()
    x = x + bw + 6
    used = i
  end
  for i = used + 1, #f.chips do f.chips[i]:Hide() end
  return 10 + (row + 1) * (CHIP_H + 6) + 4
end

-- 조건 고치기 칸 ----------------------------------------------------------------

local function Has(d, q)
  if q == "" then return true end
  for _, list in ipairs({ d.ko or {}, d.koW or {}, d.en or {} }) do
    for _, w in ipairs(list) do if string.find(w, q, 1, true) then return true end end
  end
  return false
end

local function CondItems()
  local T = ns.S().T
  local X = ns.Dict
  local out = {}
  if #ns.db.conds > 0 then out[1] = { head = true, key = "h1", title = "내 조건 (왼쪽 네모: 켬·끔)" } end
  for _, cd in ipairs(ns.db.conds) do
    out[#out + 1] = { key = cd, cd = cd, check = cd.on and true or false, title = ns.Filter.Label(cd),
      right = cd.k == "x" and "제외" or (cd.alert == false and "알림 없음" or "알림"), color = cd.on and T.text or T.muted }
  end
  local ban = {}
  for g, name in pairs(ns.db.block) do ban[#ban + 1] = { key = "b" .. g, ban = g, title = tostring(name), right = "차단" } end
  for g, name in pairs(ns.Act.hidden) do
    if not ns.db.block[g] then ban[#ban + 1] = { key = "b" .. g, ban = g, title = tostring(name), right = "이번 접속만" } end
  end
  if #ban > 0 then
    table.sort(ban, function(a, b) return a.title < b.title end)
    out[#out + 1] = { head = true, key = "h3", title = "숨긴 사람 (누르면 다시 보기)" }
    for _, it in ipairs(ban) do out[#out + 1] = it end
  end
  local q = string.lower((f.cond.input:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""))
  out[#out + 1] = { head = true, key = "h2", title = "던전 (누르면 조건에 넣기)" }
  for _, g in ipairs(X.groups) do
    if not g.amb and Has(g, q) and not ns.Filter.Find("d", g[1]) then
      out[#out + 1] = { key = "d" .. g[1], add = g[1], title = g[2], right = "모든 구역" }
    end
  end
  for _, d in ipairs(X.dungeons) do
    if Has(d, q) and not ns.Filter.Find("d", d[1]) then
      out[#out + 1] = { key = "d" .. d[1], add = d[1], title = d[4], right = d.raid and "공격대" or (d[2] .. "~" .. d[3]) }
    end
  end
  return out
end

local function RefreshCond()
  local c = f.cond
  c.list:SetItems(CondItems(), true)
  local cd = V.cd
  if cd and select(2, ns.Filter.Find(cd.k, cd.k == "d" and cd.id or cd.text)) == nil then cd = nil V.cd = nil end
  c.list:Select(cd)
  for _, b in ipairs(c.opts) do b:SetShown(cd ~= nil and b.when(cd)) end
  c.hint:SetShown(cd == nil)
  if not cd then return end
  local prev
  for _, b in ipairs(c.opts) do
    if b:IsShown() then
      if b.get then b:SetKind(b.get(cd) and "selected" or "secondary") end
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", c.card.body, "BOTTOMLEFT", 0, 0) end
      prev = b
    end
  end
end

local function AddTyped(k)
  local t = f.cond.input:GetText() or ""
  local cd = ns.Filter.Add(k, t)
  if cd then
    V.cd = cd
    f.cond.input:SetText("")
    f.cond.input:ClearFocus()
  end
end

local function BuildCond()
  local s, K = ns.S(), ns.Kit()
  local T = s.T
  local c = { opts = {} }
  f.cond = c
  c.card = K.Section(f.body, "조건 고치기")
  c.card:AddHeadButton("닫기", "secondary", 52, function() V.Pane(nil) end)
  c.card:AddHeadButton("내 줄임말", "secondary", 68, function() V.Pane("alias") end)
  local b = c.card.body
  c.input = s.Input(b, 200, 26)
  c.input:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  c.input:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.ph = s.Text(c.input, false, s.TYPE.caption, T.muted)
  c.ph:SetPoint("LEFT", c.input, "LEFT", 8, 0)
  c.ph:SetText("던전 찾기 또는 키워드 쓰기 (예: 탱 구함)")
  c.input:SetScript("OnTextChanged", function(e)
    c.ph:SetShown((e:GetText() or "") == "")
    if not c.list then return end
    c.list.off = 0
    ns.Safe("던전 찾기", RefreshCond)
  end)
  c.input:SetScript("OnEnterPressed", function() ns.Safe("키워드 넣기", AddTyped, "w") end)
  c.addW = s.NewButton(b, "키워드로 넣기", "primary", 104, 26)
  c.addW:SetPoint("TOPLEFT", c.input, "BOTTOMLEFT", 0, -6)
  c.addW:SetScript("OnClick", function() ns.Safe("키워드 넣기", AddTyped, "w") end)
  c.addX = s.NewButton(b, "제외 단어로 넣기", "secondary", 116, 26)
  c.addX:SetPoint("LEFT", c.addW, "RIGHT", 6, 0)
  c.addX:SetScript("OnClick", function() ns.Safe("제외 단어 넣기", AddTyped, "x") end)
  c.host = CreateFrame("Frame", nil, b)
  c.host:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -66)
  c.host:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 32)
  c.list = K.List(c.host, { rowH = 30, rightW = 70,
    onCheck = function(it) if it.cd then ns.Filter.Set(it.cd, "on", not it.cd.on) end end,
    onSelect = function(it)
      if it.ban then ns.Act.Unblock(it.ban)
      elseif it.add then V.cd = ns.Filter.Add("d", it.add) elseif it.cd then V.cd = it.cd end
      RefreshCond()
    end })
  c.hint = s.Text(b, false, s.TYPE.caption, T.muted)
  c.hint:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 6)
  c.hint:SetText("내 조건을 누르면 여기서 고치거나 지웁니다.")
  local function Opt(label, w, when, get, fn)
    local o = s.NewButton(b, label, "secondary", w, 26)
    o.when, o.get = when, get
    o:SetScript("OnClick", function() if V.cd then ns.Safe("조건 고치기", fn, V.cd) RefreshCond() end end)
    c.opts[#c.opts + 1] = o
  end
  local function Word(cd) return cd.k == "w" end
  Opt("알림", 42, function(cd) return cd.k ~= "x" end, function(cd) return cd.alert ~= false end,
    function(cd) ns.Filter.Set(cd, "alert", cd.alert == false) end)
  Opt("부분 일치", 64, Word, function(cd) return cd.part ~= false end, function(cd) ns.Filter.Set(cd, "part", cd.part == false) end)
  Opt("대소문자", 62, Word, function(cd) return cd.case end, function(cd) ns.Filter.Set(cd, "case", not cd.case) end)
  Opt("지우기", 50, function() return true end, nil, function(cd) ns.Filter.Remove(cd) V.cd = nil end)
end

-- 채널 칸 ---------------------------------------------------------------------

local function RefreshChan()
  local c = f.chan
  local T = ns.S().T
  local out = {}
  for _, x in ipairs(ns.Watch.Channels()) do
    out[#out + 1] = { key = x.key, check = x.on, title = x.name, right = x.joined and "" or "지금 없음", color = x.on and T.text or T.muted }
  end
  c.list:SetItems(out, true)
  local inn = ns.Watch.InLfg()
  c.join:SetShown(not inn)
  c.note:SetText(inn and "'파티찾기' 채널에 들어가 있습니다." or "한국 이용자가 모집 글을 올리는 채널입니다.")
end

local function BuildChan()
  local s, K = ns.S(), ns.Kit()
  local c = {}
  f.chan = c
  c.card = K.Section(f.body, "감시할 채널")
  c.card:AddHeadButton("닫기", "secondary", 52, function() V.Pane(nil) end)
  local b = c.card.body
  c.host = CreateFrame("Frame", nil, b)
  c.host:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  c.host:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 56)
  local function Flip(it)
    ns.Watch.SetChan(it.key, not ns.Watch.ChanOn(it.key))
    RefreshChan()
  end
  c.list = K.List(c.host, { rowH = 30, rightW = 70, onCheck = Flip, onSelect = function(it) c.list.sel = nil Flip(it) end })
  c.join = s.NewButton(b, "'파티찾기' 채널 들어가기", "secondary", 170, 26)
  c.join:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 20)
  c.join:SetScript("OnClick", function() ns.Safe("채널 들어가기", ns.Watch.JoinLfg) end)
  c.note = s.Text(b, false, s.TYPE.caption, s.T.muted)
  c.note:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 2)
end

-- 내 파티 칸 ------------------------------------------------------------------

local function RefreshParty()
  local c = f.party
  local T = ns.S().T
  local G = ns.Group
  local out = { { head = true, key = "h1", title = "모인 사람 (누르면 역할 바꾸기)" } }
  local inside = {}
  for _, m in ipairs(G.Members()) do
    inside[m.guid] = true
    local ct = ns.Act.Contact(m.guid)
    local role = m.role and (G.RoleName(m.role) .. (m.game and "" or " (직접 정함)")) or "역할 미정"
    if not m.role and ct and ct.role then role = role .. " (글: " .. G.RoleName(ct.role) .. ")" end
    out[#out + 1] = { key = m.guid, m = m, title = m.name .. (m.me and " (나)" or ""),
      sub = (m.lv and ("레벨 " .. m.lv) or "레벨 모름") .. (m.cls and (" " .. m.cls) or ""), right = role, color = m.role and T.text or T.text2 }
  end
  local head = false
  for _, x in ipairs(ns.Act.Recent()) do
    if not inside[x.guid] then
      if not head then out[#out + 1] = { head = true, key = "h2", title = "최근 연락한 사람" } head = true end
      local post
      for _, p in ipairs(ns.Feed.posts) do if p.guid == x.guid then post = p.id break end end
      out[#out + 1] = { key = x.guid, post = post, dim = post == nil, title = x.c.name, sub = ns.Act.StateText(x.guid) or "", right = V.Ago(x.t), color = T.text2 }
    end
  end
  c.list:SetItems(out, true)
  c.miss:SetText(G.MissText())
  for _, b in ipairs(c.want) do b:SetLabel(G.RoleName(b.role) .. " " .. (ns.db.want[b.role] or 0)) end
end

local function BuildParty()
  local s, K = ns.S(), ns.Kit()
  local c = { want = {} }
  f.party = c
  c.card = K.Section(f.body, "내 파티")
  c.card:AddHeadButton("닫기", "secondary", 52, function() V.Pane(nil) end)
  local b = c.card.body
  c.miss = s.Text(b, true, s.TYPE.bodyS, s.T.accentText)
  c.miss:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  c.miss:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.host = CreateFrame("Frame", nil, b)
  c.host:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -24)
  c.host:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 52)
  c.list = K.List(c.host, { twoLine = true, rightW = 130, onSelect = function(it)
    c.list.sel = nil
    if it.post then V.Select(it.post) return end -- 최근 연락한 사람: 글이 남아 있으면 그 글로
    if it.m then ns.Group.Cycle(it.m) end
    RefreshParty()
  end })
  c.cap = s.Text(b, false, s.TYPE.caption, s.T.muted)
  c.cap:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 32)
  c.cap:SetText("바라는 구성 (누르면 하나씩 늘고, 5 다음은 0)")
  local prev
  for _, x in ipairs(ns.Group.ROLES) do
    local w = s.NewButton(b, x[2], "secondary", 72, 26)
    w.role = x[1]
    if prev then w:SetPoint("LEFT", prev, "RIGHT", 6, 0) else w:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0) end
    w:SetScript("OnClick", function()
      ns.db.want[x[1]] = ((tonumber(ns.db.want[x[1]]) or 0) + 1) % 6
      ns.Changed()
      RefreshParty()
    end)
    c.want[#c.want + 1] = w
    prev = w
  end
end

-- 문구 고치기 칸 ----------------------------------------------------------------

local function RefreshTalk()
  local c = f.talk
  local out = {}
  for i, t in ipairs(ns.db.talk) do out[i] = { key = i, title = t } end
  c.list:SetItems(out, true)
  c.list:Select(c.cur)
  c.save:SetShown(c.cur ~= nil)
  c.del:SetShown(c.cur ~= nil)
end

local function BuildTalk()
  local s, K = ns.S(), ns.Kit()
  local c = {}
  f.talk = c
  c.card = K.Section(f.body, "귓속말 문구")
  c.card:AddHeadButton("닫기", "secondary", 52, function() V.Pane(nil) end)
  local b = c.card.body
  c.input = s.Input(b, 200, 26)
  c.input:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  c.input:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.input:SetMaxBytes(ns.Act.MAXLEN + 1)
  local function Typed()
    local t = (c.input:GetText() or ""):gsub("[\r\n|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return t ~= "" and t or nil
  end
  local function Btn(label, kind, w, fn)
    local x = s.NewButton(b, label, kind, w, 26)
    x:SetScript("OnClick", function() ns.Safe("문구 " .. label, fn) RefreshTalk() end)
    return x
  end
  c.add = Btn("새로 넣기", "primary", 76, function()
    local t = Typed()
    if t and #ns.db.talk < 12 then
      ns.db.talk[#ns.db.talk + 1] = t
      c.cur = nil
      c.input:SetText("")
      c.input:ClearFocus()
    end
  end)
  c.add:SetPoint("TOPLEFT", c.input, "BOTTOMLEFT", 0, -6)
  c.save = Btn("고친 글 저장", "secondary", 88, function()
    local t = Typed()
    if t and c.cur then ns.db.talk[c.cur] = t end
  end)
  c.save:SetPoint("LEFT", c.add, "RIGHT", 6, 0)
  c.del = Btn("지우기", "secondary", 50, function()
    if c.cur then
      table.remove(ns.db.talk, c.cur)
      c.cur = nil
      c.input:SetText("")
    end
  end)
  c.del:SetPoint("LEFT", c.save, "RIGHT", 6, 0)
  c.host = CreateFrame("Frame", nil, b)
  c.host:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -66)
  c.host:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 34)
  c.list = K.List(c.host, { rowH = 30, onSelect = function(it)
    c.cur = it.key
    c.input:SetText(ns.db.talk[it.key])
    RefreshTalk()
  end })
  c.hint = s.Text(b, false, s.TYPE.caption, s.T.muted)
  c.hint:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 2)
  c.hint:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.hint:SetText("{던전} {역할} {레벨}은 자동으로 채웁니다. 내 역할은 [내 파티]에서 정하고, 모르는 값이 있는 문구는 목록에서 빠집니다.")
end

-- 조건 묶음 칸 -----------------------------------------------------------------

-- 입력칸 하나와 단추 줄, 목록, 아래 안내 글로 된 칸의 틀
local function InputPane(key, title, ph)
  local s, K = ns.S(), ns.Kit()
  local c = {}
  f[key] = c
  c.card = K.Section(f.body, title)
  c.card:AddHeadButton("닫기", "secondary", 52, function() V.Pane(nil) end)
  local b = c.card.body
  c.input = s.Input(b, 200, 26)
  c.input:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  c.input:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.ph = s.Text(c.input, false, s.TYPE.caption, s.T.muted)
  c.ph:SetPoint("LEFT", c.input, "LEFT", 8, 0)
  c.ph:SetText(ph)
  c.input:SetScript("OnTextChanged", function(e) c.ph:SetShown((e:GetText() or "") == "") end)
  c.host = CreateFrame("Frame", nil, b)
  c.host:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -34)
  c.host:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 50)
  c.hint = s.Text(b, false, s.TYPE.caption, s.T.muted)
  c.hint:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 32)
  c.hint:SetPoint("RIGHT", b, "RIGHT", 0, 0)
  c.row = {}
  function c.Button(label, kind, w, fn)
    local x = s.NewButton(b, label, kind, w, 26)
    local prev = c.row[#c.row]
    if prev then x:SetPoint("LEFT", prev, "RIGHT", 6, 0) else x:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0) end
    x:SetScript("OnClick", function() ns.Safe(title .. " " .. label, fn) DRAW[key]() end)
    c.row[#c.row + 1] = x
    return x
  end
  return c, K
end

function DRAW.preset()
  local c = f.preset
  local T = ns.S().T
  local out = {}
  local ids, lv = ns.Presets.LevelFit()
  out[1] = { key = "lv", title = "내 레벨에 맞는 던전 넣기", right = #ids > 0 and (lv .. "레벨 · " .. #ids .. "곳") or "맞는 던전 없음", dim = #ids == 0 }
  if type(ns.db.before) == "table" then out[2] = { key = "back", title = "묶음을 쓰기 전 조건으로 되돌리기" } end
  out[#out + 1] = { head = true, key = "h", title = #ns.db.presets > 0 and "저장한 묶음 (누르면 바로 바뀜, 네모: 창 위에 단추로)" or "저장한 묶음이 없습니다" }
  for _, p in ipairs(ns.db.presets) do
    local act = ns.Presets.Active(p)
    out[#out + 1] = { key = p, p = p, check = p.fav and true or false, title = p.name, right = act and "쓰는 중" or ("조건 " .. #p.conds .. "개"),
      color = act and T.accentText or T.text }
  end
  if V.cd and not ns.Presets.Find(V.cd.name or "") then V.cd = nil end
  c.list:SetItems(out, true)
  c.list:Select(V.cd)
  c.del:SetShown(V.cd ~= nil)
  c.hint:SetText(c.msg or "이름을 쓰고 저장하면 지금 조건이 그대로 담깁니다. 같은 이름이면 바꿔 씁니다.")
end
local function BuildPreset()
  local c, K = InputPane("preset", "조건 묶음", "묶음 이름 (예: 수도원 탱커)")
  local function Save()
    local p, why = ns.Presets.Save(c.input:GetText())
    c.msg = why
    if p then
      V.cd = p
      c.input:SetText("")
      c.input:ClearFocus()
    end
  end
  c.input:SetScript("OnEnterPressed", function() ns.Safe("묶음 저장", Save) DRAW.preset() end)
  c.Button("지금 조건 저장", "primary", 100, Save)
  c.del = c.Button("묶음 지우기", "secondary", 84, function()
    if V.cd then ns.Presets.Remove(V.cd) V.cd = nil end
  end)
  c.list = K.List(c.host, { rowH = 30, rightW = 100,
    onCheck = function(it) if it.p then it.p.fav = not it.p.fav ns.Changed() DRAW.preset() end end,
    onSelect = function(it)
      c.msg = nil
      if it.key == "lv" then
        local n = ns.Presets.AddLevel()
        c.msg = n > 0 and (n .. "곳을 조건에 넣었습니다.") or "사전에 내 레벨에 맞는 던전이 없습니다."
      elseif it.key == "back" then ns.Presets.Back()
      elseif it.p then
        V.cd = it.p
        ns.Presets.Use(it.p)
      end
      DRAW.preset()
    end })
end

-- 내 줄임말 칸 -----------------------------------------------------------------

function DRAW.alias()
  local c = f.alias
  local out, mine = {}, {}
  for w, id in pairs(ns.db.alias) do mine[#mine + 1] = { key = "a" .. w, word = w, title = w .. " = " .. ns.Dict.Name(id), right = "지우기" } end
  table.sort(mine, function(a, b) return a.word < b.word end)
  if #mine > 0 then out[1] = { head = true, key = "h1", title = "내가 넣은 줄임말 (누르면 지움)" } end
  for _, it in ipairs(mine) do out[#out + 1] = it end
  out[#out + 1] = { head = true, key = "h2", title = "이 줄임말이 뜻하는 던전을 누르세요" }
  for _, g in ipairs(ns.Dict.groups) do if not g.amb then out[#out + 1] = { key = g[1], id = g[1], title = g[2], right = "모든 구역" } end end
  for _, d in ipairs(ns.Dict.dungeons) do out[#out + 1] = { key = d[1], id = d[1], title = d[4], right = d.raid and "공격대" or (d[2] .. "~" .. d[3]) } end
  c.list:SetItems(out, true)
  c.hint:SetText(c.msg or "글에 나온 줄임말을 위 칸에 쓰고 던전을 누르면 그 뒤로 알아봅니다.")
end
local function BuildAlias()
  local c, K = InputPane("alias", "내 줄임말", "줄임말 (두 글자 이상)")
  c.Button("조건으로 돌아가기", "secondary", 116, function() V.Pane("cond") end)
  c.list = K.List(c.host, { rowH = 30, rightW = 70, onSelect = function(it)
    c.list.sel = nil
    if it.word then
      ns.Presets.RemoveAlias(it.word)
      c.msg = "'" .. it.word .. "'을(를) 지웠습니다."
    elseif it.id then
      local ok, msg = ns.Presets.AddAlias(c.input:GetText(), it.id)
      c.msg = msg
      if ok then
        c.input:SetText("")
        c.list.off = 0
      end
    end
    DRAW.alias()
  end })
end

-- 오른쪽 칸 바꾸기: nil 자세히 / "cond" 조건 / "chan" 채널 / "party" 내 파티 / "talk" 문구 / "preset" 묶음 / "alias" 줄임말
--   cd = 처음 골라 둘 것(조건 또는 묶음)
local BUILD = { cond = BuildCond, chan = BuildChan, party = BuildParty, talk = BuildTalk, preset = BuildPreset, alias = BuildAlias }
DRAW.cond, DRAW.chan, DRAW.party, DRAW.talk = RefreshCond, RefreshChan, RefreshParty, RefreshTalk
function V.Pane(which, cd)
  if not f then return end
  V.pane, V.cd = which, cd
  if which and not f[which] then BUILD[which]() end
  for k in pairs(BUILD) do
    local c = f[k]
    if c then
      c.card:ClearAllPoints()
      c.card:SetAllPoints(f.P.detailCard)
      c.card:SetShown(which == k)
    end
  end
  f.P.detailCard:SetShown(which == nil)
  V.Refresh()
end

-- 자세히 ----------------------------------------------------------------------

-- 귓속말·초대를 누른 결과 알림. 한 번 더 눌러야 하면 V.note가 그 글에 남습니다.
local function Did(p, ok, msg)
  V.note = not ok and msg and { id = p.id, text = msg } or nil
  V.Refresh()
end
function V.Whisper(p, text)
  local ok, msg = ns.Act.Whisper(p, text)
  Did(p, ok, msg)
  return ok
end
function V.Invite(p)
  local ok, msg = ns.Act.Invite(p)
  Did(p, ok, msg)
  return ok
end

-- 보낼 글 칸에 글 넣기(칸에 커서가 있어도 바꿈)
function V.SetDraft(t)
  V.draft, V.copy = t, false
  if f.P.detail.inBox then f.P.detail.inBox:SetText(t) end
end

-- 이름 복사: 애드온은 클립보드에 직접 넣을 수 없어, 이름을 골라 둔 칸을 보여 주고 Ctrl+C는 사용자가 누름
function V.CopyName(p)
  if V.sel ~= p.id or V.pane then V.Select(p.id) end
  V.copy = true
  V.Refresh()
  local e = f.P.detail.inBox
  if not e then return end
  e:SetText(p.name)
  e:SetFocus()
  e:HighlightText()
end

function V.Menu(p)
  local M = rawget(_G, "MenuUtil")
  if type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then V.Select(p.id) return end
  M.CreateContextMenu(f, function(_, root)
    root:CreateTitle(p.name)
    local w = root:CreateButton("귓속말")
    for _, t in ipairs(ns.Act.Texts(p)) do
      w:CreateButton(t, function()
        if not V.Whisper(p, t) then
          -- 확인이 필요하면 그 글을 골라 보낼 글과 알림을 보여 줌(고르기가 알림을 비우고, 한 번 더 누르기도 새로 셈)
          V.Select(p.id)
          ns.Act.Disarm()
          V.SetDraft(t)
          V.Whisper(p, t)
        end
      end)
    end
    root:CreateButton("파티 초대", function()
      if not V.Invite(p) then
        V.Select(p.id)
        ns.Act.Disarm()
        V.Invite(p)
      end
    end)
    root:CreateButton("이름 복사", function() V.CopyName(p) end)
    root:CreateDivider()
    local fix = root:CreateButton("이 글 분류 고치기")
    for _, k in ipairs({ "recruit", "seek", "full", "mention" }) do
      fix:CreateButton(INTENT[k] or "잡담", function() ns.Feed.Fix(p, k) end)
    end
    root:CreateButton("모르는 줄임말 알려 주기", function() V.Pane("alias") end)
    root:CreateButton("이 사람 글 숨기기 (이번 접속만)", function() ns.Act.Hide(p) end)
    root:CreateButton("차단 목록에 넣기", function() ns.Act.Block(p) end)
  end)
end

local function DrawDetail()
  local p = V.sel and ns.Feed.Get(V.sel)
  if not p then
    f.P.detail:ShowItem({ empty = "왼쪽에서 글을 누르면 전체 내용이 나옵니다." })
    return
  end
  local T = ns.S().T
  local kv = {}
  if #p.r.dungeons > 0 then kv[#kv + 1] = { "던전", table.concat(p.r.dungeons, ", ") } end
  local roles = V.Roles(p)
  if roles ~= "" then kv[#kv + 1] = { p.r.intent == "seek" and "역할" or "구하는 역할", roles } end
  if p.r.now then kv[#kv + 1] = { "인원", p.r.now .. " / " .. p.r.max } end
  if p.r.lvMin then kv[#kv + 1] = { "글에 적힌 레벨", p.r.lvMax and (p.r.lvMin .. "~" .. p.r.lvMax) or tostring(p.r.lvMin) } end
  kv[#kv + 1] = { "올린 횟수", p.n .. "번" }
  local ct = ns.Act.Contact(p.guid)
  local ws, is = ns.Act.WhisperText(p.guid), ns.Act.InviteText(p.guid)
  if ws then kv[#kv + 1] = { "귓속말", ws, T.accentText } end
  if is then kv[#kv + 1] = { "초대", is, T.accentText } end
  local badge = p.closed and { "마감", T.muted } or (V.Sure(p) and { INTENT[p.r.intent], T.accentText }) or { "분류 확실하지 않음", T.muted }
  local text = V.Mark(p)
  if ct and ct.rt and ct.r then text = text .. "\n" .. Hex(T.info) .. "답장: " .. ns.Feed.Show(ct.rt) .. "|r" end
  if V.note and V.note.id == p.id then text = text .. "\n" .. Hex(T.warning) .. V.note.text .. "|r" end
  local texts = ns.Act.Texts(p)
  local list = {}
  for i, t in ipairs(texts) do list[i] = { key = i, title = t, talk = t } end
  list[#list + 1] = { key = "edit", title = "문구 고치기", right = "›" }
  if V.draft == nil then V.draft = texts[1] or "" end
  local D = f.P.detail
  -- 늘 칸에 보이는 글을 그대로 보냄. 이름 복사 중이면 먼저 보낼 글로 되돌리기만 함
  local function Send()
    if V.copy then V.SetDraft(V.draft or "") V.Refresh() return end
    V.Whisper(p, D.inBox:GetText())
  end
  D:ShowItem({ title = p.name, sub = V.WhoText(p) .. " · " .. (p.cn or "?") .. " · " .. V.Ago(p.t), badges = { badge }, kv = kv, text = text,
    input = V.copy and { label = "이름 (Ctrl+C로 복사)", text = p.name, onCommit = function() end }
      or { label = "보낼 귓속말 (Enter로도 보냄)", text = V.draft, hint = "보낼 글을 쓰세요", onCommit = Send },
    list = list, listTitle = "문구 고르기", listKeepOff = true,
    onPick = function(it)
      D.sub_.sel = nil
      if it.key == "edit" then V.Pane("talk") return end
      ns.Act.Disarm()
      V.SetDraft(it.talk)
      V.Refresh()
    end,
    buttons = { { "귓속말 보내기", "primary", Send, 104 }, { "파티 초대", "secondary", function() V.Invite(p) end, 84 },
      { "더 보기", "secondary", function() V.Menu(p) end, 64 } } })
  if not D.pfHook then
    D.pfHook = true
    D.inBox:HookScript("OnTextChanged", function(e) if not V.copy then V.draft = e:GetText() or "" end end)
    D.inBox:HookScript("OnEditFocusLost", function(e)
      if V.copy then
        V.copy = false
        e:SetText(V.draft or "")
        V.Refresh()
      end
    end)
  end
end

-- 창 그리기 -------------------------------------------------------------------

local function RefreshHead()
  local s = ns.S()
  local T = s.T
  local run = ns.Watch.running
  s.SetPill(f.state, ns.Watch.StateText(), run and (ns.Watch.limited and T.warning or T.accentText) or T.muted)
  local all = ns.Feed.Unread()
  f.un:SetShown(all > 0)
  if all > 0 then s.SetPill(f.un, "안 읽음 " .. all, T.accentText) end
  f.stop:SetLabel(ns.db.watching and "감시 중지" or "감시 시작")
end

local function RefreshList()
  local L = f.P.list
  local posts = ns.Feed.posts
  local items = {}
  local st, _, n = ns.Group.State()
  local hs, hn = ns.Feed.Party()
  local hid = 0
  for _, p in ipairs(posts) do
    if ns.Feed.Hidden(p, hs, hn) then hid = hid + 1 else items[#items + 1] = Item(p, st, n) end
  end
  -- 아래로 넘겨 보는 중이면 새 글이 와도 보던 줄이 밀리지 않게
  local top = L.off > 0 and L.items[L.off + 1]
  if top then for i, it in ipairs(items) do if it.key == top.key then L.off = i - 1 break end end end
  L.sel = V.sel
  L:SetEmpty(not ns.db.watching and "감시를 멈춘 상태입니다. 위의 [감시 시작]을 누르면 다시 모읍니다."
    or ns.Filter.Count() == 0 and "아직 모은 글이 없습니다. 조건이 없으면 던전 모집 글을 모두 모읍니다."
    or "조건에 맞는 글이 아직 없습니다. 작은 아이콘으로 줄여 두어도 계속 찾습니다.")
  L:SetItems(items, true)
  f.P.listCard:SetTitle("모집 글  " .. #items .. (hid > 0 and ("  (숨김 " .. hid .. ")") or ""))
  f.topBtn:SetShown(L.off > 0)
end

function V.Refresh()
  if not (f and f:IsShown()) then return end
  RefreshHead()
  local h = DrawChips()
  if f.chipH ~= h then
    f.chipH = h
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(HEAD + h))
    f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, PAD)
  end
  RefreshList()
  if V.pane then DRAW[V.pane]() else DrawDetail() end
end

-- 1초 이상 보인 줄을 읽음으로
local seen, acc = {}, 0
function V.Track(dt)
  acc = acc + (tonumber(dt) or 0)
  if acc < 0.2 then return end
  acc = 0
  if not f or not f:IsVisible() then return end
  local now, cur, did = GetTime(), {}, false
  for _, r in ipairs(f.P.list.rows) do
    local id = r:IsShown() and r.item and r.item.key
    local p = id and ns.Feed.Get(id)
    if p and p.unread then
      cur[id] = seen[id] or now
      if now - cur[id] >= V.READ_SEC then
        ns.Feed.Read(id)
        cur[id] = nil
        did = true
      end
    end
  end
  seen = cur
  if did then ns.Changed() end
end

function V.Select(id)
  if V.sel ~= id then
    V.draft, V.note, V.copy = nil, nil, false
    ns.Act.Disarm()
    -- 쓰던 칸에 커서가 남아 있으면 앞사람에게 쓰던 글이 그대로 남으므로 커서를 뺌
    if f.P.detail.inBox then f.P.detail.inBox:ClearFocus() end
  end
  V.sel = id
  ns.Feed.Read(id)
  if V.pane then V.Pane(nil) else V.Refresh() end
  ns.Changed()
end

-- 안 읽은 글을 온 순서대로(가장 오래된 것부터) 하나씩
function V.NextUnread()
  local L = f.P.list
  for i = #L.items, 1, -1 do
    local p = ns.Feed.Get(L.items[i].key)
    if p and p.unread then
      local fit = math.max(1, L:Fit())
      if i <= L.off or i > L.off + fit then L.off = math.max(0, i - math.ceil(fit / 2)) end
      V.Select(p.id)
      return p
    end
  end
end

local function Place()
  local d = ns.db.win
  f:SetSize(math.max(V.MIN_W, tonumber(d.w) or V.W), math.max(V.MIN_H, tonumber(d.h) or V.H))
  f:ClearAllPoints()
  if type(d.p) == "string" and type(d.x) == "number" and type(d.y) == "number" then
    f:SetPoint(d.p, UIParent, d.rp or d.p, d.x, d.y)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
end

local function SavePlace(p, rp, x, y)
  local d = ns.db.win
  d.p, d.rp, d.x, d.y = p, rp, x, y
end

local function Build()
  local s, K = ns.S(), ns.Kit()
  local T = s.T
  f = CreateFrame("Frame", "AzerothCompanionPartyFinderFrame", UIParent)
  f:Hide()
  V.frame = f
  f.chips = {}
  Place()
  s.Window(f, { title = "파티 찾기", onMoved = SavePlace, onClose = ns.Minimize })
  f.cClose:SetLabel("–")
  Tip(f.cClose, "아이콘으로 최소화", "감시는 계속됩니다.")
  f.state = s.Pill(f)
  f.state:SetPoint("LEFT", f.cTitle, "RIGHT", 12, 0)
  f.un = s.Pill(f)
  f.un:SetPoint("LEFT", f.state, "RIGHT", 6, 0)
  f.set = s.NewButton(f, "알림 설정", "secondary", 72, 24)
  f.set:SetPoint("RIGHT", f.cClose, "LEFT", -6, 0)
  f.set:SetScript("OnClick", ns.OpenSettings)
  f.stop = s.NewButton(f, "감시 중지", "secondary", 72, 24)
  f.stop:SetPoint("RIGHT", f.set, "LEFT", -6, 0)
  f.stop:SetScript("OnClick", function() ns.SetWatching(not ns.db.watching) end)
  f.body = CreateFrame("Frame", nil, f)
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(HEAD + 46))
  f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, PAD)
  f.P = K.ListDetail(f.body, { ratio = 0.62, listTitle = "모집 글", detailTitle = "자세히", list = {
    twoLine = true, rightW = 60,
    onSelect = function(it) V.Select(it.key) end,
    onRight = function(it)
      local p = ns.Feed.Get(it.key)
      if p then V.Menu(p) end
    end,
    onEnter = function(row, it)
      local GT, p = rawget(_G, "GameTooltip"), ns.Feed.Get(it.key)
      if not (GT and p) then return end
      GT:SetOwner(row, "ANCHOR_CURSOR")
      GT:AddLine(p.name, 1, 1, 1)
      GT:AddLine(p.show, T.text2[1], T.text2[2], T.text2[3], true)
      GT:Show()
    end,
    onLeave = function() local GT = rawget(_G, "GameTooltip") if GT then GT:Hide() end end } })
  local c = f.P.listCard
  c:AddHeadButton("비우기", "secondary", 52, function() ns.Feed.Clear() V.sel = nil ns.Changed() end)
  c:AddHeadButton("모두 읽음", "secondary", 68, function() ns.Feed.ReadAll() ns.Changed() end)
  c:AddHeadButton("안 읽은 글", "secondary", 72, V.NextUnread)
  f.topBtn = c:AddHeadButton("최신", "secondary", 44, function() f.P.list.off = 0 V.Refresh() end)
  -- 크기 바꾸기(오른쪽 아래 모서리)
  f:SetResizable(true)
  pcall(f.SetResizeBounds, f, V.MIN_W, V.MIN_H, 1300, 900)
  f.grip = CreateFrame("Button", nil, f)
  f.grip:SetSize(16, 16)
  f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  f.grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    ns.db.win.w, ns.db.win.h = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
    local p, _, rp, x, y = f:GetPoint()
    SavePlace(p, rp, x, y)
    ns.Changed()
  end)
  f:SetScript("OnUpdate", function(_, dt) ns.Safe("읽음 확인", V.Track, dt) end)
  -- ESC는 창을 바로 숨기므로, 우리가 숨긴 것이 아니면 아이콘으로. (화면 전체를 숨길 때는 IsShown이 그대로라 해당 없음)
  f:SetScript("OnHide", function(self)
    seen = {}
    if not self:IsShown() and ns.db.view == "win" and not V.hiding then ns.SetView("icon") end
  end)
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "AzerothCompanionPartyFinderFrame") end
end

function V.SetShown(on)
  if on and not f then Build() end
  if not f then return end
  if on then
    if not f:IsShown() then
      f.P.list.off = 0 -- 열 때는 가장 새 글부터
      f:Show()
    end
    V.Refresh()
  elseif f:IsShown() then
    V.hiding = true
    f:Hide()
    V.hiding = false
  end
end

function V.ResetPlace()
  ns.db.win = {}
  if f then Place() ns.Changed() end
end
