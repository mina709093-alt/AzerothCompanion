-- 성장 비서 창 (0.2.0)
--   [특성] 탭: 줄기 3개 × 줄 7개 칸(아이콘·점수), 남은 점수, 다음 추천 칸(테두리 강조). 마우스를 올리면 주문 툴팁과 상태.
--   [찍은 순서] 탭: 내가 찍은 순서(왼쪽)와 추천 순서의 다음 칸들(오른쪽).
--   (0.3.0) [레벨] 탭: 한 칸 목록. 위는 앞으로 몇 레벨(예상 시간·레벨마다 찍을 특성), 아래는 지난 레벨 기록. Level.lua
--   (0.4.0) [주문] 탭: 직업 상급자 기록으로 지금 배울 수 있는 주문과 앞으로 10레벨 동안 배울 주문·비용. Spell.lua
--   (0.5.0) [장비] 탭: 전리품 도우미 지금 구간 BiS 목표를 얻을 수 있는 레벨 순으로(읽기만). Gear.lua
--   보여 주기만 합니다. 칸을 눌러도 특성을 찍지 않습니다.
--   모양은 코어 Skin(KQuestGuide Skin.lua 값). 이름 없는 프레임만 씁니다. 전투 중에는 창을 새로 열지 않고 갱신도 미룹니다.
-- (0.7.0) 통합 메인 창(코어 0.4.1+, 2단계): 탭 5개를 메인 창 [성장] 메뉴 페이지로 등록하고, 이 창을 보이는 페이지에 붙여
--   씁니다(AC.DockWindow, 제목·닫기·탭 줄·바탕 숨김). 페이지는 secure = true라서 전투 중에는 열지 않고 전투 뒤에 엽니다.
--   예전 창 스위치(설정 › 화면)가 켜져 있으면 예전처럼 독립 창.
local _, ns = ...
if not ns.AC then return end
local Safe = ns.Safe

local UI = {}
ns.UI = UI

local W, H = 600, 440
UI.W, UI.H = W, H
UI.TABS = { { "tree", "특성" }, { "order", "찍은 순서" }, { "level", "레벨" }, { "spell", "주문" }, { "gear", "장비" } }
UI.CELL_W, UI.CELL_H, UI.ICON = 42, 36, 30
UI.BRANCH_W = 194
UI.ROWS, UI.COLS = 7, 4
UI.LINES = 18

local frame
local view = "tree"

local function Skin() return ns.Service("Skin") end
local function Color(fs, c) if fs and c then fs:SetTextColor(c[1], c[2], c[3]) end end
local function Ink(key, fallback)
  local S = Skin()
  return (S and S.INK and S.INK[key]) or fallback or { 1, 1, 1 }
end

local function NewText(parent, bold, size, color)
  local S = Skin()
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if S then S.SetFont(fs, bold, size, "") end
  Color(fs, color or Ink("text"))
  fs:SetJustifyH("LEFT")
  return fs
end
UI.NewText = NewText

local function NewButton(parent, text, w, h)
  local S = Skin()
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 70, h or 18)
  b:SetText(text or "")
  if S then S.FlatButton(b) end
  return b
end

function UI.HideTip() if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end end

-- 칸 상태: 다 찍음 / 일부 / 찍을 수 있음 / 닿았지만 점수 없음 / 아직 못 닿음
function UI.State(n)
  if n.max > 0 and n.cur >= n.max then return "full", "다 찍음" end
  if n.cur > 0 then return "part", "찍는 중" end
  if n.can then return "can", "지금 찍을 수 있음" end
  if n.avail then return "open", "열림(남은 점수 없음)" end
  return "lock", "아직 못 찍음(윗줄·선행이 필요)"
end
local STATE_COLOR = { full = "warn", part = "good", can = "blue", open = "text", lock = "off" }

local function SpellIcon(spell)
  local CS = rawget(_G, "C_Spell")
  if not (spell and type(CS) == "table" and type(CS.GetSpellTexture) == "function") then return nil end
  local ok, t = pcall(CS.GetSpellTexture, spell)
  if ok and not ns.IsSecret(t) then return t end
  return nil
end

-- 칸 툴팁
local function NodeTip(btn)
  local n, res = btn.node, UI.res
  local GT = rawget(_G, "GameTooltip")
  if not (n and GT) then return end
  pcall(function()
    GT:SetOwner(btn, "ANCHOR_RIGHT")
    local shown = false
    if n.spell and GT.SetSpellByID then shown = pcall(GT.SetSpellByID, GT, n.spell) end
    if not shown then GT:SetText(n.name or ("칸 " .. n.id), 1, 1, 1) end
    local _, label = UI.State(n)
    local B = res and res.branches[n.branch]
    GT:AddLine(("%s · %d줄 · 점수 %d/%d · %s"):format(B and B.name or "?", n.row, n.cur, n.max, label), 0.8, 0.8, 0.8, true)
    for _, id in ipairs(n.next) do
      local t = res and res.nodes[id]
      if t then GT:AddLine("→ 다음 칸 선행: " .. (t.name or ("칸 " .. id)), 0.7, 0.7, 0.7, true) end
    end
    if UI.sug and UI.sug.node == n then
      GT:AddLine(("추천 다음 칸 (%s 기록 %d/%d)"):format(UI.sug.who, UI.sug.step, UI.sug.total), 0.5, 0.8, 1, true)
    end
    GT:Show()
  end)
end

UI.NodeTip, UI.SpellIcon = NodeTip, SpellIcon -- (0.8.0) 카드 페이지(UI/KitPages.lua)도 씀

-- [특성] 탭 -------------------------------------------------------------------

local function BuildTree(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -98)
  p:SetSize(W, H - 98)
  p.heads, p.buttons = {}, {}
  for b = 1, 3 do
    local h = NewText(p, true, 12, Ink("label"))
    h:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (b - 1) * UI.BRANCH_W, 0)
    p.heads[b] = h
  end
  return p
end

local function NodeButton(p, i)
  local b = p.buttons[i]
  if b then return b end
  local S = Skin()
  b = CreateFrame("Button", nil, p)
  b:SetSize(UI.ICON, UI.ICON)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 3)
  b.hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
  b.edge = b:CreateTexture(nil, "BORDER")
  b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
  b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints(b)
  b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -4)
  if S then S.SetFont(b.rank, true, 10, "OUTLINE") end
  b:SetScript("OnEnter", function(self) NodeTip(self) end)
  b:SetScript("OnLeave", function() UI.HideTip() end)
  p.buttons[i] = b
  return b
end

local function Solid(tex, c, a)
  local S = Skin()
  if S and S.Solid then S.Solid(tex, c, a) else tex:SetColorTexture(c[1], c[2], c[3], a or 1) end
end

local function RefreshTree(p, res)
  for b = 1, 3 do
    local B = res and res.branches[b]
    p.heads[b]:SetText(B and ("%s  %d점"):format(B.name, B.spent) or "")
  end
  local used = 0
  for _, n in ipairs(res and res.list or {}) do
    if n.row <= UI.ROWS and n.col <= UI.COLS then
      used = used + 1
      local b = NodeButton(p, used)
      b.node = n
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (n.branch - 1) * UI.BRANCH_W + (n.col - 1) * UI.CELL_W,
        -18 - (n.row - 1) * UI.CELL_H)
      local key = UI.State(n)
      local tex = SpellIcon(n.spell)
      if tex then b.icon:SetTexture(tex) else Solid(b.icon, Ink("off"), 0.6) end
      if b.icon.SetDesaturated then b.icon:SetDesaturated(key == "lock" or key == "open") end
      b.icon:SetAlpha(key == "lock" and 0.45 or 1)
      Solid(b.edge, Ink(STATE_COLOR[key]), 1)
      local sug = UI.sug and UI.sug.node == n
      Solid(b.hl, Ink("blue"), sug and 0.9 or 0)
      b.rank:SetText(n.cur .. "/" .. n.max)
      Color(b.rank, Ink(STATE_COLOR[key]))
      b:Show()
    end
  end
  for i = used + 1, #p.buttons do p.buttons[i]:Hide() p.buttons[i].node = nil end
end

-- [찍은 순서] 탭 --------------------------------------------------------------

local function BuildOrder(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -98)
  p:SetSize(W, H - 98)
  p.left = NewText(p, true, 12, Ink("label"))
  p.left:SetPoint("TOPLEFT", p, "TOPLEFT", 14, 0)
  p.right = NewText(p, true, 12, Ink("label"))
  p.right:SetPoint("TOPLEFT", p, "TOPLEFT", 304, 0)
  p.l, p.r = {}, {}
  for i = 1, UI.LINES do
    local a = NewText(p, false, 11)
    a:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -6 - i * 17)
    a:SetWidth(280)
    p.l[i] = a
    local c = NewText(p, false, 11)
    c:SetPoint("TOPLEFT", p, "TOPLEFT", 304, -6 - i * 17)
    c:SetWidth(280)
    p.r[i] = c
  end
  return p
end

local function EntryText(i, e, res)
  local n = res and res.nodes[e.id]
  local name = (n and n.name) or e.n or ("칸 " .. tostring(e.id))
  local s = ("%d. %s %d"):format(i, name, e.r or 1)
  if n and n.max then s = s .. "/" .. n.max end
  if e.old then s = s .. " (기존)" elseif e.lv and e.lv > 0 then s = s .. " · " .. e.lv .. "레벨" end
  return s
end

local function RefreshOrder(p, res)
  local order = ns.db and ns.db.order
  local rec = type(order) == "table" and order[ns.CharKey()] or nil
  local list = type(rec) == "table" and type(rec.list) == "table" and rec.list or {}
  p.left:SetText(("내가 찍은 순서 (%d점)"):format(#list))
  local from = math.max(1, #list - UI.LINES + 1)
  for i = 1, UI.LINES do
    local idx = from + i - 1
    local e = list[idx]
    p.l[i]:SetText(e and EntryText(idx, e, res) or (i == 1 and #list == 0 and "아직 기록이 없습니다. 특성을 찍으면 순서가 남습니다." or ""))
    Color(p.l[i], e and e.old and Ink("off") or Ink("text"))
  end
  local src = res and ns.Record.Source(res.class)
  local sug = UI.sug
  if src then
    p.right:SetText(("추천 순서: %s의 %s 기록 (%d점)"):format(src.who, src.kind, #src.list))
  else
    p.right:SetText("추천 순서")
  end
  local start = sug and sug.step or (src and #src.list + 1) or 1
  for i = 1, UI.LINES do
    local idx = start + i - 1
    local e = src and src.list[idx]
    local t = e and EntryText(idx, e, res) or ""
    if i == 1 and not e then t = UI.sugWhy or "확인 불가(같은 직업으로 찍은 기록이 없습니다)" end
    p.r[i]:SetText(t)
    Color(p.r[i], (i == 1 and e) and Ink("blue") or (e and Ink("text") or Ink("off")))
  end
end

-- [레벨] 탭 (0.3.0) -----------------------------------------------------------
--   창 너비 한 칸 목록: 위는 지금 찍을 칸·앞으로 몇 레벨, 아래는 지난 레벨 기록(최근이 위, 남는 줄만큼).
--   줄은 넘기지 않고 자릅니다(겹침 방지, 0.3.0 게임 확인).
UI.LEVEL_LINES = 19
UI.NOW_MAX = 3

local function BuildLevel(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -98)
  p:SetSize(W, H - 98)
  p.rows = {}
  for i = 1, UI.LEVEL_LINES do
    local fs = NewText(p, false, 11)
    fs:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -(i - 1) * 17)
    fs:SetWidth(W - 28)
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
    p.rows[i] = fs
  end
  return p
end

-- 줄 목록 { { 글, 색 이름, 굵게 }, ... } (시험에서도 씀)
function UI.LevelLines(o)
  local LV = ns.Level
  local out = {}
  local function add(t, c, b) out[#out + 1] = { t, c or "text", b } end
  add(("앞으로 %d레벨"):format(LV.AHEAD), "label", true)
  if o.top then
    add("최고 레벨이라 앞으로 계획이 없습니다.", "off")
  else
    local now = o.now or {}
    for i = 1, math.min(#now, UI.NOW_MAX) do add("지금 찍기: " .. now[i], "blue") end
    if #now > UI.NOW_MAX then add(("지금 찍기: 외 %d점 ([찍은 순서] 탭)"):format(#now - UI.NOW_MAX), "blue") end
    for _, pl in ipairs(o.plan) do add(LV.PlanText(pl), pl.guess and "off" or "text") end
    local notes = {}
    if o.src then
      notes[#notes + 1] = ("특성은 %s의 %s 기록 순서"):format(o.src.who, o.src.kind)
    elseif #o.plan > 0 then
      notes[#notes + 1] = "특성: 확인 불가(같은 직업으로 찍은 기록이 없습니다)"
    end
    if o.avg then notes[#notes + 1] = ("어림 = 최근 %d레벨 평균 %s"):format(o.avgN, LV.Time(o.avg)) end
    if #notes > 0 then add(table.concat(notes, " · "), "off") end
  end
  add(("지난 레벨 기록 (%d개, 최근이 위)"):format(#o.rows), "label", true)
  if #o.rows == 0 then add(o.why or "아직 기록이 없습니다.", "off") end
  for i = #o.rows, 1, -1 do
    if #out >= UI.LEVEL_LINES then break end
    local r = o.rows[i]
    add(LV.RowText(r, o.level), r.level == o.level and "blue" or "text")
  end
  return out
end

-- [주문] 탭 (0.4.0) -----------------------------------------------------------

function UI.SpellHead(o)
  local SP = ns.Spell
  if not o.seen then return "다음 배울 주문", o.why or "" end
  local head = ("직업 상급자 기록: %s"):format(o.trainer or "이름 모름")
  if o.seenAt and date then
    local ok, d = pcall(date, "%m월 %d일", o.seenAt)
    if ok and d then head = head .. " (" .. d .. "에 봄)" end
  end
  local line
  local known = #o.now - o.unknown
  if #o.now == 0 then
    line = "지금 배울 주문은 없습니다."
  elseif known > 0 then
    line = ("지금 배울 수 있음 %d개 · 비용 %s"):format(known, SP.Money(o.nowCost))
    if o.unknown > 0 then line = line .. (" · 배웠는지 모름 %d개"):format(o.unknown) end
  else
    line = ("배웠는지 모름 %d개 (이 캐릭터로 상급자 창을 열면 확인)"):format(o.unknown)
  end
  return head, line
end

-- 줄 목록 { { 글, 색 이름, 굵게 } }
function UI.SpellLines(o)
  local SP = ns.Spell
  local out = {}
  local function add(t, c, b) out[#out + 1] = { t, c or "text", b } end
  if not o.seen then
    add(o.why or "확인 불가", "off")
    return out
  end
  if #o.now > 0 then
    add("지금 배울 수 있음", "label", true)
    for _, it in ipairs(o.now) do
      if #out >= UI.LEVEL_LINES - 3 then add(("… 외 %d개"):format(#o.now - (#out - 1)), "off") break end
      local s = ("%s · %d레벨 · %s"):format(SP.Label(it), it.level or 0, SP.Money(it.cost))
      if it.known == nil then s = s .. " · 배웠는지 모름" end
      add(s, it.known == nil and "off" or "blue")
    end
  end
  add(("앞으로 %d레벨"):format(SP.AHEAD), "label", true)
  if #o.ahead == 0 then add("기록에 앞으로 배울 주문이 없습니다.", "off") end
  for _, b in ipairs(o.ahead) do
    if #out >= UI.LEVEL_LINES - 1 then break end
    local names = {}
    for _, it in ipairs(b.items) do names[#names + 1] = SP.Label(it) end
    add(("%d레벨 · %s · %s"):format(b.level, SP.Money(b.cost), table.concat(names, ", ")))
  end
  if (o.noLevel or 0) > 0 then add(("필요 레벨을 못 읽은 주문 %d개는 뺐습니다."):format(o.noLevel), "off") end
  add("비용은 상급자 창에서 본 값입니다(평판 할인이 들어 있을 수 있음).", "off")
  return out
end

-- [장비] 탭 (0.5.0) -----------------------------------------------------------

function UI.GearHead(o)
  if not o.ready then return "장비 계획", o.why or "" end
  local head = ("%s BiS%s · 확보 %d / 착용 %d (칸 %d개)"):format(o.label or "지금 구간",
    o.cap and ("(" .. o.cap .. "레벨까지)") or "", o.secured or 0, o.worn or 0, o.need or 0)
  local line
  if #o.now > 0 then
    line = ("지금 얻을 수 있는 목표 %d개"):format(#o.now)
  elseif o.ahead[1] then
    line = ("다음 장비: %d레벨에 %d개"):format(o.ahead[1].level, #o.ahead[1].items)
  elseif #o.unknown > 0 then
    line = ("남은 목표 %d개 (얻는 레벨 모름)"):format(#o.unknown)
  else
    line = "남은 목표가 없습니다."
  end
  return head, line
end

function UI.GearLines(o)
  local GR = ns.Gear
  local out = {}
  local function add(t, c, b) out[#out + 1] = { t, c or "text", b } end
  if not o.ready then add(o.why or "확인 불가", "off") return out end
  local total, shown = #o.now + #o.unknown, 0
  for _, b in ipairs(o.ahead) do total = total + #b.items end
  local function full() return #out >= UI.LEVEL_LINES - 2 end -- 마지막 두 줄: "외 n개"·안내
  local function item(t, c) shown = shown + 1 add(t, c) end
  if #o.now > 0 then
    add("지금 얻을 수 있음", "label", true)
    for _, it in ipairs(o.now) do if full() then break end item(GR.ItemText(it), "blue") end
  end
  if o.ahead[1] and not full() then
    add("앞으로", "label", true)
    for _, b in ipairs(o.ahead) do
      for _, it in ipairs(b.items) do
        if full() then break end
        item(("%d레벨 · %s"):format(b.level, GR.ItemText(it)))
      end
    end
  end
  if #o.unknown > 0 and not full() then
    add(("얻는 레벨 모름 %d개"):format(#o.unknown), "label", true)
    for _, it in ipairs(o.unknown) do if full() then break end item(GR.ItemText(it), "off") end
  end
  if shown < total then add(("… 외 %d개 (줄이 모자라 뺐습니다)"):format(total - shown), "off") end
  add("칸별 자세한 BiS는 상황 비서 [장비](/상황)에서 봅니다.", "off")
  return out
end

local function RefreshLines(p, lines)
  local S = Skin()
  for i = 1, UI.LEVEL_LINES do
    local e = lines[i]
    local fs = p.rows[i]
    if S then S.SetFont(fs, e and e[3] or false, e and e[3] and 12 or 11, "") end
    fs:SetText(e and e[1] or "")
    Color(fs, Ink(e and e[2] or "text"))
  end
end

-- 창 --------------------------------------------------------------------------

local function Build()
  local S = Skin()
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(W, H)
  -- (시각 QA 2026-12-11) MEDIUM이면 유닛 프레임·행동 단추·버프 아이콘이 창 위에 그려져서 HIGH + 맨 앞으로
  f:SetFrameStrata("HIGH")
  pcall(f.SetToplevel, f, true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db and type(ns.db.ui) == "table" then ns.db.ui.pos = { p, rp, x, y } end
  end)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  f.bg = bg
  if S then
    if S.T then S.Solid(bg, S.T.bg0, 0.97) else S.Solid(bg, S.BG, 0.95) S.TopLine(f) end
  end
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
  f.title:SetText("성장 비서")
  if S then S.Title(f.title, 15) end

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  if S then S.FlatButton(close, "×") end
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close

  f.tabs = {}
  for i, t in ipairs(UI.TABS) do
    local b = NewButton(f, t[2], 84, 18)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 88, -34)
    b.tab = t[1]
    b:SetScript("OnClick", function(self) Safe("탭 바꾸기", UI.Open, self.tab) end)
    f.tabs[i] = b
  end

  f.head = NewText(f, true, 12)
  f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -60)
  f.head:SetWidth(W - 28)
  f.sug = NewText(f, false, 12, Ink("blue"))
  f.sug:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -78)
  f.sug:SetWidth(W - 28)

  f.views = { tree = BuildTree(f), order = BuildOrder(f), level = BuildLevel(f), spell = BuildLevel(f), gear = BuildLevel(f) }

  f:SetScript("OnShow", function() Safe("창 갱신", UI.Refresh) end)
  f:SetScript("OnHide", function() UI.HideTip() end)

  f:Hide()
  f.embedded = true -- 아래 Dock(nil)이 독립 창 자리로 놓도록
  return f
end

-- (0.7.0) 메인 창 안에 붙이기 / 독립 창으로 되돌리기 ------------------------------------
local DOCK_TOP = 60 -- 머리 글(-60)이 페이지 맨 위에 오도록
local function Chrome(f)
  local out = { f.bg, f.title, f.close }
  for _, b in ipairs(f.tabs) do out[#out + 1] = b end
  return out
end

local function Dock(page)
  local f = frame
  if page then
    if f.host == page and f.embedded then return end
    ns.AC.DockWindow(f, page, DOCK_TOP, Chrome(f))
  else
    if not f.embedded then return end
    if type(ns.AC.DockWindow) == "function" then ns.AC.DockWindow(f, nil, 0, Chrome(f)) end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    f:SetSize(W, H)
    pcall(f.SetFrameStrata, f, "HIGH")
    f:EnableMouse(true)
    for _, r in ipairs(Chrome(f)) do r:Show() end
    local p = ns.db and type(ns.db.ui) == "table" and ns.db.ui.pos
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
  end
  f.embedded, f.host = page ~= nil, page
end

-- 메인 창 안에 띄울지: 코어가 0.4.1 이상이고 예전 창 스위치가 꺼져 있을 때
local function Embedded()
  local AC = ns.AC
  return type(AC.UsesMainWindow) == "function" and type(AC.MainState) == "function"
    and type(AC.DockWindow) == "function" and AC.UsesMainWindow() == true
end
UI.Embedded = Embedded
local syncing = false

-- (0.7.1) [장비]는 아이템 › 업그레이드 페이지의 작은 탭 [레벨 순] (코어 0.4.2 RegisterPagePart, 승인 A2).
--   상황 비서 [칸별 목표]·길잡이 [퀘스트 보상]과 한 페이지. 코어가 0.4.1이면 예전처럼 성장 › 장비
local GEAR_PART = { cat = "item", id = "upgrade", part = "level", title = "레벨 순", order = 20 }
UI.GEAR_PART = GEAR_PART
local function HasParts() return type(ns.AC.RegisterPagePart) == "function" end

-- 탭 이름 → 메인 창 cat, id, part
local function Target(name)
  if name == "gear" and HasParts() then return GEAR_PART.cat, GEAR_PART.id, GEAR_PART.part end
  return "growth", name, nil
end
UI.Target = Target

local function Showing(name, cat, id, part)
  local c, i, p = Target(name)
  return cat == c and id == i and (p == nil or part == p)
end

-- 메인 창 [성장] 메뉴의 그 탭으로 (전투 중이면 코어가 전투 뒤에 엶)
local function ShowInMain()
  local shown, cat, id, part = ns.AC.MainState()
  if shown and Showing(view, cat, id, part) and frame.embedded and frame:IsShown() then
    UI.Refresh()
    return
  end
  syncing = true
  pcall(ns.AC.OpenMain, Target(view))
  syncing = false
end

local function Standalone()
  if frame.embedded then
    frame:Hide()
    Dock(nil)
  end
end

-- 머리 두 줄 글(시험에서도 씀)
function UI.HeadText(res, why)
  if not res then return why or "특성 정보를 읽을 수 없습니다", "" end
  local head = ("남은 점수 %s · 찍은 점수 %d"):format(res.remaining and tostring(res.remaining) or "확인 불가", res.spent)
  if res.total then head = head .. "/" .. res.total end
  if not ns.Talent.CHECKED[res.class or ""] then head = head .. " · 줄기 이름은 아직 게임 확인 전" end
  local sug, swhy = ns.Record.Suggest(res)
  local line
  if sug then
    line = ("다음 추천: %s (%d/%d, %s의 %s 기록)"):format(ns.Talent.Label(sug.node), sug.step, sug.total, sug.who, sug.kind)
  else
    line = "다음 추천: " .. tostring(swhy)
  end
  return head, line, sug, swhy
end

function UI.Refresh()
  if not (frame and frame:IsShown()) then return end
  local res, why = ns.Talent.Read()
  if res then ns.Record.Update(res) end
  UI.res = res
  local head, line, sug, swhy = UI.HeadText(res, why)
  UI.sug, UI.sugWhy = sug, swhy
  local lo
  if view == "level" then
    lo = ns.Level.Read()
    head, line = ns.Level.HeadText(lo)
  end
  local so
  if view == "spell" then
    so = ns.Spell.Plan()
    head, line = UI.SpellHead(so)
  end
  local go
  if view == "gear" then
    go = ns.Gear.Plan()
    head, line = UI.GearHead(go)
  end
  frame.head:SetText(head)
  frame.sug:SetText(line)
  for k, p in pairs(frame.views) do if k == view then p:Show() else p:Hide() end end
  for _, b in ipairs(frame.tabs) do
    local fs = b.GetFontString and b:GetFontString()
    if fs then Color(fs, b.tab == view and Ink("title") or Ink("off")) end
  end
  if view == "order" then RefreshOrder(frame.views.order, res)
  elseif view == "level" then RefreshLines(frame.views.level, UI.LevelLines(lo))
  elseif view == "spell" then RefreshLines(frame.views.spell, UI.SpellLines(so))
  elseif view == "gear" then RefreshLines(frame.views.gear, UI.GearLines(go))
  else RefreshTree(frame.views.tree, res) end
end

-- (0.8.0) 공통 틀 카드 페이지(UI/KitPages.lua)를 쓰는지: 틀이 있고 메인 창 안에 띄울 때
local function Native() return ns.KitPages ~= nil and ns.KitPages.Active() and Embedded() end
UI.Native = Native
function UI.SetView(name) view = name end

function UI.Open(name)
  if name ~= "tree" and name ~= "order" and name ~= "level" and name ~= "spell" and name ~= "gear" then return false end
  view = name
  if Native() then
    ns.KitPages.Dirty()
    pcall(ns.AC.OpenMain, Target(view))
    return true
  end
  frame = frame or Build()
  if Embedded() then
    ShowInMain()
    return true
  end
  Standalone()
  if not frame:IsShown() then frame:Show() else UI.Refresh() end
  return true
end

function UI.Queue()
  if Native() then ns.KitPages.Dirty() return end
  if UI.IsShown() then ns.AfterCombat("창 갱신", UI.Refresh) end
end

function UI.Toggle()
  if Native() then
    if UI.IsShown() then ns.AC.CloseMain() return end
    if InCombatLockdown and InCombatLockdown() then ns.Print("전투 중이라 전투가 끝나면 창을 엽니다.") end
    ns.AfterCombat("창 열기", function()
      ns.KitPages.Dirty()
      pcall(ns.AC.OpenMain, Target(view))
    end)
    return
  end
  if UI.IsShown() then
    if frame.embedded then ns.AC.CloseMain() else frame:Hide() end
    return
  end
  if InCombatLockdown and InCombatLockdown() then
    ns.Print("전투 중이라 전투가 끝나면 창을 엽니다.")
  end
  ns.AfterCombat("창 열기", function()
    frame = frame or Build()
    if Embedded() then
      ShowInMain()
      return
    end
    Standalone()
    if not frame:IsShown() then frame:Show() end
  end)
end

function UI.Hide() if frame then frame:Hide() end end

-- 보이는지: 독립 창이면 창, 메인 창 안이면 메인 창이 열려 있고 [성장]의 탭 페이지가 보일 때
function UI.IsShown()
  if Native() then
    local shown, cat, id, part = ns.AC.MainState()
    if not shown then return false end
    for _, t in ipairs(UI.TABS) do if Showing(t[1], cat, id, part) then return true end end
    return false -- [바로 가기] 등 다른 탭
  end
  if not (frame and frame:IsShown()) then return false end
  if not frame.embedded then return true end
  local shown, cat, id, part = ns.AC.MainState()
  return shown and (cat == "growth" or Showing("gear", cat, id, part))
end
function UI.Frame() return frame end
function UI.View() return view end

-- (0.7.0) 메인 창 [성장] 메뉴 페이지 등록: 특성·찍은 순서·레벨·주문·장비 (바로 가기 탭은 코어가 따로 붙임)
-- (0.8.0) 공통 틀이 있으면 UI/KitPages.lua가 카드 페이지로 등록(이 창을 붙이지 않음)
local function KitReady()
  if type(ns.AC.Get) ~= "function" then return false end
  local ok, k = pcall(ns.AC.Get, "Kit")
  return ok and type(k) == "table"
end
if type(ns.AC.RegisterPage) == "function" and not KitReady() then
  for i, t in ipairs(UI.TABS) do
    local name = t[1]
    local usePart = name == "gear" and HasParts()
    local reg = {
      title = usePart and GEAR_PART.title or t[2],
      order = usePart and GEAR_PART.order or i * 10,
      pageTitle = "업그레이드",
      pageOrder = 20,
      module = ns.MODULE_ID,
      secure = true, -- 전투 중에는 열지 않음(예전 창과 같은 규칙)
      build = function() end, -- 빈 틀. 보일 때 이 창을 붙임
      onShow = function(pg)
        frame = frame or Build()
        Dock(pg.frame)
        if not syncing then view = name end
        if frame:IsShown() then UI.Refresh() else frame:Show() end
      end,
      onHide = function()
        if frame and frame.embedded then frame:Hide() end
      end,
    }
    if usePart then
      ns.AC.RegisterPagePart(GEAR_PART.cat, GEAR_PART.id, GEAR_PART.part, reg)
    else
      ns.AC.RegisterPage("growth", name, reg)
    end
  end
end
