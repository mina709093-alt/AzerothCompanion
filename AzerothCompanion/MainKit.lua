-- (0.5.0) 공통 페이지 틀 (Page Kit) — 메인 창의 모든 페이지는 이 부품으로만 조립합니다 (research/main_ui/14_PAGE_KIT.md)
--   사용자(2026-12-11): 기준 화면은 홈-요약 · 모험-파티 · 설정-모듈. 글을 흩뿌리지 말고 카드로 정돈.
--   디자인을 바꿀 때는 이 파일만 고칩니다. 페이지 파일은 "무엇을 보여 줄지(자료)"만 갖습니다.
-- 틀 3가지
--   Kit.Dashboard(parent, opts)   (선택) 도구줄 + 숫자 칸 줄 + 가운데 내용 + (선택) 오른쪽 정보 레일 (홈 › 요약)
--   Kit.ListDetail(parent, opts)  (선택) 도구줄 + (선택) 숫자 칸 줄 + 목록 카드 + 상세 카드  (모험 › 파티)
--   Kit.Settings(parent, opts)    묶음 제목 + 설정 줄 카드(제목·설명 / 선택 단추)            (설정 › 모듈·화면)
-- 부품
--   Kit.Section(parent, title)    머리(제목 + 오른쪽 단추·알약 자리)가 있는 카드. c.body에 내용
--   Kit.StatRow(parent, n)        숫자 칸 n개. row:Set(i, 라벨, 값, 설명, 값 색)
--   Kit.List(parent, opts)        줄 풀 + 휠 넘기기 + 고른 줄 + 체크 + 빈 목록 안내. L:SetItems(items)
--   Kit.Detail(parent)            제목·부제·핵심 값 표·설명 글·단추 줄. D:Show* 함수들
--   Kit.Toolbar(parent)           알약 필터·검색칸·오른쪽 주 단추
--   Kit.Rail(parent)              오른쪽 정보 레일(캡션 블록·진행 막대·바로 가기 단추)
--   Kit.SettingRow(parent, def)   설정형 한 줄
-- 모든 틀은 parent의 OnSizeChanged에 맞춰 스스로 다시 배치합니다(창 크기를 바꿔도 비율 유지).
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe

local K = {}
ns.Kit = K

K.GAP = 10          -- 카드 사이
K.PAD = 12          -- 카드 안 여백
K.HEAD = 36         -- 카드 머리 높이
K.ROW = 34          -- 목록 줄 높이
K.STAT_H = 84       -- 숫자 칸 높이
K.TOOL_H = 30       -- 도구줄 높이
K.SETTING_H = 58    -- 설정 줄 높이

local function S() return ns.Skin end

-- 폭·높이 (시험 환경처럼 앵커만 있고 크기가 0이면 메인 창 본문 크기로)
local function W(f)
  local w = f and f.GetWidth and tonumber(f:GetWidth()) or 0
  if w <= 0 and ns.MainBodyWidth then w = tonumber(ns.MainBodyWidth()) or 0 end
  return w > 0 and w or 696
end
local function H(f)
  local h = f and f.GetHeight and tonumber(f:GetHeight()) or 0
  if h <= 0 and ns.MainBodyHeight then h = tonumber(ns.MainBodyHeight()) or 0 end
  return h > 0 and h or 452
end
K.W, K.H = W, H

local function NoWrap(fs)
  if fs and fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
  return fs
end

-- parent 크기가 바뀌면 fn(parent)를 다시 부름 (여러 개 걸 수 있음)
local function OnSize(f, fn)
  if not (f and f.HookScript) then return end
  f.kitSize = f.kitSize or {}
  f.kitSize[#f.kitSize + 1] = fn
  if not f.kitSizeHooked then
    f.kitSizeHooked = true
    f:HookScript("OnSizeChanged", function(self)
      for _, g in ipairs(self.kitSize) do Safe("페이지 틀 배치", g, self) end
    end)
  end
end
K.OnSize = OnSize

-- 카드 ----------------------------------------------------------------------------

function K.Section(parent, title)
  local s = S()
  local T = s.T
  local c = s.Card(parent)
  c.head = NoWrap(s.Text(c, true, s.TYPE.section, T.text))
  c.head:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -11)
  c.headLine = c:CreateTexture(nil, "ARTWORK")
  c.headLine:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -K.HEAD)
  c.headLine:SetPoint("TOPRIGHT", c, "TOPRIGHT", -1, -K.HEAD)
  c.headLine:SetHeight(1)
  s.Solid(c.headLine, T.line, 1)
  c.body = CreateFrame("Frame", nil, c)
  c.headBtns = {}
  -- (0.5.13) 제목 오른쪽 끝 = 보이는 단추·알약 가운데 가장 왼쪽 것의 왼쪽 - 8 (길면 "…"로 줄임, 단추 밑으로 안 들어감)
  function c.FitHead(self)
    local left
    for i = #self.headBtns, 1, -1 do
      local b = self.headBtns[i]
      if b:IsShown() then left = b break end
    end
    if self.headPill and self.headPill:IsShown() then left = self.headPill end
    self.head:ClearAllPoints()
    self.head:SetPoint("TOPLEFT", self, "TOPLEFT", K.PAD, -11)
    if left then self.head:SetPoint("RIGHT", left, "LEFT", -8, 0)
    else self.head:SetPoint("RIGHT", self, "RIGHT", -K.PAD, 0) end
    pcall(self.head.SetJustifyH, self.head, "LEFT")
  end
  local function Refit(b)
    if b and b.HookScript then
      b:HookScript("OnShow", function() c:FitHead() end)
      b:HookScript("OnHide", function() c:FitHead() end)
    end
  end
  function c.SetTitle(self, t)
    local has = t ~= nil and t ~= false
    self.head:SetText(has and t or "")
    self:FitHead()
    self.head:SetShown(has)
    self.headLine:SetShown(has)
    self.body:ClearAllPoints()
    self.body:SetPoint("TOPLEFT", self, "TOPLEFT", K.PAD, has and -(K.HEAD + 8) or -K.PAD)
    self.body:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -K.PAD, K.PAD)
  end
  -- 머리 오른쪽 작은 단추 (오른쪽부터 차례로)
  function c.AddHeadButton(self, text, kind, w, fn)
    local b = s.NewButton(self, text, kind or "secondary", w or 64, 22)
    local prev = self.headBtns[#self.headBtns]
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", self, "TOPRIGHT", -8, -7) end
    b:SetScript("OnClick", function(bb) if fn then Safe("카드 단추 " .. tostring(text), fn, bb) end end)
    self.headBtns[#self.headBtns + 1] = b
    Refit(b)
    self:FitHead()
    return b
  end
  -- 머리 오른쪽 알약 (단추가 있으면 그 왼쪽)
  function c.SetHeadPill(self, text, col)
    if not self.headPill then
      self.headPill = s.Pill(self)
      local prev = self.headBtns[#self.headBtns]
      if prev then self.headPill:SetPoint("RIGHT", prev, "LEFT", -8, 0)
      else self.headPill:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -9) end
    end
    self.headPill:SetShown(text ~= nil and text ~= "")
    if text and text ~= "" then s.SetPill(self.headPill, text, col) end
    self:FitHead()
  end
  c:SetTitle(title)
  return c
end

-- 숫자 칸 줄 ------------------------------------------------------------------------

local function StatCard(parent)
  local s = S()
  local T = s.T
  local c = s.Card(parent, 120, K.STAT_H)
  c.label = NoWrap(s.Text(c, false, s.TYPE.caption, T.text2))
  c.label:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -10)
  c.label:SetPoint("RIGHT", c, "RIGHT", -10, 0)
  c.value = NoWrap(s.Text(c, true, 20, T.text))
  c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -4)
  c.value:SetPoint("RIGHT", c, "RIGHT", -10, 0)
  c.note = s.Text(c, false, s.TYPE.caption, T.muted)
  c.note:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -3)
  c.note:SetPoint("RIGHT", c, "RIGHT", -10, 0)
  pcall(c.note.SetWordWrap, c.note, true)
  pcall(c.note.SetMaxLines, c.note, 2)
  return c
end
K.StatCard = StatCard

function K.StatRow(parent, n)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(K.STAT_H)
  row.cards = {}
  for i = 1, n do row.cards[i] = StatCard(row) end
  function row.Layout(self)
    local w = W(self)
    local k = #self.cards
    local cw = math.floor((w - K.GAP * (k - 1)) / k)
    for i, c in ipairs(self.cards) do
      c:SetSize(cw, K.STAT_H)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", self, "TOPLEFT", (i - 1) * (cw + K.GAP), 0)
    end
    return cw
  end
  function row.Set(self, i, label, value, note, col)
    local c = self.cards[i]
    if not c then return end
    local s = S()
    c.label:SetText(label or "")
    c.value:SetText(value ~= nil and tostring(value) or "-")
    s.Ink(c.value, col or s.T.text)
    c.note:SetText(note or "")
  end
  OnSize(row, function(self) self:Layout() end)
  return row
end

-- 목록 ----------------------------------------------------------------------------
-- item = { key, title, sub, right, dot = 색, pill = { 글, 색 }, check = true/false/nil, dim = true(흐리게), icon = 텍스처,
--          head = true(구역 제목 줄: 카드 없이 작은 제목), bar = 0~1(0.5.17 줄 아래 얇은 진행 막대), barColor = 색 }
--   opts = { rowH, empty = "빈 목록 글", onSelect = function(item), onCheck = function(item, on), twoLine = true(부제를 둘째 줄) }

local function ListRow(L)
  local s = S()
  local T = s.T
  local r = CreateFrame("Button", nil, L)
  r:SetHeight(L.rowH - 4)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints(r)
  s.Solid(r.bg, T.bg3, 0.55)
  r.edge = s.Edge(r, T.line, 1)
  r.check = CreateFrame("Button", nil, r)
  r.check:SetSize(14, 14)
  r.check:SetPoint("LEFT", r, "LEFT", 10, 0)
  r.check.bg = r.check:CreateTexture(nil, "ARTWORK")
  r.check.bg:SetAllPoints(r.check)
  s.Solid(r.check.bg, T.bg1, 1)
  r.check.edge = s.Edge(r.check, T.lineStrong, 1)
  r.check.fill = r.check:CreateTexture(nil, "OVERLAY")
  r.check.fill:SetPoint("TOPLEFT", r.check, "TOPLEFT", 3, -3)
  r.check.fill:SetPoint("BOTTOMRIGHT", r.check, "BOTTOMRIGHT", -3, 3)
  s.Solid(r.check.fill, T.accent, 1)
  r.check:SetScript("OnClick", function(self)
    local row = self:GetParent()
    if row.item and L.onCheck then Safe("목록 체크", L.onCheck, row.item, not row.item.check) end
  end)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(L.rowH - 12, L.rowH - 12)
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetSize(7, 7)
  r.title = NoWrap(s.Text(r, true, s.TYPE.bodyS, T.text))
  r.sub = NoWrap(s.Text(r, false, s.TYPE.caption, T.text2))
  r.right = NoWrap(s.Text(r, false, s.TYPE.caption, T.text2))
  r.right:SetJustifyH("RIGHT")
  r.pill = s.Pill(r)
  -- (0.5.17) 줄 아래 얇은 진행 막대(가진 수 / 필요 수 등)
  r.barBg = r:CreateTexture(nil, "ARTWORK")
  r.barBg:SetHeight(3)
  s.Solid(r.barBg, T.bg4, 1)
  r.bar = r:CreateTexture(nil, "OVERLAY")
  r.bar:SetHeight(3)
  r.bar:SetPoint("TOPLEFT", r.barBg, "TOPLEFT", 0, 0)
  r.barBg:Hide()
  r.bar:Hide()
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(self, button)
    if not self.item then return end
    if button == "RightButton" and L.onRight then Safe("목록 오른쪽 클릭", L.onRight, self.item) return end
    if not self.item.head then L.sel = self.item.key end
    L:Redraw()
    if L.onSelect then Safe("목록 고르기", L.onSelect, self.item) end
  end)
  r:SetScript("OnEnter", function(self)
    self.edge:Color(T.lineStrong)
    if self.item and L.onEnter then Safe("목록 툴팁", L.onEnter, self, self.item) end
  end)
  r:SetScript("OnLeave", function(self)
    self.edge:Color(T.line)
    if L.onLeave then Safe("목록 툴팁 닫기", L.onLeave, self) end
  end)
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", function(_, d) L:Scroll(d) end)
  return r
end

local function DrawRow(L, r, it)
  local s = S()
  local T = s.T
  r.item = it
  -- 구역 제목 줄(it.head): 카드 없이 작은 제목 글만 (예: "미리 받기 3"). 누르면 onSelect만 부름(고른 줄은 그대로)
  r.bg:SetShown(not it.head)
  for i = 1, 4 do r.edge[i]:SetShown(not it.head) end
  local x = it.head and 2 or 10
  r.check:SetShown(it.check ~= nil)
  if it.check ~= nil then
    r.check.fill:SetShown(it.check and true or false)
    x = x + 22
  end
  r.icon:ClearAllPoints()
  r.icon:SetShown(it.icon ~= nil)
  if it.icon then
    r.icon:SetPoint("LEFT", r, "LEFT", x, 0)
    r.icon:SetTexture(it.icon)
    x = x + L.rowH - 6
  end
  r.dot:ClearAllPoints()
  r.dot:SetShown(it.dot ~= nil)
  if it.dot then
    r.dot:SetPoint("LEFT", r, "LEFT", x, 0)
    s.Solid(r.dot, it.dot, 1)
    x = x + 15
  end
  -- 오른쪽: 알약, 그 왼쪽 오른쪽 글
  local rx = -10
  r.pill:ClearAllPoints()
  r.pill:SetShown(it.pill ~= nil)
  if it.pill then
    s.SetPill(r.pill, it.pill[1], it.pill[2])
    r.pill:SetPoint("RIGHT", r, "RIGHT", rx, 0)
    rx = rx - (tonumber(r.pill:GetWidth()) or 40) - 8
  end
  r.right:ClearAllPoints()
  r.right:SetPoint("RIGHT", r, "RIGHT", rx, 0)
  r.right:SetText(it.right or "")
  r.right:SetWidth(it.right and (L.rightW or 120) or 1)
  local rEdge = it.right and (rx - (L.rightW or 120) - 8) or rx
  r.title:ClearAllPoints()
  r.sub:ClearAllPoints()
  r.title:SetText(it.title or "")
  r.sub:SetText(it.sub or "")
  r.sub:SetShown(it.sub ~= nil and it.sub ~= "")
  if L.twoLine and it.sub and it.sub ~= "" then
    r.title:SetPoint("TOPLEFT", r, "TOPLEFT", x, -6)
    r.title:SetPoint("RIGHT", r, "RIGHT", rEdge, 0)
    r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
    r.sub:SetPoint("RIGHT", r, "RIGHT", rEdge, 0)
  else
    r.title:SetPoint("LEFT", r, "LEFT", x, 0)
    if it.sub and it.sub ~= "" then
      r.title:SetWidth(L.titleW or 150)
      r.sub:SetPoint("LEFT", r.title, "RIGHT", 8, 0)
      r.sub:SetPoint("RIGHT", r, "RIGHT", rEdge, 0)
    else
      r.title:SetPoint("RIGHT", r, "RIGHT", rEdge, 0)
    end
  end
  s.Ink(r.title, it.dim and T.muted or (it.color or (it.head and T.text2) or T.text))
  -- (0.5.17) 진행 막대: it.bar = 0~1. 줄 아래쪽 안, 글 시작부터 오른쪽 글 앞까지
  local bar = tonumber(it.bar)
  r.barBg:SetShown(bar ~= nil and not it.head)
  r.bar:SetShown(bar ~= nil and not it.head and bar > 0)
  if bar ~= nil and not it.head then
    r.barBg:ClearAllPoints()
    r.barBg:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, 4)
    r.barBg:SetPoint("RIGHT", r, "RIGHT", rEdge, 0)
    local bw = tonumber(r.barBg:GetWidth()) or 0
    if bw <= 0 then bw = math.max(40, (tonumber(r:GetWidth()) or 200) - x + rEdge) end
    r.bar:SetWidth(math.max(1, math.floor(bw * math.max(0, math.min(1, bar)))))
    s.Solid(r.bar, it.barColor or T.accent, 1)
  end
  s.SelectRow(r, not it.head and L.sel ~= nil and it.key == L.sel)
end

function K.List(parent, opts)
  opts = opts or {}
  local s = S()
  local T = s.T
  local L = CreateFrame("Frame", nil, parent)
  L:SetAllPoints(parent)
  L.rowH = opts.rowH or (opts.twoLine and 44 or K.ROW)
  L.twoLine, L.titleW, L.rightW = opts.twoLine, opts.titleW, opts.rightW
  L.onSelect, L.onCheck, L.onRight, L.onEnter, L.onLeave = opts.onSelect, opts.onCheck, opts.onRight, opts.onEnter, opts.onLeave
  L.items, L.rows, L.off = {}, {}, 0
  L.empty = s.Text(L, false, s.TYPE.bodyS, T.muted)
  L.empty:SetPoint("TOPLEFT", L, "TOPLEFT", 2, -6)
  L.empty:SetPoint("RIGHT", L, "RIGHT", -2, 0)
  L.empty:SetText(opts.empty or "표시할 것이 없습니다.")
  L.more = NoWrap(s.Text(L, false, s.TYPE.caption, T.muted))
  L.more:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", 0, 0)
  L.more:SetJustifyH("RIGHT")
  L:EnableMouseWheel(true)
  L:SetScript("OnMouseWheel", function(self, d) self:Scroll(d) end)
  function L.Fit(self)
    local h = H(self) - 16 -- 아래 "넘기기" 글 자리
    -- (0.5.10) 위 글이 길어 목록 자리의 위가 아래보다 내려가면(뒤집힌 자리) 줄을 그리지 않음.
    --   예전에는 높이를 절댓값으로 보고 줄을 그려 카드 밖·창 밖으로 넘쳤음(제작 계획 단계 상세, 2026-12-12)
    local t, b = self.GetTop and self:GetTop(), self.GetBottom and self:GetBottom()
    if t and b and t ~= b then -- 같으면 아직 자리가 안 잡힌 것(높이 0) → 예전 방식
      if t - b < self.rowH then return 0 end
      h = t - b - 16
    elseif self.strict and t and b and t ~= 0 then
      -- (0.5.15) 상세 카드 안 작은 목록: 위·아래가 같은 곳에 잡힘(= 위 글이 길어 자리 없음, 높이 0).
      --   예전에는 높이 0을 "아직 안 잡힘"으로 보고 본문 높이(452)로 줄을 그려 아래 단추를 덮었음(친구 화면, 2026-12-13)
      return 0
    end
    return math.max(1, math.floor((h + 4) / self.rowH))
  end
  function L.Scroll(self, d)
    self.off = self.off - ((tonumber(d) or 0) > 0 and 1 or -1)
    self:Redraw()
  end
  function L.SetItems(self, items, keepOff)
    self.items = type(items) == "table" and items or {}
    if not keepOff then self.off = 0 end
    self:Redraw()
  end
  function L.Select(self, key) self.sel = key self:Redraw() end
  function L.Selected(self)
    for _, it in ipairs(self.items) do if it.key ~= nil and it.key == self.sel then return it end end
  end
  function L.SetEmpty(self, text) self.empty:SetText(text or "") end
  function L.Redraw(self)
    local fit = self:Fit()
    local n = #self.items
    local maxOff = math.max(0, n - fit)
    if self.off > maxOff then self.off = maxOff end
    if self.off < 0 then self.off = 0 end
    local shown = 0
    for i = 1, fit do
      local it = self.items[i + self.off]
      if it then
        shown = shown + 1
        local r = self.rows[i] or ListRow(self)
        self.rows[i] = r
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(i - 1) * self.rowH)
        r:SetPoint("RIGHT", self, "RIGHT", 0, 0)
        DrawRow(self, r, it)
        r:Show()
      end
    end
    for i = shown + 1, #self.rows do self.rows[i].item = nil self.rows[i]:Hide() end
    self.empty:SetShown(n == 0)
    if fit == 0 and n > 0 then self.more:SetText(string.format("%d개 · 자리가 좁아 숨김", n))
    else self.more:SetText(n > fit and string.format("%d~%d / %d · 휠로 넘기기", self.off + 1, self.off + shown, n) or "") end
    self.shown = shown
    return shown
  end
  OnSize(L, function(self) self:Redraw() end)
  return L
end

-- 상세 ----------------------------------------------------------------------------

function K.Detail(parent)
  local s = S()
  local T = s.T
  local D = CreateFrame("Frame", nil, parent)
  D:SetAllPoints(parent)
  pcall(D.SetClipsChildren, D, true) -- (0.5.10) 상세 내용이 카드 밖으로 나가지 않게 자름
  D.title = s.Text(D, true, s.TYPE.titleM, T.text)
  D.title:SetPoint("TOPLEFT", D, "TOPLEFT", 0, 0)
  D.title:SetPoint("RIGHT", D, "RIGHT", 0, 0)
  pcall(D.title.SetWordWrap, D.title, true)
  pcall(D.title.SetMaxLines, D.title, 2)
  D.sub = s.Text(D, false, s.TYPE.caption, T.text2)
  D.sub:SetPoint("TOPLEFT", D.title, "BOTTOMLEFT", 0, -4)
  D.sub:SetPoint("RIGHT", D, "RIGHT", 0, 0)
  D.kv = {}
  D.text = s.Text(D, false, s.TYPE.bodyS, T.text2)
  D.text:SetJustifyV("TOP")
  pcall(D.text.SetSpacing, D.text, 3)
  D.btns = {}
  D.empty = s.Text(D, false, s.TYPE.bodyS, T.muted)
  D.empty:SetPoint("TOPLEFT", D, "TOPLEFT", 0, -2)
  D.empty:SetPoint("RIGHT", D, "RIGHT", 0, 0)
  local function KVRow(i)
    local r = D.kv[i]
    if r then return r end
    r = CreateFrame("Frame", nil, D)
    r:SetHeight(22)
    r.label = NoWrap(s.Text(r, false, s.TYPE.caption, T.muted))
    r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.label:SetWidth(92)
    r.value = NoWrap(s.Text(r, false, s.TYPE.bodyS, T.text))
    r.value:SetPoint("LEFT", r.label, "RIGHT", 6, 0)
    r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.line:SetHeight(1)
    s.Solid(r.line, T.line, 1)
    D.kv[i] = r
    return r
  end
  -- d = { title, sub, kv = { { 라벨, 값, 색 }, ... }, text = "설명", buttons = { { 글, kind, fn, 폭, 누를 때 fn(0.5.20) }, ... }, empty = "빈 글",
  --       list = { 목록 줄(Kit.List item), ... }, listTitle = "작은 제목", onPick = function(item) 목록 줄을 눌렀을 때,
--       onEnter = function(row, item) / onLeave = function(row) 목록 줄 툴팁, listKeepOff = true(다시 그려도 넘긴 자리 유지),
--       input = { label, text, hint, onCommit = function(글) } (0.5.2 입력칸 한 줄, 설명 글과 목록 사이)
--       badges = { { 글, 색 }, ... } (0.5.11 제목·부제 아래 알약 줄) }
  --   list가 있으면 설명 글 아래부터 단추 줄 위까지 작은 목록(두 줄 줄)을 그립니다. 넘치면 휠
  -- (0.5.21) 하는 중 띠: 단추 줄 바로 위. d.work = { text, count = "2 / 4회", icon, total = 0~1(아래 얇은 선),
  --   frac = function() → 0~1(차오름) 또는 nil(좌우로 움직이는 빛), 남은 초, doneAge = function() → 끝난 뒤 지난 초(있으면 초록으로 반짝이고 흐려짐) }
  --   띠가 보일 때만 OnUpdate가 돌고, 다시 그려도 값은 함수에서 읽으므로 처음으로 돌아가지 않음
  local WORK_H, WORK_FADE = 30, 2.5
  local function WorkTick(w)
    local d = w.cur
    if not d then return end
    local full = math.max(1, (tonumber(w:GetWidth()) or 0) - 2)
    local age = d.doneAge and d.doneAge()
    if age then
      w.spark:Hide()
      w.right:SetText("")
      w.fill:SetPoint("TOPLEFT", w, "TOPLEFT", 1, -1)
      w.fill:SetWidth(full)
      s.Solid(w.fill, T.success, 0.25 + 0.45 * math.max(0, 1 - age / 0.6)) -- 처음 0.6초 밝게
      w:SetAlpha(math.max(0, math.min(1, (WORK_FADE - age) / 0.8)))
      return
    end
    local f, left
    if d.frac then f, left = d.frac() end
    local now = GetTime()
    if f then
      f = math.max(0, math.min(1, f))
      w.fill:SetPoint("TOPLEFT", w, "TOPLEFT", 1, -1)
      w.fill:SetWidth(math.max(1, full * f))
      s.Solid(w.fill, T.accentDeep, 1)
      w.spark:SetShown(f > 0 and f < 1)
      w.right:SetText(left and left > 0 and ("%.1f초"):format(left) or "")
    else
      local seg = full * 0.3
      local x = (full - seg) * (0.5 - 0.5 * math.cos(now * 3))
      w.fill:SetPoint("TOPLEFT", w, "TOPLEFT", 1 + x, -1)
      w.fill:SetWidth(math.max(1, seg))
      s.Solid(w.fill, T.accentDeep, 0.8)
      w.spark:Hide()
      w.right:SetText("")
    end
    w.edge:Color(T.accent, 0.55 + 0.45 * math.sin(now * 5)) -- 테두리 숨쉬기
  end
  local function ShowWork(self, d)
    local w = self.work
    if not d then
      if w then w.cur = nil w:Hide() end
      return
    end
    if not w then
      w = CreateFrame("Frame", nil, self)
      self.work = w
      w:SetHeight(WORK_H)
      w:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 36)
      w:SetPoint("RIGHT", self, "RIGHT", 0, 0)
      w.bg = w:CreateTexture(nil, "BACKGROUND")
      w.bg:SetAllPoints(w)
      s.Solid(w.bg, T.bg3, 1)
      w.fill = w:CreateTexture(nil, "BORDER")
      w.fill:SetHeight(WORK_H - 2)
      w.spark = w:CreateTexture(nil, "ARTWORK")
      w.spark:SetSize(2, WORK_H - 2)
      w.spark:SetPoint("RIGHT", w.fill, "RIGHT", 0, 0)
      s.Solid(w.spark, T.accentText, 1)
      w.total = w:CreateTexture(nil, "ARTWORK")
      w.total:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 1, 1)
      w.total:SetHeight(3)
      s.Solid(w.total, T.accentText, 1)
      w.edge = s.Edge(w, T.accent, 1)
      w.icon = w:CreateTexture(nil, "ARTWORK")
      w.icon:SetSize(20, 20)
      w.icon:SetPoint("LEFT", w, "LEFT", 6, 1)
      pcall(w.icon.SetTexCoord, w.icon, 0.07, 0.93, 0.07, 0.93)
      w.right = s.Text(w, false, s.TYPE.bodyS, T.text)
      w.right:SetPoint("RIGHT", w, "RIGHT", -8, 1)
      w.text = NoWrap(s.Text(w, true, s.TYPE.bodyS, T.text))
      w:SetScript("OnUpdate", function(f) Safe("하는 중 띠", WorkTick, f) end)
    end
    w.cur = d
    w.icon:SetShown(d.icon ~= nil)
    if d.icon then w.icon:SetTexture(d.icon) end
    w.text:ClearAllPoints()
    w.text:SetPoint("LEFT", w, "LEFT", d.icon and 32 or 10, 1)
    w.text:SetPoint("RIGHT", w, "RIGHT", -56, 1)
    w.text:SetText((d.text or "") .. (d.count and ("  " .. d.count) or ""))
    local tot = math.max(0, math.min(1, tonumber(d.total) or 0))
    w.total:SetShown(tot > 0 and not d.doneAge)
    w.total:SetWidth(math.max(1, (W(self) - 2) * tot))
    w:SetAlpha(1)
    w.edge:Color(d.doneAge and T.success or T.accent, 1)
    w:Show()
    WorkTick(w)
  end
  function D.ShowItem(self, d)
    d = d or {}
    local empty = d.title == nil
    local work = not empty and d.work or nil
    self.empty:SetShown(empty)
    self.empty:SetText(d.empty or "왼쪽에서 줄을 고르면 여기에 자세한 내용이 나옵니다.")
    self.title:SetShown(not empty)
    self.sub:SetShown(not empty and d.sub ~= nil)
    self.title:SetText(d.title or "")
    self.sub:SetText(d.sub or "")
    local prev = (d.sub and self.sub) or self.title
    -- (0.5.11) 제목 아래 알약 줄: d.badges = { { 글, 색 }, ... } (믿을 만함·가격 나이·상태 등)
    self.badges = self.badges or {}
    local bx = 0
    for i, bd in ipairs(not empty and d.badges or {}) do
      local p = self.badges[i]
      if not p then p = s.Pill(self) self.badges[i] = p end
      s.SetPill(p, bd[1], bd[2])
      p:ClearAllPoints()
      if bx == 0 then p:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -6) else p:SetPoint("LEFT", self.badges[i - 1], "RIGHT", 6, 0) end
      p:Show()
      bx = i
    end
    for i = bx + 1, #self.badges do self.badges[i]:Hide() end
    if bx > 0 then prev = self.badges[1] end
    local n = 0
    for i, kv in ipairs(not empty and d.kv or {}) do
      n = i
      local r = KVRow(i)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -10 or 0)
      r:SetPoint("RIGHT", self, "RIGHT", 0, 0)
      r.label:SetText(kv[1] or "")
      r.value:SetText(kv[2] ~= nil and tostring(kv[2]) or "-")
      s.Ink(r.value, kv[3] or T.text)
      r:Show()
      prev = r
    end
    for i = n + 1, #self.kv do self.kv[i]:Hide() end
    self.text:ClearAllPoints()
    self.text:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10)
    self.text:SetPoint("RIGHT", self, "RIGHT", 0, 0)
    self.text:SetText(not empty and d.text or "")
    self.text:SetShown(not empty and d.text ~= nil)
    local below = (not empty and d.text and self.text) or prev
    -- (0.5.2) 입력칸 한 줄(메모 등): d.input = { label = "작은 제목", text = "처음 글", hint = "빈 칸 글", onCommit = function(글) }
    --   Enter로 onCommit. 입력 중(포커스)이면 다시 그려도 글을 덮어쓰지 않음
    local hasIn = not empty and type(d.input) == "table"
    if hasIn and not self.inBox then
      self.inCap = s.Text(self, true, s.TYPE.caption, T.text2)
      self.inBox = s.Input(self, 200, 26)
      self.inBox:SetScript("OnEnterPressed", function(e)
        local c = self.cur and self.cur.input
        if c and c.onCommit then Safe("입력칸", c.onCommit, e:GetText() or "") end
        e:ClearFocus()
      end)
      self.inBox:SetScript("OnEscapePressed", function(e) e:ClearFocus() end)
      self.inHint = s.Text(self.inBox, false, s.TYPE.caption, T.muted)
      self.inHint:SetPoint("LEFT", self.inBox, "LEFT", 8, 0)
      self.inBox:HookScript("OnTextChanged", function(e) self.inHint:SetShown((e:GetText() or "") == "") end)
    end
    if self.inBox then
      self.inCap:SetShown(hasIn)
      self.inBox:SetShown(hasIn)
      if hasIn then
        self.inCap:ClearAllPoints()
        self.inCap:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -12)
        self.inCap:SetText(d.input.label or "")
        self.inBox:ClearAllPoints()
        self.inBox:SetPoint("TOPLEFT", self.inCap, "BOTTOMLEFT", 0, -6)
        self.inBox:SetPoint("RIGHT", self, "RIGHT", 0, 0)
        if not (self.inBox.HasFocus and self.inBox:HasFocus()) then self.inBox:SetText(d.input.text or "") end
        self.inHint:SetText(d.input.hint or "")
        self.inHint:SetShown((self.inBox:GetText() or "") == "")
        below = self.inBox
      end
    end
    -- 작은 목록 (단계·보상 등)
    local hasList = not empty and type(d.list) == "table"
    if hasList and not self.sub_ then
      self.listCap = s.Text(self, true, s.TYPE.caption, T.text2)
      self.listHost = CreateFrame("Frame", nil, self)
      self.sub_ = K.List(self.listHost, { twoLine = true, rowH = 40, rightW = 80,
        onSelect = function(it) if self.cur and self.cur.onPick then self.cur.onPick(it) end end,
        onEnter = function(row, it) if self.cur and self.cur.onEnter then self.cur.onEnter(row, it) end end,
        onLeave = function(row) if self.cur and self.cur.onLeave then self.cur.onLeave(row) end end })
      self.sub_.strict = true -- (0.5.15) 높이 0이면 줄을 그리지 않음
    end
    if self.sub_ then
      self.listCap:SetShown(hasList)
      self.listHost:SetShown(hasList)
      if hasList then
        self.listCap:ClearAllPoints()
        self.listCap:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -12)
        self.listCap:SetText(d.listTitle or "")
        self.listHost:ClearAllPoints()
        self.listHost:SetPoint("TOPLEFT", self.listCap, "BOTTOMLEFT", 0, -6)
        self.listHost:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, (work and (44 + WORK_H)) or (d.buttons and #d.buttons > 0) and 38 or 0)
        self.sub_.sel = d.listSel
        -- 같은 항목을 다시 그릴 때(자료 갱신)는 넘긴 자리를 그대로
        local same = self.cur ~= nil and self.cur.title ~= nil and self.cur.title == d.title
        self.sub_:SetItems(d.list, d.listKeepOff or same)
        -- (0.5.15) 자리는 다음 화면에서 잡히므로 한 번 더 그림(높이가 0 그대로면 크기 바뀜 알림이 안 옴)
        if C_Timer and C_Timer.After and not self.redrawQueued then
          self.redrawQueued = true
          C_Timer.After(0, function()
            self.redrawQueued = nil
            if self.sub_ and self.listHost:IsShown() then Safe("상세 목록 다시 그림", self.sub_.Redraw, self.sub_) end
          end)
        end
      end
    end
    ShowWork(self, work)
    -- 단추 줄 (아래 왼쪽부터). 첫 단추만 primary가 되게 페이지에서 정함
    -- (0.5.20) 쓰는 단추는 숨겼다 다시 켜지 않음: 누르고 있는 단추를 숨기면 클릭이 사라짐. 안 쓰는 것만 아래에서 숨김
    local bp
    -- (0.5.15) 단추 폭 합이 카드 폭보다 넓으면 같은 비율로 줄임(오른쪽 단추가 카드 밖으로 잘리던 것)
    local want, nb = 0, 0
    for _, bd in ipairs(not empty and d.buttons or {}) do want, nb = want + (bd[4] or 110), nb + 1 end
    local fitW = (nb > 0) and (W(self) - 6 * (nb - 1)) or 0
    local shrink = (nb > 0 and want > fitW and fitW > 0) and (fitW / want) or 1
    for i, bd in ipairs(not empty and d.buttons or {}) do
      local b = self.btns[i]
      if not b then
        b = s.NewButton(self, "", "secondary", 96, 28)
        b:SetScript("OnClick", function(bb) if bb.fn then Safe("상세 단추", bb.fn, bb) end end)
        b:SetScript("OnMouseDown", function(bb, btn) if bb.down and btn == "LeftButton" then Safe("상세 단추 누름", bb.down, bb) end end)
        self.btns[i] = b
      end
      b:SetLabel(bd[1])
      b:SetKind(bd[2] or "secondary")
      b:SetWidth(math.floor((bd[4] or 110) * shrink))
      b.fn, b.down = bd[3], bd[5]
      b:ClearAllPoints()
      if bp then b:SetPoint("LEFT", bp, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 0) end
      b:Show()
      bp = b
    end
    for i = nb + 1, #self.btns do self.btns[i]:Hide() end
    self.cur = d
  end
  D:ShowItem(nil)
  return D
end

-- 도구줄 --------------------------------------------------------------------------

function K.Toolbar(parent)
  local s = S()
  local tb = CreateFrame("Frame", nil, parent)
  tb:SetHeight(K.TOOL_H)
  tb.pills = {}
  -- list = { { key, 글 }, ... }, cur = 고른 key, fn = function(key)
  function tb.SetPills(self, list, cur, fn)
    for _, b in ipairs(self.pills) do b:Hide() end
    local prev
    for i, p in ipairs(list or {}) do
      local b = self.pills[i]
      if not b then
        b = s.NewButton(self, "", "secondary", 70, 26)
        b:SetScript("OnClick", function(bb) if bb.fn then Safe("필터", bb.fn, bb.key) end end)
        self.pills[i] = b
      end
      b.key, b.fn = p[1], fn
      b:SetLabel(p[2])
      local tw = b.cText.GetStringWidth and tonumber(b.cText:GetStringWidth()) or 0
      b:SetWidth(math.max(56, tw + 24))
      b:SetKind(p[1] == cur and "selected" or "secondary")
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", self, "LEFT", 0, 0) end
      b:Show()
      prev = b
    end
    self.lastPill = prev
  end
  function tb.SetCurrent(self, cur)
    for _, b in ipairs(self.pills) do if b:IsShown() then b:SetKind(b.key == cur and "selected" or "secondary") end end
  end
  function tb.AddSearch(self, w, fn, hint)
    if self.search then return self.search end
    local e = s.Input(self, w or 180, 26)
    e:SetScript("OnTextChanged", function(ee) if fn then Safe("검색", fn, ee:GetText() or "") end end)
    e:SetScript("OnEscapePressed", function(ee) ee:ClearFocus() end)
    e.hint = s.Text(e, false, s.TYPE.caption, s.T.muted)
    e.hint:SetPoint("LEFT", e, "LEFT", 8, 0)
    e.hint:SetText(hint or "검색")
    e:HookScript("OnTextChanged", function(ee) ee.hint:SetShown((ee:GetText() or "") == "") end)
    self.search = e
    self:Place()
    return e
  end
  function tb.SetPrimary(self, text, fn, w)
    if not self.primary then
      self.primary = s.NewButton(self, "", "primary", w or 120, 28)
      self.primary:SetScript("OnClick", function(b) if b.fn then Safe("주 단추", b.fn, b) end end)
    end
    self.primary:SetLabel(text)
    self.primary:SetWidth(w or 120)
    self.primary.fn = fn
    self.primary:SetShown(text ~= nil)
    self:Place()
    return self.primary
  end
  function tb.Place(self)
    local x = 0
    if self.primary and self.primary:IsShown() then
      self.primary:ClearAllPoints()
      self.primary:SetPoint("RIGHT", self, "RIGHT", 0, 0)
      x = (tonumber(self.primary:GetWidth()) or 120) + 8
    end
    if self.search then
      self.search:ClearAllPoints()
      self.search:SetPoint("RIGHT", self, "RIGHT", -x, 0)
    end
  end
  return tb
end

-- 오른쪽 정보 레일 ------------------------------------------------------------------

function K.Rail(parent)
  local s = S()
  local T = s.T
  local rail = CreateFrame("Frame", nil, parent)
  rail:SetWidth(s.SIZE.rail)
  rail.bg = rail:CreateTexture(nil, "BACKGROUND")
  rail.bg:SetAllPoints(rail)
  s.Solid(rail.bg, T.bg1, 1)
  rail.edge = s.Edge(rail, T.line, 1)
  rail.blocks, rail.links = {}, {}
  -- blocks = { { cap = "캡션", title = "굵은 줄", text = "보조 줄", bar = 0~1 }, ... }, links = { { 글, fn }, ... }
  function rail.Show(self, blocks, links)
    local prev
    local iw = s.SIZE.rail - 28
    for i, bl in ipairs(blocks or {}) do
      local b = self.blocks[i]
      if not b then
        b = CreateFrame("Frame", nil, self)
        b:SetSize(iw, 10)
        b.cap = s.Text(b, false, s.TYPE.caption, T.muted)
        b.cap:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
        b.title = NoWrap(s.Text(b, true, s.TYPE.body, T.text))
        b.title:SetWidth(iw)
        b.text = s.Text(b, false, s.TYPE.caption, T.text2)
        b.text:SetWidth(iw)
        b.barBg = b:CreateTexture(nil, "ARTWORK")
        b.barBg:SetSize(iw, 6)
        s.Solid(b.barBg, T.bg4, 1)
        b.bar = b:CreateTexture(nil, "OVERLAY")
        b.bar:SetPoint("TOPLEFT", b.barBg, "TOPLEFT", 0, 0)
        b.bar:SetHeight(6)
        s.Solid(b.bar, T.accent, 1)
        self.blocks[i] = b
      end
      b.cap:SetText(bl.cap or "")
      b.title:SetText(bl.title or "")
      b.title:ClearAllPoints()
      b.title:SetPoint("TOPLEFT", b.cap, "BOTTOMLEFT", 0, -6)
      b.text:SetText(bl.text or "")
      b.text:ClearAllPoints()
      b.text:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
      local hasBar = tonumber(bl.bar) ~= nil
      b.barBg:SetShown(hasBar)
      b.bar:SetShown(hasBar and bl.bar > 0)
      b.barBg:ClearAllPoints()
      b.barBg:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -6)
      if hasBar then b.bar:SetWidth(math.max(1, math.floor(iw * math.min(1, bl.bar)))) end
      local h = 6 + 18 + 3 + ((bl.text and bl.text ~= "") and 30 or 0) + (hasBar and 12 or 0)
      b:SetHeight(h)
      b:ClearAllPoints()
      if prev then b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -16) else b:SetPoint("TOPLEFT", self, "TOPLEFT", 14, -14) end
      b:Show()
      prev = b
    end
    for i = #(blocks or {}) + 1, #self.blocks do self.blocks[i]:Hide() end
    for _, l in ipairs(self.links) do l:Hide() end
    for i, ld in ipairs(links or {}) do
      local l = self.links[i]
      if not l then
        l = s.NewButton(self, "", "secondary", iw, 30)
        l.cText:ClearAllPoints()
        l.cText:SetPoint("LEFT", l, "LEFT", 10, 0)
        l.cText:SetJustifyH("LEFT")
        l:SetScript("OnClick", function(b) if b.fn then Safe("레일 바로 가기", b.fn) end end)
        self.links[i] = l
      end
      l:SetLabel(ld[1])
      l.fn = ld[2]
      l:ClearAllPoints()
      if i == 1 then
        if prev then l:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -18) else l:SetPoint("TOPLEFT", self, "TOPLEFT", 14, -14) end
      else
        l:SetPoint("TOPLEFT", self.links[i - 1], "BOTTOMLEFT", 0, -6)
      end
      l:Show()
    end
  end
  return rail
end

-- 설정 줄 --------------------------------------------------------------------------
-- def = { label, desc, choices = { { 글, 값 }, ... }, get = function() → 값, set = function(값), action = { 글, fn } }

function K.SettingRow(parent, def, onChange)
  local s = S()
  local T = s.T
  local r = s.Card(parent)
  r:SetHeight(K.SETTING_H)
  r.def = def
  r.label = NoWrap(s.Text(r, true, s.TYPE.body, T.text))
  r.label:SetPoint("TOPLEFT", r, "TOPLEFT", K.PAD, -11)
  r.label:SetText(def.label or "")
  r.desc = s.Text(r, false, s.TYPE.caption, T.muted)
  r.desc:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -4)
  r.desc:SetText(def.desc or "")
  r.btns = {}
  local items = def.choices or { def.action }
  local prev
  for j = #items, 1, -1 do
    local it = items[j]
    local b = s.NewButton(r, it[1], "secondary", it.w or 76, 28)
    b.value = it[2]
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("RIGHT", r, "RIGHT", -K.PAD, 0) end
    b:SetScript("OnClick", function(self)
      Safe("설정 " .. tostring(def.key or def.label), function()
        if def.choices then def.set(self.value) else self.value() end
        r:Refresh()
        if onChange then onChange(def) end
      end)
    end)
    r.btns[j] = b
    prev = b
  end
  r.desc:SetPoint("RIGHT", prev or r, prev and "LEFT" or "RIGHT", -12, 0)
  function r.Refresh(self)
    if not self.def.choices then return end
    local cur = self.def.get()
    for _, b in ipairs(self.btns) do b:SetKind(b.value == cur and "selected" or "secondary") end
  end
  r:Refresh()
  return r
end

-- 틀 ------------------------------------------------------------------------------

-- 대시보드형: opts = { toolbar = true(0.5.11), stats = n(0이면 없음), rail = true, title = 가운데 카드 제목 }
--   P.toolbar(Toolbar, 맨 위 전체 폭) · P.stats(StatRow) · P.main(가운데 카드 Section, 내용은 P.main.body) · P.rail(Rail)
function K.Dashboard(parent, opts)
  opts = opts or {}
  local P = { parent = parent, opts = opts }
  if opts.toolbar then P.toolbar = K.Toolbar(parent) end
  if (opts.stats or 3) > 0 then P.stats = K.StatRow(parent, opts.stats or 3) end
  if opts.rail then P.rail = K.Rail(parent) end
  P.main = K.Section(parent, opts.title)
  function P.Layout()
    local w = W(parent)
    local rw = P.rail and (S().SIZE.rail + 14) or 0
    local top = 0
    if P.toolbar then
      P.toolbar:ClearAllPoints()
      P.toolbar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
      P.toolbar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
      top = K.TOOL_H + K.GAP
    end
    if P.rail then
      P.rail:ClearAllPoints()
      P.rail:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -top)
      P.rail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    end
    if P.stats then
      P.stats:ClearAllPoints()
      P.stats:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
      P.stats:SetWidth(w - rw)
      P.stats:Layout()
      top = top + K.STAT_H + K.GAP
    end
    P.main:ClearAllPoints()
    P.main:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
    P.main:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -rw, 0)
    P.leftW = w - rw
  end
  OnSize(parent, P.Layout)
  P.Layout()
  return P
end

-- 목록+상세형: opts = { toolbar = true, stats = n, listTitle, detailTitle, ratio = 목록 폭 비율(0.55),
--   detailLeft = true(상세를 왼쪽에), list = Kit.List opts }
--   P.toolbar · P.stats · P.listCard(Section) · P.list(List) · P.detailCard(Section) · P.detail(Detail)
function K.ListDetail(parent, opts)
  opts = opts or {}
  local P = { parent = parent, opts = opts }
  if opts.toolbar then P.toolbar = K.Toolbar(parent) end
  if (opts.stats or 0) > 0 then P.stats = K.StatRow(parent, opts.stats) end
  P.listCard = K.Section(parent, opts.listTitle)
  P.list = K.List(P.listCard.body, opts.list)
  P.detailCard = K.Section(parent, opts.detailTitle)
  P.detail = K.Detail(P.detailCard.body)
  function P.Layout()
    local w = W(parent)
    local top = 0
    if P.toolbar then
      P.toolbar:ClearAllPoints()
      P.toolbar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
      P.toolbar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
      top = K.TOOL_H + K.GAP
    end
    if P.stats then
      P.stats:ClearAllPoints()
      P.stats:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
      P.stats:SetWidth(w)
      P.stats:Layout()
      top = top + K.STAT_H + K.GAP
    end
    local lw = math.floor((w - K.GAP) * (opts.ratio or 0.55))
    local a, b = P.listCard, P.detailCard
    if opts.detailLeft then a, b = b, a end
    a:ClearAllPoints()
    a:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
    a:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    a:SetWidth(opts.detailLeft and (w - K.GAP - lw) or lw)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", a, "TOPRIGHT", K.GAP, 0)
    b:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    P.listW = lw
    P.top = top
  end
  OnSize(parent, P.Layout)
  P.Layout()
  return P
end

-- 설정형: opts = { groups = { { title = "묶음", defs = { def, ... } }, ... }, onChange = function(def) }
--   묶음마다 제목 글 + 설정 줄 카드. 넘치면 휠로 넘김
function K.Settings(parent, opts)
  opts = opts or {}
  local s = S()
  local P = { parent = parent, rows = {}, caps = {}, off = 0 }
  local items = {}
  for _, g in ipairs(opts.groups or {}) do
    if g.title then
      local cap = s.Text(parent, true, s.TYPE.section, s.T.text)
      cap:SetText(g.title)
      P.caps[#P.caps + 1] = cap
      items[#items + 1] = { cap = cap, h = 24 }
    end
    for _, def in ipairs(g.defs or {}) do
      local r = K.SettingRow(parent, def, opts.onChange)
      P.rows[#P.rows + 1] = r
      items[#items + 1] = { row = r, h = K.SETTING_H + 8 }
    end
  end
  P.items = items
  -- (0.5.18) 아래에 줄이 더 있다는 안내. 줄 카드가 parent 글을 덮으므로 카드보다 위층 틀에 그림(마우스는 통과)
  local over = CreateFrame("Frame", nil, parent)
  over:SetAllPoints(parent)
  over:SetFrameLevel((parent:GetFrameLevel() or 0) + 20)
  over:EnableMouse(false)
  P.hint = NoWrap(s.Text(over, false, s.TYPE.caption, s.T.muted))
  P.hint:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 2)
  P.hint:SetJustifyH("RIGHT")
  P.hint:Hide()
  function P.Layout()
    local h = H(parent)
    local y, skip = 0, P.off
    local full = false -- 한 줄이라도 안 들어가면 그 뒤는 모두 숨김(뒤의 짧은 제목만 따로 남지 않게)
    for _, it in ipairs(items) do
      local f = it.cap or it.row
      if skip > 0 then
        skip = skip - 1
        f:Hide()
      elseif full or -y + it.h > h + 8 then
        full = true
        f:Hide()
      else
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - (it.cap and 4 or 0))
        if it.row then f:SetPoint("RIGHT", parent, "RIGHT", 0, 0) end
        f:Show()
        y = y - it.h
      end
    end
    P.full = full
    -- 글꼴(MaruBuri)에 작은 세모(U+25BE·25B4)가 없어 ▼·▲를 씀
    P.hint:SetText(full and "휠로 더 보기 ▼" or "▲ 휠로 위로")
    P.hint:SetShown(full or P.off > 0)
  end
  function P.Refresh()
    for _, r in ipairs(P.rows) do r:Refresh() end
    P.Layout()
  end
  if parent.EnableMouseWheel then
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, d)
      if (tonumber(d) or 0) > 0 then
        P.off = math.max(0, P.off - 1)
      elseif P.full then -- 아래에 숨은 줄이 있을 때만 더 내림
        P.off = math.min(#items - 1, P.off + 1)
      end
      P.Layout()
    end)
  end
  OnSize(parent, P.Layout)
  P.Layout()
  return P
end

AC.Provide("Kit", K)
