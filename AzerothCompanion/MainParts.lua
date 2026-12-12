-- (0.4.2) 한 페이지 안의 작은 탭(부분 화면): 여러 모듈이 같은 페이지에 화면을 하나씩 넣습니다.
--   처음 쓰는 곳: 아이템 › 업그레이드 = 상황 비서 [장비](칸별 목표) + 성장 비서 [장비](레벨 순) + 길잡이 추천 장비(퀘스트 보상)
--   (research/main_ui/12 A2 "장비 탭 3곳을 한 화면으로", 2026-12-11 사용자 승인)
--   · 페이지 맨 위에 작은 탭 줄(높이 24 단추)을 그리고, 그 아래 칸에 고른 작은 탭의 화면만 보입니다.
--   · 작은 탭 화면도 처음 보일 때 한 번만 build하고, 그다음은 보이기·숨기기만 합니다(페이지와 같은 규칙).
--   · 작은 탭 하나라도 secure면 페이지가 secure입니다(전투 중에는 코어가 전투 뒤에 엶).
--   · 마지막으로 본 작은 탭은 AzerothCompanionDB.main.parts["cat/id"]에 저장합니다.
-- 공개 함수 (AzerothCompanion.*)
--   RegisterPagePart(cat, id, part, { title, order, build(parent, p), onShow(p), onHide(p), refresh(p), secure, module,
--                                     pageTitle, pageOrder }) → true/false
--       p = { cat, id, part, frame, title } (모듈이 RegisterPage에서 받던 page 표와 같은 모양: p.frame에 붙이면 됨)
--       pageTitle·pageOrder = 페이지(위쪽 탭) 이름·순서. 처음 준 값을 씁니다(없으면 작은 탭 이름·순서)
--   OpenMain(cat, id, part) 그 작은 탭으로 열기 / MainState()의 넷째 값 = 보이는 작은 탭
--   MarkPageDirty(cat, id) 그대로 씁니다(보이는 작은 탭을 다시 그림)
local _, ns = ...
local AC = ns.AC
local Safe = ns.Safe

local BAR_H = 34 -- 작은 탭 줄 높이(단추 24 + 아래 여백)
ns.PART_BAR_H = BAR_H

local hosts = {}

local function S() return ns.Skin end

local function Saved(h, part)
  local d = ns.MainDB and ns.MainDB()
  if not d then return nil end
  if type(d.parts) ~= "table" then d.parts = {} end
  if part ~= nil then d.parts[h.key] = part end
  return d.parts[h.key]
end

local function FindPart(h, part)
  for _, p in ipairs(h.parts) do if p.part == part then return p end end
  return nil
end

-- (0.5.0) 작은 탭 = 밑줄형 하나로 통일(시각 QA 20261211_main_ui_3: 페이지마다 작은 탭 모양이 달랐음).
--   글 + 고른 탭만 청록 밑줄 2px. SetLabel·GetLabel·SetKind("selected"|"ghost")·cKind·cText는 단추와 같은 이름
local function UnderTab(parent)
  local s = S()
  local T = s.T
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(26)
  b.cText = s.Text(b, true, s.TYPE.bodyS, T.text2)
  b.cText:SetPoint("CENTER", b, "CENTER", 0, 1)
  b.cText:SetJustifyH("CENTER")
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 4, 0)
  b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 0)
  b.line:SetHeight(2)
  function b.SetLabel(self, t) self.cText:SetText(t or "") end
  function b.GetLabel(self) return self.cText:GetText() end
  function b.SetKind(self, kind)
    self.cKind = kind
    local on = kind == "selected"
    s.Ink(self.cText, on and T.text or T.text2)
    s.Solid(self.line, T.accent, on and 1 or 0)
  end
  b:SetScript("OnEnter", function(self) if self.cKind ~= "selected" then s.Ink(self.cText, T.text) end end)
  b:SetScript("OnLeave", function(self) self:SetKind(self.cKind) end)
  return b
end
ns.UnderTab = UnderTab

local function DrawBar(h)
  if not h.bar then return end
  local x = 0
  for i, p in ipairs(h.parts) do
    local b = h.buttons[i]
    if not b then
      b = UnderTab(h.bar)
      b:SetScript("OnClick", function(self) Safe("작은 탭", ns.ShowPart, h, self.part) end)
      h.buttons[i] = b
    end
    b.part = p.part
    b:SetLabel(p.title)
    local w = b.cText.GetStringWidth and tonumber(b.cText:GetStringWidth()) or 0
    b:SetWidth(math.max(56, (w or 0) + 24))
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", h.bar, "TOPLEFT", x, -3) -- 밑줄이 아래 구분선(바닥에서 4) 바로 위에 오게
    x = x + b:GetWidth() + 4
    b:SetKind(p.part == h.cur and "selected" or "ghost")
    b:Show()
  end
  for i = #h.parts + 1, #h.buttons do h.buttons[i]:Hide(); h.buttons[i].part = nil end
end

local function HidePart(p)
  if p and p.frame then
    p.frame:Hide()
    if p.onHide then Safe("작은 탭 숨김 " .. p.part, p.onHide, p) end
  end
end

local function BuildPart(h, p)
  if p.frame or p.failed then return p.frame end
  local f = CreateFrame("Frame", nil, h.body)
  f:SetAllPoints(h.body)
  f:Hide()
  p.frame = f
  if not Safe("작은 탭 만들기 " .. h.key .. "/" .. p.part, p.build, f, p) then
    p.failed, p.frame = true, nil
    return nil
  end
  p.dirty = true
  return f
end

-- 고른 작은 탭 보이기 (페이지가 보일 때만)
function ns.ShowPart(h, part)
  if not h.body then return end
  local p = FindPart(h, part) or FindPart(h, Saved(h)) or h.parts[1]
  if not p then return end
  local old = h.cur and FindPart(h, h.cur)
  if old and old ~= p then HidePart(old) end
  h.cur = p.part
  Saved(h, p.part)
  local f = BuildPart(h, p)
  if h.note then h.note:SetShown(f == nil) end
  if f then
    f:Show()
    if p.onShow then Safe("작은 탭 보임 " .. p.part, p.onShow, p) end
    if p.dirty and p.refresh then p.dirty = nil; Safe("작은 탭 그리기 " .. p.part, p.refresh, p) end
  end
  DrawBar(h)
end

local function Register(h)
  AC.RegisterPage(h.cat, h.id, {
    title = h.title, order = h.order, secure = h.secure, module = h.module,
    build = h.fnBuild, onShow = h.fnShow, onHide = h.fnHide, refresh = h.fnRefresh,
  })
end

local function Host(cat, id, def)
  local key = cat .. "/" .. id
  local h = hosts[key]
  if h then return h end
  h = { key = key, cat = cat, id = id, parts = {}, buttons = {}, seq = 0 }
  h.title = type(def.pageTitle) == "string" and def.pageTitle or nil
  h.order = tonumber(def.pageOrder)
  h.fnBuild = function(page)
    local s = S()
    h.page = page
    h.bar = CreateFrame("Frame", nil, page)
    h.bar:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    h.bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
    h.bar:SetHeight(BAR_H)
    h.line = h.bar:CreateTexture(nil, "ARTWORK")
    h.line:SetPoint("BOTTOMLEFT", h.bar, "BOTTOMLEFT", 0, 4)
    h.line:SetPoint("BOTTOMRIGHT", h.bar, "BOTTOMRIGHT", 0, 4)
    h.line:SetHeight(1)
    s.Solid(h.line, s.T.line, 1)
    h.body = CreateFrame("Frame", nil, page)
    h.body:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -BAR_H)
    h.body:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    h.note = s.Text(h.body, false, s.TYPE.bodyS, s.T.muted)
    h.note:SetPoint("TOPLEFT", h.body, "TOPLEFT", 4, -8)
    h.note:SetText("이 화면을 만드는 중 오류가 났습니다. /비서 상태 맨 아래에 기록됩니다.")
    h.note:Hide()
    for _, p in ipairs(h.parts) do if p.frame then p.frame:SetParent(h.body); p.frame:SetAllPoints(h.body) end end
  end
  h.fnShow = function(pg)
    local want = h.want
    h.want = nil
    local p = FindPart(h, want or h.cur) or FindPart(h, Saved(h)) or h.parts[1]
    -- 페이지가 다시 그릴 차례면 작은 탭이 그림(코어가 페이지 refresh를 한 번 더 부르지 않게 페이지 표시는 지움)
    if p and type(pg) == "table" and pg.dirty then p.dirty = true end
    ns.ShowPart(h, p and p.part)
    if type(pg) == "table" then pg.dirty = nil end
  end
  h.fnHide = function()
    HidePart(h.cur and FindPart(h, h.cur))
  end
  h.fnRefresh = function()
    local p = h.cur and FindPart(h, h.cur)
    if p and p.frame and p.refresh then p.dirty = nil; Safe("작은 탭 그리기 " .. p.part, p.refresh, p) end
  end
  hosts[key] = h
  return h
end

function AC.RegisterPagePart(cat, id, part, def)
  if type(cat) ~= "string" or type(id) ~= "string" or id == "" or type(part) ~= "string" or part == ""
      or type(def) ~= "table" or type(def.build) ~= "function" then
    return false
  end
  if not (ns.MAIN and AC.Categories) then return false end
  local okCat = false
  for _, c in ipairs(AC.Categories()) do if c.id == cat then okCat = true end end
  if not okCat then return false end
  local h = Host(cat, id, def)
  local p = FindPart(h, part)
  if not p then
    h.seq = h.seq + 1
    p = { cat = cat, id = id, part = part, seq = h.seq }
    h.parts[#h.parts + 1] = p
  elseif p.frame and def.build ~= p.build then
    p.frame:Hide()
    p.frame = nil
  end
  p.title = type(def.title) == "string" and def.title ~= "" and def.title or part
  p.order = tonumber(def.order) or 100
  p.build = def.build
  p.onShow = type(def.onShow) == "function" and def.onShow or nil
  p.onHide = type(def.onHide) == "function" and def.onHide or nil
  p.refresh = type(def.refresh) == "function" and def.refresh or nil
  p.secure = def.secure and true or nil
  p.module = type(def.module) == "string" and def.module or nil
  p.failed = nil
  table.sort(h.parts, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.seq < b.seq
  end)
  h.title = h.title or p.title
  h.order = h.order or p.order
  h.secure = nil
  for _, q in ipairs(h.parts) do if q.secure then h.secure = true end end
  Register(h)
  if h.bar then DrawBar(h) end
  return true
end

-- 코어 안에서: 다음에 그 페이지가 보일 때 열 작은 탭
function ns.WantPart(cat, id, part)
  local h = hosts[cat .. "/" .. id]
  if h and FindPart(h, part) then h.want = part end
end

-- 코어 안에서: 그 페이지에서 보이는 작은 탭(작은 탭이 없는 페이지면 nil)
function ns.PartOf(cat, id)
  local h = hosts[cat .. "/" .. id]
  return h and h.cur or nil
end

ns.PartHost = function(cat, id) return hosts[cat .. "/" .. id] end -- 시험용
