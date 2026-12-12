-- 레시피 목록 화면 (2단계): 메인 창에서 전문기술을 누르면 열립니다(UI.Open("recipes", 전문기술 키)).
--   배운 것 먼저, 회색 시작 숙련도가 낮은 순. 이름 색은 전문기술 창에서 본 색(배운 레시피만)이고,
--   안 배운 레시피는 흐린 글자 + "(안 배움)". 둘째 줄은 재료(이름을 아직 모르면 "아이템 #번호").
--   마우스 휠로 넘깁니다. [전체]/[배움]/[안 배움]으로 거릅니다.
--   (고도화 4단계) 이름 검색칸과 획득 상태 거르기([상태: 전체]를 누를 때마다 바뀜, 안 배운 레시피만),
--   줄을 누르면 레시피 상세 화면(UI/Recipe.lua, UI.Open("recipe", { key, id }))이 열립니다.
local _, ns = ...
if not ns.AC or not ns.UI then return end
local UI, Safe = ns.UI, ns.Safe

local ROWS = 6
local ROW_H = 32

-- Enum.TradeskillRelativeDifficulty 색 (0 주황, 1 노랑, 2 초록, 3 회색) = 게임 전문기술 창과 같은 색
local DIFF = {
  [0] = { 1, 0.50, 0.25 }, [1] = { 1, 1, 0 }, [2] = { 0.25, 0.75, 0.25 }, [3] = { 0.50, 0.50, 0.50 },
}
local DIFF_KO = { [0] = "주황", [1] = "노랑", [2] = "초록", [3] = "회색" }
ns.DIFF, ns.DIFF_KO = DIFF, DIFF_KO

local FILTERS = { { "all", "전체" }, { "learned", "배움" }, { "unlearned", "안 배움" } }

-- 획득 상태 거르기 (Know.State 값 묶음). 처음 것은 거르지 않음
local STATES = {
  { "all", "상태: 전체" },
  { "confirmed", "상태: 확인됨", { confirmed = true } },
  { "external", "상태: 외부 자료", { external = true, partial = true } },
  { "guess", "상태: 조사·추정", { research = true, trainerGuess = true } },
  { "unverified", "상태: 미검증", { unverified = true, none = true } },
}
ns.RECIPE_STATES = STATES

-- 이름 검색 + 상태 거르기 (시험에서도 씀). 상태 거르기는 안 배운 레시피만 남김
local function Narrow(list, text, stateIdx)
  local st = STATES[stateIdx or 1]
  local want = st and st[3]
  text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
  if text == "" and not want then return list end
  local K, out = ns.Know, {}
  for _, e in ipairs(list) do
    local ok = text == "" or (e.name and e.name:find(text, 1, true)) or (e.outName and e.outName:find(text, 1, true))
    if ok and want then ok = not e.learned and K ~= nil and want[K.State(e.id)] == true end
    if ok then out[#out + 1] = e end
  end
  return out
end
ns.NarrowRecipes = Narrow

-- (고도화 5단계) 상태 배지: 글, 색. 확인 = ACCENT, 외부 자료 = 흰색, 추정·미검증·조사 = 노랑, 미확인 = 회색.
--   내가 [정보 틀림]을 표시한 레시피는 "틀림 표시"(빨강)가 먼저입니다.
local BADGE = {
  confirmed = { "확인", "accent" }, external = { "외부 자료", "white" }, partial = { "후보", "white" },
  research = { "조사 필요", "yellow" }, trainerGuess = { "추정", "yellow" }, unverified = { "미검증", "yellow" },
  none = { "미확인", "gray" },
}
local function StateBadge(state, recipeID)
  local S = UI.Skin()
  local note = recipeID and ns.Know and ns.Know.Note and ns.Know.Note(recipeID)
  if note and note.bad then return "틀림 표시", S and S.INK.bad or { 0.93, 0.36, 0.30 } end
  local b = BADGE[state] or BADGE.none
  local col
  if b[2] == "accent" then col = S and (S.Accent and S.Accent() or S.ACCENT) or { 0.72, 0.70, 0.66 }
  elseif b[2] == "white" then col = { 1, 1, 1 }
  elseif b[2] == "yellow" then col = { 1, 0.82, 0 }
  else col = S and S.INK.off or { 0.55, 0.51, 0.45 } end
  return b[1], col
end
ns.StateBadge = StateBadge

local function ReagentText(list)
  local parts = {}
  for _, r in ipairs(list or {}) do
    parts[#parts + 1] = string.format("%s ×%d", r.name or ("아이템 #" .. tostring(r.id)), r.n or 0)
  end
  if #parts == 0 then return "재료 정보 없음" end
  return table.concat(parts, ", ")
end
ns.ReagentText = ReagentText

local function Build(f)
  local S = UI.Skin()
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  p.offset, p.filter, p.search, p.stateIdx = 0, "all", "", 1

  -- (고도화 5단계) 탭 화면이라 [← 목록] 없음
  p.head = UI.NewText(p, true, 12)
  p.head:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -3)
  p.head:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -3)

  p.filters = {}
  for i, fl in ipairs(FILTERS) do
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(58, 18)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + (i - 1) * 62, -22)
    b:SetText(fl[2])
    if S then S.FlatButton(b) end
    b.filter = fl[1]
    b:SetScript("OnClick", function(self)
      p.filter, p.offset = self.filter, 0
      Safe("레시피 거르기", UI.Refresh)
    end)
    p.filters[i] = b
  end

  -- 3단계: 목표·계획 화면으로
  local plan = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  plan:SetSize(96, 18)
  plan:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -22)
  plan:SetText("목표·계획 →")
  if S then S.FlatButton(plan) end
  plan:SetScript("OnClick", function() Safe("계획 보기", UI.Open, "plan", p.key) end)
  p.plan = plan

  -- (고도화 4단계) 셋째 줄: 이름 검색 + 상태 거르기
  local label = UI.NewText(p, false, 11, S and S.INK.label)
  label:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -47)
  label:SetText("찾기")
  local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  eb:SetSize(150, 18)
  eb:SetPoint("TOPLEFT", p, "TOPLEFT", 46, -44)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(30)
  eb:SetScript("OnTextChanged", function(self)
    local t = self:GetText() or ""
    if t == p.search then return end
    p.search, p.offset = t, 0
    Safe("레시피 찾기", UI.Refresh)
  end)
  eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  p.edit = eb
  local st = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  st:SetSize(120, 18)
  st:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -44)
  st:SetText(STATES[1][2])
  if S then S.FlatButton(st) end
  st:SetScript("OnClick", function()
    p.stateIdx, p.offset = (p.stateIdx % #STATES) + 1, 0
    Safe("상태 거르기", UI.Refresh)
  end)
  p.stateBtn = st

  p.rows = {}
  for i = 1, ROWS do
    -- 줄 = 버튼: 누르면 레시피 상세
    local r = CreateFrame("Button", nil, p)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -68 - (i - 1) * (ROW_H + 1))
    r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -68 - (i - 1) * (ROW_H + 1))
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.06) end
    r:SetScript("OnClick", function(self)
      if self.id then Safe("레시피 상세", UI.Open, "recipe", { key = p.key, id = self.id }) end
    end)
    r.name = UI.NewText(r, true, 12)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -150, 0)
    -- (고도화 5단계) 맨 오른쪽 상태 배지(안 배운 레시피만), 그 왼쪽에 회색 숙련도
    r.badge = UI.NewText(r, true, 10)
    r.badge:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -1)
    r.badge:SetJustifyH("RIGHT")
    r.right = UI.NewText(r, false, 11, S and S.INK.label)
    r.right:SetPoint("TOPRIGHT", r.badge, "TOPLEFT", -6, 1)
    r.right:SetJustifyH("RIGHT")
    r.mats = UI.NewText(r, false, 10, S and S.INK.label)
    r.mats:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -15)
    r.mats:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -15)
    if r.mats.SetWordWrap then r.mats:SetWordWrap(false) end
    r:Hide()
    p.rows[i] = r
  end

  p.empty = UI.NewText(p, false, 12, S and S.INK.off)
  p.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -72)
  p.empty:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -72)

  p.foot = UI.NewText(p, false, 10, S and S.INK.label)
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)
  p.foot:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)

  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, (self.offset or 0) - (delta > 0 and 1 or -1) * (ROWS - 1))
    Safe("레시피 넘기기", UI.Refresh)
  end)
  p:Hide()
  return p
end

local function ProfName(key)
  local rec = ns.Char()
  local e = rec.profs[key]
  return type(e) == "table" and e.name or tostring(key)
end

local function Refresh(p, key)
  local S = UI.Skin()
  p.key = key
  local R = ns.Recipes
  local sum = R and R.Summary(key)
  local list = Narrow(R and R.List(key, p.filter) or {}, p.search, p.stateIdx)
  p.list = list
  if sum and sum.total then
    p.head:SetText(string.format("%s · 레시피 %d/%d · 숙련도 %s 때 색 · %s", ProfName(key), sum.learnedN or 0,
      sum.total, tostring(sum.rank or "?"), ns.Ago(sum.at)))
  else
    p.head:SetText(ProfName(key))
  end
  for _, b in ipairs(p.filters) do
    local fs = b.GetFontString and b:GetFontString()
    if fs and S then UI.Color(fs, b.filter == p.filter and S.INK.title or S.INK.off) end
  end
  p.stateBtn:SetText(STATES[p.stateIdx][2])
  local sfs = p.stateBtn.GetFontString and p.stateBtn:GetFontString()
  if sfs and S then UI.Color(sfs, p.stateIdx > 1 and S.INK.title or S.INK.off) end
  local maxOff = math.max(0, #list - ROWS)
  if p.offset > maxOff then p.offset = maxOff end
  for i = 1, ROWS do
    local r, e = p.rows[i], list[p.offset + i]
    r.id = e and e.id or nil
    if e then
      local name = e.name
      if not e.learned then name = name .. " (안 배움)" end
      r.name:SetText(name)
      if e.learned and e.color and DIFF[e.color] then
        UI.Color(r.name, DIFF[e.color])
      elseif S then
        UI.Color(r.name, e.learned and S.INK.text or S.INK.off)
      end
      local right = e.gray and ("회색 " .. e.gray) or ""
      if e.ups and e.ups > 1 then right = right .. " · +" .. e.ups end
      r.right:SetText(right)
      local bt, bc = "", nil
      if not e.learned then bt, bc = ns.StateBadge(ns.Know and ns.Know.State(e.id) or "none", e.id) end
      r.badge:SetText(bt)
      if bc then UI.Color(r.badge, bc) end
      local mats = ReagentText(e.reagents)
      if e.qmax and e.qmax > 1 then
        mats = (e.qmin == e.qmax and ("×" .. e.qmax) or (e.qmin .. "~" .. e.qmax .. "개")) .. " 만듦 · " .. mats
      end
      if not e.learned and ns.Trainer then mats = ns.Trainer.SourceText(e.id, key, true) .. " · " .. mats end -- 5단계 습득처
      r.mats:SetText(mats)
      r:Show()
    else
      r:Hide()
    end
  end
  if not sum then
    p.empty:SetText("아직 레시피 기록이 없습니다. 이 전문기술 창을 한 번 열어 주세요(채집 전문기술은 제작 창이 없습니다).")
  elseif #list == 0 then
    p.empty:SetText("이 조건에 맞는 레시피가 없습니다.")
  end
  p.empty:SetShown(#list == 0)
  if #list > 0 then
    p.foot:SetText(string.format("%d-%d / %d · 휠로 넘김 · 줄을 누르면 상세 · 색은 전문기술 창에서 본 색",
      p.offset + 1, math.min(#list, p.offset + ROWS), #list))
  else
    p.foot:SetText("")
  end
end

UI.views.recipes = { Build = Build, Refresh = Refresh }
