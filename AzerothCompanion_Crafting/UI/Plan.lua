-- 목표·계획 화면 (3단계): UI.Open("plan", 전문기술 키). 레시피 화면의 [계획] 또는 /제작 목표 로 엽니다.
--   목표 숙련도를 넣고 [정하기]. 방법 세 가지(횟수 최소/재료 최소/보유 재료 활용) 중 고르면 바로 다시 계산합니다.
--   [단계]: 추천 순서(숙련도 구간·약 N회·예상 색) · [재료]: 필요한 재료 합계와 지금 가진 수 · [동선](8단계): 들를 곳과 순서.
--   모든 숫자는 예상값입니다(Plan.lua 머리말 참고).
--   (레벨링 플래너 1차, 0.16.0) [계획] 탭의 아래쪽은 기본으로 플래너 카드(현재·목표, 단계 한 장씩, 재료·가능 횟수·부족,
--     대체 루트, 전체 재료 한 줄)입니다. [목록]을 누르면 예전 단계 목록 그대로. 고른 보기는 ui.planView에 저장합니다.
--     목표 빠른 선택 [+10] [+25] [단계] [최대]. 계산은 Planner.lua(보관본), 화면 위쪽(목표·방법)은 그대로입니다.
local _, ns = ...
if not ns.AC or not ns.UI or not ns.Plan then return end
local UI, Safe, P = ns.UI, ns.Safe, ns.Plan

local ROWS = 6
local ROW_H = 30

local function Btn(p, w, text, fn)
  local S = UI.Skin()
  local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  b:SetSize(w, 18)
  b:SetText(text)
  if S then S.FlatButton(b) end
  b:SetScript("OnClick", fn)
  return b
end

local function ProfName(key)
  local e = ns.Char().profs[key]
  return type(e) == "table" and e.name or tostring(key)
end

local function Apply(p)
  local key = p.key
  local ok, why = P.SetGoal(key, p.edit:GetText())
  if p.edit.ClearFocus then p.edit:ClearFocus() end
  p.msg = (not ok) and why or nil
  UI.Refresh()
end

local function Build(f)
  local S = UI.Skin()
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, UI.TOP)
  p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  p.offset, p.tab = 0, "steps"

  -- (고도화 5단계) 탭 화면이라 [← 레시피] 없음. 이 패널을 [계획](단계)과 [수급](재료·동선·체크) 탭이 같이 씀(p.section)
  p.section = "plan"

  p.head = UI.NewText(p, true, 12)
  -- 9단계: 체크리스트 화면
  p.check = Btn(p, 64, "체크", function() Safe("체크리스트", UI.Open, "check", p.key) end)
  p.check:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, 0)
  p.head:SetPoint("LEFT", p, "TOPLEFT", 12, -9)
  p.head:SetPoint("RIGHT", p.check, "LEFT", -6, 0)

  local label = UI.NewText(p, false, 11, S and S.INK.label)
  label:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -25)
  label:SetText("목표")
  p.goalLabel = label
  -- 수급 탭에서는 목표 입력 대신 한 줄 안내
  p.supplyInfo = UI.NewText(p, false, 11, S and S.INK.label)
  p.supplyInfo:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -25)
  p.supplyInfo:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -25)
  p.supplyInfo:Hide()
  local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  eb:SetSize(44, 18)
  eb:SetPoint("TOPLEFT", p, "TOPLEFT", 46, -22)
  eb:SetAutoFocus(false)
  eb:SetNumeric(true)
  eb:SetMaxLetters(3)
  eb:SetScript("OnEnterPressed", function() Safe("목표 정하기", Apply, p) end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  p.edit = eb
  p.set = Btn(p, 52, "정하기", function() Safe("목표 정하기", Apply, p) end)
  p.set:SetPoint("LEFT", eb, "RIGHT", 6, 0)
  p.clear = Btn(p, 52, "지우기", function()
    Safe("목표 지우기", P.ClearGoal, p.key)
    p.msg = nil
    UI.Refresh()
  end)
  p.clear:SetPoint("LEFT", p.set, "RIGHT", 4, 0)

  -- (레벨링 플래너) 목표 빠른 선택
  p.quick = {}
  for i = 1, 4 do
    local b = Btn(p, 40, "", function(self)
      if not self.value then return end
      local ok, why = P.SetGoal(p.key, self.value)
      p.msg = (not ok) and why or nil
      p.stepIdx = 1
      UI.Refresh()
    end)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 212 + (i - 1) * 43, -22)
    b:Hide()
    p.quick[i] = b
  end
  -- (레벨링 플래너) [목록] ↔ [플래너]
  p.viewBtn = Btn(p, 60, "목록", function()
    p.view = p.view == "list" and "planner" or "list"
    local u = ns.db and ns.db.ui
    if type(u) == "table" then u.planView = p.view end
    p.offset = 0
    UI.Refresh()
  end)
  p.viewBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -44)
  p.viewBtn:Hide()

  p.modes = {}
  for i, m in ipairs(P.MODES) do
    local b = Btn(p, 60, P.MODE_SHORT[m] or P.MODE_KO[m], function(self)
      Safe("방법 바꾸기", P.SetMode, p.key, self.mode)
      p.offset = 0
      UI.Refresh()
    end)
    b.mode = m
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + (i - 1) * 62, -44) -- (0.25.0) 방법 4개 + 오른쪽 탭 3개가 겹치지 않게
    p.modes[i] = b
  end
  p.tabs = {}
  for i, t in ipairs({ { "steps", "단계" }, { "mats", "재료" }, { "trip", "동선" } }) do -- 8단계: [동선]
    local b = Btn(p, 44, t[2], function(self)
      p.tab, p.offset = self.tab, 0
      -- [단계]는 계획 탭, [재료]·[동선]은 수급 탭
      local want = self.tab == "steps" and "plan" or "supply"
      if UI.Current() ~= want then Safe("탭 바꾸기", UI.Open, want, p.key) else UI.Refresh() end
    end)
    b.tab = t[1]
    b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12 - (3 - i) * 46, -44)
    p.tabs[i] = b
  end

  p.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, p) -- 6단계: 재료 줄을 누르면 획득처 화면
    r:SetHeight(ROW_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    if S then S.Solid(hl, { 1, 1, 1 }, 0.05) end
    r:SetScript("OnClick", function(self)
      if self.itemID then Safe("획득처 보기", UI.Open, "source", { key = p.key, id = self.itemID })
      elseif self.stop and ns.Go then Safe("길 안내", ns.Go.To, self.stop) end -- 7단계 상급자 · 8단계 동선 한 곳
    end)
    r:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -68 - (i - 1) * (ROW_H + 1))
    r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -68 - (i - 1) * (ROW_H + 1))
    r.name = UI.NewText(r, true, 12)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -130, 0)
    r.right = UI.NewText(r, false, 11, S and S.INK.label)
    r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
    r.right:SetJustifyH("RIGHT")
    r.sub = UI.NewText(r, false, 10, S and S.INK.label)
    r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -15)
    r.sub:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -15)
    if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
    r:Hide()
    p.rows[i] = r
  end

  p.empty = UI.NewText(p, false, 12, S and S.INK.off)
  p.empty:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -72)
  p.empty:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -72)

  p.warn = UI.NewText(p, false, 10, ns.DIFF and ns.DIFF[0]) -- 주의 글은 주황
  p.warn:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 26)
  p.warn:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 26)
  -- (0.19.2) 길면 두 줄로 넘쳐 위쪽 플래너 줄(대체·전체 재료)과 겹쳤음 → 한 줄로 자르고("…") 전체는 마우스를 올리면 툴팁
  if p.warn.SetWordWrap then p.warn:SetWordWrap(false) end
  if p.warn.SetMaxLines then p.warn:SetMaxLines(1) end
  p.warnHit = CreateFrame("Frame", nil, p)
  p.warnHit:SetPoint("TOPLEFT", p.warn, "TOPLEFT", 0, 2)
  p.warnHit:SetPoint("BOTTOMRIGHT", p.warn, "BOTTOMRIGHT", 0, -2)
  if p.warnHit.EnableMouse then p.warnHit:EnableMouse(true) end
  p.warnHit:SetScript("OnEnter", function(self)
    if type(p.warnList) ~= "table" or #p.warnList == 0 or not GameTooltip then return end
    pcall(function()
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("주의", 1, 0.6, 0.2)
      for _, t in ipairs(p.warnList) do GameTooltip:AddLine(t, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
  end)
  p.warnHit:SetScript("OnLeave", function() if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end end)

  p.foot = UI.NewText(p, false, 10, S and S.INK.label)
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)
  p.foot:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
  if p.foot.SetWordWrap then p.foot:SetWordWrap(false) end
  if p.foot.SetMaxLines then p.foot:SetMaxLines(1) end
  -- 8단계: [동선] 탭의 [순서대로 안내]
  p.go = Btn(p, 96, "순서대로 안내", function() if ns.Trip then Safe("동선 안내", ns.Trip.Start, p.key) end end)
  p.go:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 6)
  p.go:Hide()

  if ns.PlannerBuild then ns.PlannerBuild(p) end

  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    if self.planner and self.planner:IsShown() then
      self.stepIdx = math.max(1, (self.stepIdx or 1) - (delta > 0 and 1 or -1))
      Safe("단계 넘기기", UI.Refresh)
      return
    end
    self.offset = math.max(0, (self.offset or 0) - (delta > 0 and 1 or -1) * (ROWS - 1))
    Safe("계획 넘기기", UI.Refresh)
  end)
  p:Hide()
  return p
end

local function MatsText(mats, times)
  local db = ns.db
  local parts = {}
  for _, m in ipairs(mats or {}) do
    local name = (db and db.items[m.id]) or m.name or ("아이템 #" .. tostring(m.id))
    parts[#parts + 1] = string.format("%s ×%d", name, m.n * times)
  end
  if #parts == 0 then return "재료 없음" end
  return table.concat(parts, ", ")
end

local function Highlight(list, field, value)
  local S = UI.Skin()
  if not S then return end
  for _, b in ipairs(list) do
    local fs = b.GetFontString and b:GetFontString()
    if fs then UI.Color(fs, b[field] == value and S.INK.title or S.INK.off) end
  end
end

local function Refresh(p, key)
  local S = UI.Skin()
  if p.key ~= key then p.key, p.offset, p.msg = key, 0, nil end
  -- (고도화 5단계) 계획 탭 = [단계]만, 수급 탭 = [재료]·[동선] + [체크]
  local supply = p.section == "supply"
  if supply and p.tab == "steps" then p.tab, p.offset = "mats", 0 end
  if not supply and p.tab ~= "steps" then p.tab, p.offset = "steps", 0 end
  for _, w in ipairs({ p.goalLabel, p.edit, p.set, p.clear }) do w:SetShown(not supply) end
  for _, b in ipairs(p.modes) do b:SetShown(not supply) end
  for _, b in ipairs(p.tabs) do b:SetShown(supply and b.tab ~= "steps") end
  p.supplyInfo:SetShown(supply)
  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and prof.rank or "?"
  local max = type(prof) == "table" and prof.max or "?"
  local g = P.GetGoal(key)
  local pr = P.Progress(key)
  local head = string.format("%s %s / %s", ProfName(key), tostring(rank), tostring(max))
  if pr then head = head .. string.format(" · 목표 %d · 남은 %d · %d%%", pr.target, pr.left, pr.pct) end
  p.head:SetText(head)
  if p.edit.HasFocus == nil or not p.edit:HasFocus() then p.edit:SetText(g and tostring(g.target) or "") end
  Highlight(p.modes, "mode", g and g.mode or "crafts")
  Highlight(p.tabs, "tab", p.tab)
  if ns.Check and g then
    local _, cd, ct = ns.Check.List(key)
    p.check:SetText(string.format("체크 %d/%d", cd or 0, ct or 0))
  else
    p.check:SetText("체크")
  end
  p.check:SetShown(supply and g ~= nil)
  if supply then
    p.supplyInfo:SetText(g and string.format("목표 %d · %s · 목표와 방법은 [계획] 탭에서 바꿉니다", g.target, P.MODE_KO[g.mode] or "")
      or "목표가 없습니다. [계획] 탭에서 목표 숙련도를 정해 주세요.")
  end

  local plan, why
  -- (레벨링 플래너) 같은 목표·숙련도·자료면 보관한 계획을 씀(Planner.lua)
  if g then
    if ns.Planner then plan, why = ns.Planner.Plan(key) else plan, why = P.Build(key, g.target, g.mode) end
  end
  local items = {}
  local empty, cmp, trip
  if p.msg then
    empty = p.msg
  elseif not g then
    empty = "목표 숙련도를 넣고 [정하기]를 눌러 주세요. 배운 레시피와 안 배운 레시피로 추천 순서를 계산합니다."
  elseif not plan then
    empty = why
  elseif plan.done or (pr and pr.done) then
    empty = "목표 달성! 새 목표를 넣어 주세요."
  elseif p.tab == "mats" then
    -- 4단계: 가방·은행과 비교(부족 먼저), 그 아래 계획에 안 쓰이는 이 전문기술 재료
    cmp = ns.Stock and ns.Stock.Compare(plan)
    if cmp then
      for _, r in ipairs(cmp.rows) do items[#items + 1] = r end
      for _, r in ipairs(cmp.unused) do items[#items + 1] = r end
    else
      items = plan.mats
    end
    if #items == 0 then empty = "필요한 재료가 없습니다." end
  elseif p.tab == "trip" then
    -- 8단계: 부족 재료·먼저 배울 레시피를 들를 곳으로 묶고 지금 위치 기준 순서로
    local why2
    if ns.Trip then trip, why2 = ns.Trip.Build(key) end
    if trip then items = trip.stops else empty = why2 or "동선을 만들 수 없습니다." end
    if trip and #items == 0 then
      empty = #trip.unknown > 0 and "부족한 재료의 좌표가 확인된 획득처가 없습니다(아래 위치 미확인)." or "들를 곳이 없습니다(부족한 재료 없음)."
    end
  else
    items = plan.steps
    if #items == 0 then empty = "쓸 수 있는 레시피가 없습니다." end
  end

  local maxOff = math.max(0, #items - ROWS)
  if p.offset > maxOff then p.offset = maxOff end
  for i = 1, ROWS do
    local r, e = p.rows[i], items[p.offset + i]
    r.itemID = (e and p.tab == "mats") and e.id or nil
    r.stop = nil
    if e and p.tab == "steps" and not e.learned and e.learnKnown and ns.Trainer and ns.Go then
      local t = ns.Trainer.ForRecipe(e.id)[1]
      r.stop = t and ns.Go.StopForTrainer(t.trainer) or nil
    end
    if e and p.tab == "trip" then
      -- 8단계: 들를 곳 한 줄. 누르면 그곳만 안내
      r.stop = ns.Go and { map = e.map, x = e.x, y = e.y, npc = e.npc, title = e.title, place = e.place } or nil
      r.name:SetText(string.format("%d. %s", p.offset + i, e.name or "목적지"))
      local col = e.travel == "continent" and { 1.00, 0.82, 0.00 } or (S and S.INK.text)
      if col then UI.Color(r.name, col) end
      r.right:SetText(e.place or "")
      local what = {}
      for _, m in ipairs(e.mats) do what[#what + 1] = string.format("%s %d개", m.name, m.short) end
      for _, n in ipairs(e.learn) do what[#what + 1] = (e.kinds and e.kinds.trainer and "배우기 " or "구하기 ") .. n end
      local sub = table.concat(what, " · ")
      if e.ext then sub = sub .. " · 외부 자료(미검증)" end
      if e.travel == "continent" then sub = "대륙 이동 필요 · " .. sub end
      r.sub:SetText(sub)
      r:Show()
    elseif e and p.tab == "mats" then
      r.name:SetText(e.name or ("아이템 #" .. tostring(e.id)))
      local alts = (e.alts or 0) > 0 and (" · 다른 캐릭터 " .. e.alts) or ""
      if e.status then
        -- (고도화 6단계) 은행 수는 은행 창을 열 때의 기록: 연 적 없으면 "?", 한 시간이 지났으면 "(기록)"
        local bank = tostring(e.bank or 0)
        if not (cmp and cmp.bankSeenAt) then bank = "?"
        elseif time() - cmp.bankSeenAt > P.BANK_OLD then bank = bank .. "(기록)" end
        r.right:SetText(string.format("가방 %d · 은행 %s", e.bags or 0, bank))
        if e.status == "short" then
          local best = ns.Sources and ns.Sources.Best(e.id) or "획득처 미확인"
          -- (고도화 6단계) 다른 캐릭터에 있으면 끝에 붙임(좌표가 잘리지 않게 획득처 뒤)
          local alt = ""
          if (e.alts or 0) > 0 then
            alt = e.alts >= e.short and string.format(" · 다른 캐릭터 %d(옮기면 충분)", e.alts)
              or string.format(" · 다른 캐릭터 %d(옮겨도 %d 부족)", e.alts, e.short - e.alts)
          end
          -- (0.20.0) Auctionator가 있으면 부족분 값을 수 바로 뒤에
          local cost = ns.Price and ns.Price.ShortText(e.id, e.short)
          r.sub:SetText(string.format("부족 %d개%s · %s%s", e.short, cost and (" " .. cost) or "", best, alt))
          if ns.DIFF then UI.Color(r.name, ns.DIFF[0]) end
        elseif e.status == "enough" then
          r.sub:SetText(string.format("충분 · 필요 %d%s", e.need, alts))
          if ns.DIFF then UI.Color(r.name, ns.DIFF[2]) end
        else
          r.sub:SetText("계획에 안 쓰임 · 이 전문기술 재료" .. alts)
          if S then UI.Color(r.name, S.INK.off) end
        end
      else
        if S then UI.Color(r.name, S.INK.text) end
        r.right:SetText(string.format("필요 %d · 가진 것 %d", e.n, e.have or 0))
        r.sub:SetText("")
      end
      r:Show()
    elseif e then
      r.name:SetText(e.learned and e.name or (e.name .. " (안 배움)"))
      if ns.DIFF and ns.DIFF[e.color] then UI.Color(r.name, ns.DIFF[e.color]) end
      r.right:SetText(string.format("%d→%d · %s", e.from, e.to, P.CraftsText(e.craftsLo, e.crafts, e.craftsHi)))
      if e.learned then
        r.sub:SetText(MatsText(e.mats, e.crafts))
      else
        local TR = ns.Trainer
        if e.learnKnown and TR then
          -- 5단계: 본 상급자 기록(배우는 숙련도·비용·위치 확인됨)
          r.sub:SetText((r.stop and "먼저 배우기(클릭: 길 안내) · " or "먼저 배우기 · ") .. TR.SourceText(e.id, key))
        else
          local src = TR and (" · " .. TR.SourceText(e.id, key)) or ""
          r.sub:SetText(string.format("먼저 배워야 함 · %s%s · %s", P.LearnText(e), src, MatsText(e.mats, e.crafts)))
        end
      end
      r:Show()
    else
      r:Hide()
    end
  end
  p.empty:SetText(empty or "")
  p.empty:SetShown(empty ~= nil)

  local warn = {}
  if trip then
    if #trip.stops > 0 then
      warn[#warn + 1] = string.format("%d곳", #trip.stops) .. ((trip.cost and trip.cost < 1000000)
        and string.format(" · 직선 약 %d야드", math.floor(trip.cost + 0.5)) or "")
    end
    if #trip.unknown > 0 then
      local names = {}
      for _, m in ipairs(trip.unknown) do names[#names + 1] = m.name end
      warn[#warn + 1] = "위치 미확인 재료: " .. table.concat(names, ", ")
    end
    if trip.unknownLearn and #trip.unknownLearn > 0 then
      local names = {}
      for _, l in ipairs(trip.unknownLearn) do names[#names + 1] = l.name end
      warn[#warn + 1] = "획득처 미확인 레시피: " .. table.concat(names, ", ")
    end
  elseif cmp then
    warn[#warn + 1] = string.format("부족 %d · 충분 %d", cmp.shortN, cmp.enoughN)
    local costText = ns.Price and ns.Price.CostText(cmp.rows)   -- (0.20.0) Auctionator 가격
    if costText then warn[#warn + 1] = costText end
    warn[#warn + 1] = cmp.bankSeenAt and ("은행 확인 " .. ns.Ago(cmp.bankSeenAt))
      or "은행 기록 없음(은행을 한 번 열어 주세요)"
  elseif plan and not plan.done then
    if plan.needTrainer then
      local nr = plan.nextRank
      if nr and ns.Trainer then
        warn[#warn + 1] = string.format("최대 숙련도 %s · 먼저 %s(숙련도 %d · %s) · %s", tostring(plan.max), nr.name, nr.skill,
          ns.Trainer.Money(nr.cost), ns.Trainer.Where(nr.trainer))
      else
        -- (레벨링 플래너) 단계 표: 다음 단계 이름·최대 숙련도. 진급 조건은 상급자 창을 열기 전에는 미확인
        local tier = ns.Planner and ns.Planner.TierAfter(plan.max)
        warn[#warn + 1] = "최대 숙련도 " .. tostring(plan.max) .. " · 상급자에게 다음 단계를 먼저 배워야 합니다"
          .. (tier and string.format("(%s, 최대 %d · 조건 미확인)", tier.name, tier.cap) or "")
      end
    end
    if #plan.learnFirst > 0 then warn[#warn + 1] = "안 배운 레시피 " .. #plan.learnFirst .. "개를 먼저 배워야 합니다" end
    for _, gp in ipairs(plan.gaps) do warn[#warn + 1] = string.format("%d~%d: 쓸 레시피 없음", gp.from, gp.to) end
  end
  p.warn:SetText(table.concat(warn, " · "))
  p.warnList = warn
  p.go:SetShown(trip ~= nil and #items > 0)
  if trip then
    p.foot:SetText(#items > 0 and "줄을 누르면 그곳만 안내 · 휠로 넘깁니다" or "")
  elseif plan and not plan.done and #items > 0 then
    p.foot:SetText(string.format("총 %s · %d-%d / %d · 범위는 예상값(노랑·초록 경계 추정) · 휠로 넘김",
      P.CraftsText(plan.craftsLo, plan.crafts, plan.craftsHi), p.offset + 1, math.min(#items, p.offset + ROWS), #items))
  else
    p.foot:SetText("")
  end
  -- (레벨링 플래너) 계획 탭 아래쪽
  if ns.PlannerRefresh then ns.PlannerRefresh(p, key, plan, empty) end
end

UI.views.plan = { Build = Build, Refresh = function(p, key) p.section = "plan" Refresh(p, key) end }
-- (고도화 5단계) 수급 탭: 계획 화면 패널을 같이 씀
UI.views.supply = {
  Build = function(f)
    local v = UI.views.plan
    v.panel = v.panel or Build(f)
    return v.panel
  end,
  Refresh = function(p, key) p.section = "supply" Refresh(p, key) end,
}
