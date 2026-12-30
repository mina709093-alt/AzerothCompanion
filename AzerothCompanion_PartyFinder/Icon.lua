-- 파티 찾기: 최소화 아이콘(숫자 배지·깜빡임·소리·툴팁)
--   왼쪽 클릭 = 창 열기, 오른쪽 클릭 = 감시 멈춤/시작, 끌기 = 옮기기(자리 저장)
local ADDON, ns = ...
local I = { SIZE = 46, SOUND_GAP = 10 }
ns.Icon = I
local ART = "Interface\\AddOns\\" .. ADDON .. "\\media\\PartyFinder"

function I.CountText(n) return n > 99 and "99+" or tostring(n) end

local function Place(b)
  local d = ns.db.icon
  b:ClearAllPoints()
  if type(d.x) == "number" and type(d.y) == "number" and type(d.p) == "string" then
    b:SetPoint(d.p, UIParent, d.rp or d.p, d.x, d.y)
  else
    b:SetPoint("RIGHT", UIParent, "RIGHT", -220, 60)
  end
end

local function Size(b)
  local k = tonumber(ns.db.icon.scale) or 1
  local w = math.floor(I.SIZE * k + 0.5)
  b:SetSize(w, w)
  b.art:SetSize(w * 0.7, w * 0.7)
  local s = ns.S()
  s.Font(b.num, true, math.max(10, math.floor(12 * k + 0.5)))
  b.badge:SetHeight(math.max(15, math.floor(18 * k + 0.5)))
end

local function Tip(b)
  local GT = rawget(_G, "GameTooltip")
  if not GT then return end
  local T = ns.S().T
  local all, alert = ns.Feed.Unread()
  GT:SetOwner(b, "ANCHOR_LEFT")
  GT:ClearLines()
  GT:AddLine("파티 찾기", 1, 1, 1)
  GT:AddLine(ns.Watch.StateText(), T.accentText[1], T.accentText[2], T.accentText[3])
  if ns.Watch.limited then GT:AddLine("게임이 채팅을 잠근 동안의 글은 읽을 수 없습니다.", 0.8, 0.8, 0.8, true) end
  local n = ns.Filter.Count()
  GT:AddLine(n > 0 and ("켠 조건 " .. n .. "개") or "조건 없음: 던전 모집 글을 모두 모음", 0.8, 0.8, 0.8)
  GT:AddLine(alert == all and ("안 읽은 글 " .. all .. "개") or string.format("안 읽은 글 %d개(알림 %d개)", all, alert), 0.8, 0.8, 0.8)
  local rp = ns.Feed.Replied()
  if rp then GT:AddLine("답장 옴: " .. rp.name, T.info[1], T.info[2], T.info[3]) end
  local p = ns.Feed.posts[1]
  if p then GT:AddLine("최근: " .. p.show, 0.8, 0.8, 0.8, true) end
  GT:AddLine("클릭: 창 열기 · 오른쪽 클릭: " .. (ns.db.watching and "감시 멈춤" or "감시 시작") .. " · 끌기: 옮기기", 0.55, 0.57, 0.6, true)
  GT:Show()
end

local function Build()
  local s = ns.S()
  local T = s.T
  local b = CreateFrame("Button", nil, UIParent)
  b:SetFrameStrata("HIGH")
  b:SetClampedToScreen(true)
  b:SetMovable(true)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints(b)
  s.Solid(b.bg, T.bg1, 0.95)
  b.edge = s.Edge(b, T.lineStrong, 1)
  b.art = b:CreateTexture(nil, "ARTWORK")
  b.art:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.art:SetTexture(ART)
  -- 깜빡임: 바깥 테두리만 은은하게 밝아졌다 어두워짐
  b.glow = CreateFrame("Frame", nil, b)
  b.glow:SetPoint("TOPLEFT", b, "TOPLEFT", -4, 4)
  b.glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
  b.glow.edge = s.Edge(b.glow, T.accent, 1, 4)
  b.glow:SetAlpha(0)
  local ag = b.glow:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(0.05)
  a:SetToAlpha(0.75)
  a:SetDuration(0.9)
  pcall(a.SetSmoothing, a, "IN_OUT")
  b.anim = ag
  -- 숫자 배지
  b.badge = CreateFrame("Frame", nil, b)
  b.badge:SetPoint("TOPRIGHT", b, "TOPRIGHT", 8, 8)
  b.badge.bg = b.badge:CreateTexture(nil, "BACKGROUND")
  b.badge.bg:SetAllPoints(b.badge)
  s.Solid(b.badge.bg, T.dangerDeep, 1)
  b.num = s.Text(b.badge, true, 12, T.accentInk)
  b.num:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
  b:SetScript("OnClick", function(_, btn)
    local GT = rawget(_G, "GameTooltip")
    if GT then GT:Hide() end
    if btn == "RightButton" then ns.SetWatching(not ns.db.watching) else ns.Open() end
  end)
  b:SetScript("OnDragStart", function(self) self:StartMoving() end)
  b:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    local d = ns.db.icon
    d.p, d.rp, d.x, d.y = p, rp, x, y
  end)
  b:SetScript("OnEnter", function(self) ns.Safe("아이콘 툴팁", Tip, self) end)
  b:SetScript("OnLeave", function()
    local GT = rawget(_G, "GameTooltip")
    if GT then GT:Hide() end
  end)
  I.frame = b
  Place(b)
  Size(b)
  return b
end

function I.Refresh()
  local b = I.frame
  if not (b and b:IsShown()) then return end
  local T = ns.S().T
  local _, n = ns.Feed.Unread()
  local al = ns.db.alert
  local run = ns.Watch.running
  b.badge:SetShown(n > 0 and al.count)
  if n > 0 then
    b.num:SetText(I.CountText(n))
    b.badge:SetWidth(math.max(tonumber(b.badge:GetHeight()) or 18, (tonumber(b.num:GetStringWidth()) or 8) + 8))
  end
  local rep = ns.Feed.Replied()
  b.edge:Color(rep and T.info or n > 0 and T.accent or (ns.Watch.limited and T.warning) or T.lineStrong, 1)
  ns.S().Solid(b.bg, n > 0 and T.accentTint or T.bg1, 0.95)
  b.art:SetAlpha(run and (ns.Watch.limited and 0.6 or 1) or 0.35)
  b.glow.edge:Color(rep and T.info or T.accent, 1)
  local blink = n > 0 and al.blink
  if blink and not I.blinking then b.anim:Play() elseif not blink and I.blinking then b.anim:Stop() b.glow:SetAlpha(0) end
  I.blinking = blink and true or false
end

function I.SetShown(on)
  if on and not I.frame then Build() end
  if not I.frame then return end
  I.frame:SetShown(on)
  if on then
    I.Refresh()
  elseif I.blinking then
    I.frame.anim:Stop()
    I.frame.glow:SetAlpha(0)
    I.blinking = false
  end
end

function I.SetScale(k)
  ns.db.icon.scale = k
  if I.frame then Size(I.frame) I.Refresh() end
end
function I.ResetPlace()
  local d = ns.db.icon
  d.p, d.rp, d.x, d.y = nil, nil, nil, nil
  if I.frame then Place(I.frame) end
end

-- 새 글 소리·작업 표시줄 깜빡임. 창을 보고 있을 때는 하지 않고, 여러 개가 몰려도 10초에 한 번만
local last
function I.Alert()
  local al = ns.db.alert
  if ns.db.view == "win" or not (al.sound or al.flash) then return false end
  local now = GetTime()
  if last and now - last < I.SOUND_GAP then return false end
  last = now
  if al.sound then
    local kit = rawget(_G, "SOUNDKIT")
    pcall(PlaySound, type(kit) == "table" and kit.TELL_MESSAGE or 3081, "Master")
  end
  if al.flash and rawget(_G, "FlashClientIcon") then pcall(FlashClientIcon) end
  return true
end
