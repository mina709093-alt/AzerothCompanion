-- 숙련도 레벨링 플래너 화면 (레벨링 플래너 1차, 0.16.0)
--   [계획] 탭 패널(UI/Plan.lua) 아래쪽에 붙는 카드 화면입니다. 위쪽(목표 입력·방법 버튼)은 계획 화면 것을 그대로 씁니다.
--   현재 → 목표(크게)와 진행 막대 / 단계 한 장(< > 또는 휠로 넘김): 레시피·횟수·완료 뒤 숙련도·1회 재료(필요·가방·은행)·
--   지금 가능 횟수(은행 포함 / 가방만)·부족 / 대체 루트 한 줄(이유) / 전체 재료 한 줄([수급]으로).
--   [목록]을 누르면 예전 단계 목록(p.rows)이 그대로 보입니다. 숫자는 모두 예상값입니다(Plan.lua 머리말).
local _, ns = ...
if not ns.AC or not ns.UI or not ns.Plan then return end
local UI, Safe, P = ns.UI, ns.Safe, ns.Plan

local RED = { 1, 0.30, 0.30 }
local MAT_H = 13

local function Btn(p, w, text, fn)
  local S = UI.Skin()
  local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  b:SetSize(w, 16)
  b:SetText(text)
  if S then S.FlatButton(b) end
  b:SetScript("OnClick", fn)
  return b
end

local function LineBtn(p, y, h)
  local S = UI.Skin()
  local r = CreateFrame("Button", nil, p)
  r:SetHeight(h)
  r:SetPoint("TOPLEFT", p, "TOPLEFT", 12, y)
  r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, y)
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(r)
  if S then S.Solid(hl, { 1, 1, 1 }, 0.05) end
  return r
end

function ns.PlannerBuild(p)
  local S = UI.Skin()
  local pl = CreateFrame("Frame", nil, p)
  pl:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -66)
  pl:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -66)
  pl:SetHeight(194)
  p.planner = pl

  -- 현재 → 목표 (크게), 오른쪽에 전체 횟수·진행률
  pl.big = UI.NewText(pl, true, 16, S and S.INK.title)
  pl.big:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -2)
  pl.total = UI.NewText(pl, false, 11, S and S.INK.label)
  pl.total:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -6)
  pl.total:SetJustifyH("RIGHT")
  pl.bar = {}
  pl.bar.track = pl:CreateTexture(nil, "ARTWORK")
  pl.bar.track:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -24)
  pl.bar.track:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -24)
  pl.bar.track:SetHeight(5)
  pl.bar.fill = pl:CreateTexture(nil, "OVERLAY")
  pl.bar.fill:SetPoint("TOPLEFT", pl.bar.track, "TOPLEFT", 0, 0)
  pl.bar.fill:SetHeight(5)
  if S then
    S.Solid(pl.bar.track, { 1, 1, 1 }, 0.08)
    S.Grad(pl.bar.fill, S.GRAD[1], S.GRAD[3], 1)
  end

  -- 단계 한 장: [<] 이름(누르면 레시피 상세) 구간·횟수 [>]
  pl.prev = Btn(pl, 22, "<", function()
    p.stepIdx = math.max(1, (p.stepIdx or 1) - 1)
    Safe("단계 넘기기", UI.Refresh)
  end)
  pl.prev:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -34)
  pl.next = Btn(pl, 22, ">", function()
    p.stepIdx = (p.stepIdx or 1) + 1
    Safe("단계 넘기기", UI.Refresh)
  end)
  pl.next:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -34)
  pl.step = CreateFrame("Button", nil, pl)
  pl.step:SetHeight(16)
  pl.step:SetPoint("TOPLEFT", pl.prev, "TOPRIGHT", 4, 0)
  pl.step:SetPoint("TOPRIGHT", pl.next, "TOPLEFT", -4, 0)
  pl.step:SetScript("OnClick", function(self)
    if self.id then Safe("레시피 보기", UI.Open, "recipe", { key = p.key, id = self.id }) end
  end)
  pl.stepName = UI.NewText(pl.step, true, 12)
  pl.stepName:SetPoint("LEFT", pl.step, "LEFT", 0, 0)
  pl.stepName:SetPoint("RIGHT", pl.step, "RIGHT", -112, 0)
  if pl.stepName.SetWordWrap then pl.stepName:SetWordWrap(false) end
  pl.stepRight = UI.NewText(pl.step, false, 11, S and S.INK.label)
  pl.stepRight:SetPoint("RIGHT", pl.step, "RIGHT", 0, 0)
  pl.stepRight:SetJustifyH("RIGHT")
  pl.stepSub = UI.NewText(pl, false, 10, S and S.INK.label)
  pl.stepSub:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -54)
  pl.stepSub:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -54)
  if pl.stepSub.SetWordWrap then pl.stepSub:SetWordWrap(false) end

  -- 재료 표
  pl.matHead = UI.NewText(pl, false, 10, S and S.INK.off)
  pl.matHead:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -68)
  pl.matHead:SetText("재료")
  pl.matHeadR = UI.NewText(pl, false, 10, S and S.INK.off)
  pl.matHeadR:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -68)
  pl.matHeadR:SetJustifyH("RIGHT")
  pl.matHeadR:SetText("필요 · 가방 · 은행")
  pl.mats = {}
  for i = 1, (ns.Planner and ns.Planner.MAT_ROWS or 4) do
    local r = LineBtn(pl, -81 - (i - 1) * MAT_H, MAT_H)
    r:SetScript("OnClick", function(self)
      if self.itemID then Safe("획득처 보기", UI.Open, "source", { key = p.key, id = self.itemID }) end
    end)
    r.name = UI.NewText(r, false, 11)
    r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -120, 0)
    if r.name.SetWordWrap then r.name:SetWordWrap(false) end
    r.right = UI.NewText(r, false, 11)
    r.right:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.right:SetJustifyH("RIGHT")
    r:Hide()
    pl.mats[i] = r
  end
  pl.can = UI.NewText(pl, false, 11)
  pl.can:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -136)
  pl.can:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -136)
  pl.short = UI.NewText(pl, false, 10, RED)
  pl.short:SetPoint("TOPLEFT", pl, "TOPLEFT", 12, -150)
  pl.short:SetPoint("TOPRIGHT", pl, "TOPRIGHT", -12, -150)
  if pl.short.SetWordWrap then pl.short:SetWordWrap(false) end

  -- 대체 루트 한 줄 (누르면 그 레시피 상세)
  pl.alt = LineBtn(pl, -164, 14)
  pl.alt:SetScript("OnClick", function(self)
    if self.id then Safe("레시피 보기", UI.Open, "recipe", { key = p.key, id = self.id }) end
  end)
  pl.altText = UI.NewText(pl.alt, false, 11)
  pl.altText:SetPoint("LEFT", pl.alt, "LEFT", 0, 0)
  pl.altText:SetPoint("RIGHT", pl.alt, "RIGHT", 0, 0)
  if pl.altText.SetWordWrap then pl.altText:SetWordWrap(false) end

  -- 전체 재료 한 줄 (누르면 [수급] 재료)
  pl.all = LineBtn(pl, -179, 14)
  pl.all:SetScript("OnClick", function() Safe("수급 보기", UI.Open, "supply", p.key) end)
  pl.allText = UI.NewText(pl.all, false, 10, S and S.INK.label)
  pl.allText:SetPoint("LEFT", pl.all, "LEFT", 0, 0)
  pl.allText:SetPoint("RIGHT", pl.all, "RIGHT", 0, 0)
  if pl.allText.SetWordWrap then pl.allText:SetWordWrap(false) end

  pl:Hide()
end

local function Bank(v, bankSeen)
  if not bankSeen then return "?" end
  return tostring(v or 0)
end

-- p = 계획 패널, plan = 지금 목표 계획(없을 수 있음), empty = 목록 화면이 정한 안내 글(있으면 카드 대신 안내)
function ns.PlannerRefresh(p, key, plan, empty)
  local pl = p.planner
  if not pl then return end
  local S = UI.Skin()
  local PL = ns.Planner
  local onPlan = p.section ~= "supply"
  if p.view == nil then
    local u = ns.db and ns.db.ui
    p.view = (type(u) == "table" and u.planView == "list") and "list" or "planner"
  end
  local planner = onPlan and p.view ~= "list" and PL ~= nil
  -- 위쪽 버튼: 빠른 목표·보기 바꾸기는 계획 탭에서만
  local targets = (onPlan and PL) and PL.Targets(key) or {}
  for i, b in ipairs(p.quick or {}) do
    local t = targets[i]
    b.value = t and t.value or nil
    if t then b:SetText(t.label) end
    b:SetShown(onPlan and t ~= nil)
  end
  if p.viewBtn then
    p.viewBtn:SetShown(onPlan and PL ~= nil)
    p.viewBtn:SetText(p.view == "list" and "플래너" or "목록")
  end

  local show = planner and not empty and type(plan) == "table" and not plan.done and #(plan.steps or {}) > 0
  pl:SetShown(show)
  if not planner then return end
  -- 플래너 보기에서는 목록 줄을 숨김(글은 목록 보기를 위해 그대로 채워 둠)
  for _, r in ipairs(p.rows) do r:Hide() end
  if not show then return end

  local prof = ns.Char().profs[key]
  local rank = type(prof) == "table" and prof.rank or plan.from
  local pr = P.Progress(key)
  pl.big:SetText(string.format("현재 %d  →  목표 %d", rank or 0, plan.to))
  pl.total:SetText(string.format("%s · %d%%", P.CraftsText(plan.craftsLo, plan.crafts, plan.craftsHi), pr and pr.pct or 0))
  local start = pr and pr.start or plan.from
  UI.SetBar(pl.bar, (rank or 0) - start, plan.to - start, UI.W - 24)

  local views, bankSeen = PL.Steps(plan)
  local n = #views
  local idx = math.min(math.max(1, p.stepIdx or 1), n)
  p.stepIdx = idx
  local v = views[idx]
  local st = v.step
  pl.prev:SetEnabled(idx > 1)
  pl.next:SetEnabled(idx < n)
  pl.step.id = st.id
  pl.stepName:SetText(string.format("%d단계 · %s%s", idx, st.name or "?", st.learned and "" or " (안 배움)"))
  if ns.DIFF and ns.DIFF[st.color] then UI.Color(pl.stepName, ns.DIFF[st.color]) end
  pl.stepRight:SetText(string.format("%d→%d · %s", st.from, st.to, P.CraftsText(st.craftsLo, st.crafts, st.craftsHi)))
  local sub
  if st.learned then
    sub = string.format("%s배움 · 완료 뒤 숙련도 %d · 처음 색 %s", idx == 1 and "지금 할 단계 · " or "", v.after,
      (ns.DIFF_KO and ns.DIFF_KO[st.color]) or "?")
  elseif st.learnKnown and ns.Trainer then
    sub = "먼저 배우기 · " .. ns.Trainer.SourceText(st.id, key, true)
  else
    local k = ns.Know and ns.Know.Text(st.id, false, true)
    sub = string.format("먼저 배워야 함 · 배우는 숙련도 약 %d 추정%s", st.learnAt or 1, k and (" · " .. k) or "")
  end
  pl.stepSub:SetText(sub)

  -- 재료 표
  local rows = pl.mats
  for i, r in ipairs(rows) do
    local m = v.mats[i]
    r.itemID = m and m.id or nil
    if m then
      r.name:SetText(string.format("%s ×%d", m.name, m.n))
      UI.Color(r.name, m.short > 0 and RED or (S and S.INK.text))
      r.right:SetText(string.format("%d · %d · %s", m.need, m.bags, Bank(m.bank, bankSeen)))
      r:Show()
    else
      r:Hide()
    end
  end
  local more = #v.mats - #rows
  local before = idx > 1 and "앞 단계 뒤 남는 재료로" or "지금 재료로"
  local can
  if bankSeen then
    can = string.format("%s 가능 %d회(은행 포함) · 가방만 %d회 / 필요 %d회", before, v.canAll, v.canBags, v.need)
  else
    can = string.format("%s 가능 %d회(가방, 은행 미확인) / 필요 %d회", before, v.canBags, v.need)
  end
  if #v.mats == 0 then can = "재료 없는 레시피" end
  if more > 0 then can = can .. string.format(" · 재료 외 %d종", more) end
  pl.can:SetText(can)
  UI.Color(pl.can, (v.canAll >= v.need and #v.mats > 0) and (S and S.INK.good) or (S and S.INK.text))
  if #v.short > 0 then
    local parts = {}
    for _, m in ipairs(v.short) do parts[#parts + 1] = string.format("%s %d개 부족", m.name, m.short) end
    pl.short:SetText(table.concat(parts, " · "))
    UI.Color(pl.short, RED)
  else
    pl.short:SetText(#v.mats > 0 and "이 단계 재료 충분" or "")
    UI.Color(pl.short, S and S.INK.good)
  end

  -- 대체 루트
  local alts = PL.Alts(key, plan, idx)
  local a = alts[1]
  pl.alt.id = a and a.id or nil
  if a then
    local reach = a.to < st.to and string.format(" · %d까지", a.to) or ""
    pl.altText:SetText(string.format("대체: %s · 약 %d회%s [%s]%s", a.name or "?", a.crafts, reach, table.concat(a.tags, "] ["),
      #alts > 1 and (" · 외 " .. (#alts - 1)) or ""))
    UI.Color(pl.altText, S and S.INK.text)
  else
    pl.altText:SetText("대체: 이 구간에 더 나은 레시피 없음")
    UI.Color(pl.altText, S and S.INK.off)
  end

  -- 전체 재료
  local cmp = ns.Stock and ns.Stock.Compare(plan)
  if cmp and #cmp.rows > 0 then
    local first = cmp.rows[1]
    if cmp.shortN > 0 then
      -- (0.20.0) Auctionator 가격을 알면 예상 비용을 붙임("부족분 예상 …"에서 앞말은 뺌)
      local c = ns.Price and ns.Price.Cost(cmp.rows)
      local cost = (c and c.known > 0) and (" · 예상 " .. ns.Price.Money(c.total) .. (c.unknown > 0 and "+" or "")) or ""
      pl.allText:SetText(string.format("전체 재료: 부족 %d종(%s %d개%s)%s · 충분 %d종 · 눌러서 [수급]", cmp.shortN, first.name or "?",
        first.short, cmp.shortN > 1 and " 외" or "", cost, cmp.enoughN))
      UI.Color(pl.allText, RED)
    else
      pl.allText:SetText(string.format("전체 재료: 모두 충분(%d종) · 눌러서 [수급]", cmp.enoughN))
      UI.Color(pl.allText, S and S.INK.good)
    end
  else
    pl.allText:SetText("전체 재료: 필요한 재료 없음")
    UI.Color(pl.allText, S and S.INK.label)
  end

  p.foot:SetText(string.format("총 %s · 단계 %d/%d · < > 또는 휠로 넘김 · 범위는 예상값",
    P.CraftsText(plan.craftsLo, plan.crafts, plan.craftsHi), idx, n))
end
