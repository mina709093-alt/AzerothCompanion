-- 특성 읽기 (화면 코드 없음)
--   2026-12-10 진단: 이 클라이언트는 옛 특성 API가 없고 C_ClassTalents·C_Traits로 읽힙니다.
--   트리 하나 안에 클래식처럼 줄기 3개가 가로(posX)로 놓여 있고, 줄은 posY 600 간격입니다.
--   읽기만 합니다. 특성을 바꾸는 함수(PurchaseRank 등)는 부르지 않습니다.
-- ns.Talent.Read() → 결과 표 또는 nil, 이유
--   { class, config, tree, remaining, total, spent,
--     branches = { [1..3] = { name, spent, nodes = { 노드 ... } } },
--     nodes = { [노드 번호] = 노드 }, list = { 노드 ... } (줄기 → 줄 → 칸 순) }
--   노드 = { id, branch, row, col, name, spell, cur, max, avail, can, next = { 노드 번호 ... } }
local ADDON, ns = ...
if not ns.AC then return end

local TL = {}
ns.Talent = TL

TL.ROW_STEP = 600 -- 줄 간격(posY)

-- 줄기 이름: 왼쪽부터 직업 표준 순서. 전사·주술사는 2026-12-10 진단 노드 이름으로 확인.
TL.BRANCH = {
  WARRIOR = { "무기", "분노", "방어" },
  PALADIN = { "신성", "보호", "징벌" },
  HUNTER = { "야수", "사격", "생존" },
  ROGUE = { "암살", "전투", "잠행" },
  PRIEST = { "수양", "신성", "암흑" },
  SHAMAN = { "정기", "고양", "복원" },
  MAGE = { "비전", "화염", "냉기" },
  WARLOCK = { "고통", "악마", "파괴" },
  DRUID = { "조화", "야성", "회복" },
}
TL.CHECKED = { WARRIOR = true, SHAMAN = true } -- 줄기 순서를 게임에서 확인한 직업

local Num, Str = ns.Num, ns.Str

local function Field(t, k)
  if type(t) ~= "table" or ns.IsSecret(t) then return nil end
  return t[k]
end
local function Tbl(v) return type(v) == "table" and not ns.IsSecret(v) end

local function P(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a = pcall(fn, ...)
  if ok then return a end
  return nil
end

function TL.ClassToken()
  if not UnitClass then return nil end
  local ok, _, token = pcall(UnitClass, "player")
  if ok then return Str(token) end
  return nil
end

-- 노드 이름과 주문 번호
local function NodeName(CT, cfg, ni)
  local entry = Field(Field(ni, "activeEntry"), "entryID")
  if entry == nil then entry = Field(Field(ni, "entryIDs"), 1) end
  entry = Num(entry)
  if not entry then return nil, nil end
  local def = Num(Field(P(CT.GetEntryInfo, cfg, entry), "definitionID"))
  if not def then return nil, nil end
  local di = P(CT.GetDefinitionInfo, def)
  local spell = Num(Field(di, "spellID"))
  local name = Str(Field(di, "overrideName"))
  if (not name or name == "") and spell then
    local CS = rawget(_G, "C_Spell")
    if type(CS) == "table" then
      name = Str(P(CS.GetSpellName, spell))
      if not name then name = Str(Field(P(CS.GetSpellInfo, spell), "name")) end
    end
  end
  return name, spell
end

-- 줄기 나누기: 가장 왼쪽·오른쪽 사이를 셋으로(KQuestGuide Gear.lua SpecIndex와 같은 방식)
local function Branch(x, minX, maxX)
  local third = (maxX - minX) / 3
  if third <= 0 then return 1 end
  if x >= minX + 2 * third then return 3 end
  if x >= minX + third then return 2 end
  return 1
end
TL.Branch = Branch

function TL.Read()
  local CC, CT = rawget(_G, "C_ClassTalents"), rawget(_G, "C_Traits")
  if type(CC) ~= "table" or type(CT) ~= "table" then return nil, "특성 정보를 읽을 수 없습니다(C_Traits 없음)" end
  local cfg = Num(P(CC.GetActiveConfigID))
  if not cfg then return nil, "특성 설정을 아직 읽을 수 없습니다" end
  local info = P(CT.GetConfigInfo, cfg)
  local trees = Field(info, "treeIDs")
  local tree = Tbl(trees) and Num(trees[1]) or nil
  if not tree then return nil, "특성 트리를 읽을 수 없습니다" end
  local ids = P(CT.GetTreeNodes, tree)
  if not Tbl(ids) then return nil, "특성 칸 목록을 읽을 수 없습니다" end

  local class = TL.ClassToken()
  local res = { class = class, config = cfg, tree = tree, nodes = {}, list = {}, branches = {} }
  local cur = Field(P(CT.GetTreeCurrencyInfo, cfg, tree, false), 1)
  res.remaining = Num(Field(cur, "quantity"))
  res.total = Num(Field(cur, "maxQuantity"))

  -- 1) 노드 읽기
  local raw, minX, maxX, minY = {}, nil, nil, nil
  for i = 1, #ids do
    local id = Num(ids[i])
    local ni = id and P(CT.GetNodeInfo, cfg, id)
    local x, y = Num(Field(ni, "posX")), Num(Field(ni, "posY"))
    if id and x and y and Field(ni, "isVisible") ~= false then
      local n = {
        id = id, x = x, y = y,
        cur = Num(Field(ni, "currentRank")) or 0, max = Num(Field(ni, "maxRanks")) or 0,
        avail = Field(ni, "isAvailable") == true, can = Field(ni, "canPurchaseRank") == true,
        next = {},
      }
      n.name, n.spell = NodeName(CT, cfg, ni)
      local edges = Field(ni, "visibleEdges")
      if Tbl(edges) then
        for e = 1, #edges do
          local t = Num(Field(edges[e], "targetNode"))
          if t then n.next[#n.next + 1] = t end
        end
      end
      raw[#raw + 1] = n
      if not minX or x < minX then minX = x end
      if not maxX or x > maxX then maxX = x end
      if not minY or y < minY then minY = y end
    end
  end
  if #raw == 0 then return nil, "특성 칸을 읽을 수 없습니다" end

  -- 2) 줄기·줄·칸
  local names = TL.BRANCH[class or ""]
  for b = 1, 3 do
    res.branches[b] = { name = names and names[b] or (b .. "번 줄기"), spent = 0, nodes = {}, minX = nil }
  end
  for _, n in ipairs(raw) do
    n.branch = Branch(n.x, minX, maxX)
    n.row = math.floor((n.y - minY) / TL.ROW_STEP + 0.5) + 1
    local B = res.branches[n.branch]
    if not B.minX or n.x < B.minX then B.minX = n.x end
  end
  local spent = 0
  for _, n in ipairs(raw) do
    local B = res.branches[n.branch]
    n.col = math.floor((n.x - B.minX) / TL.ROW_STEP + 0.5) + 1
    B.spent = B.spent + n.cur
    spent = spent + n.cur
    B.nodes[#B.nodes + 1] = n
    res.nodes[n.id] = n
  end
  table.sort(raw, function(a, b)
    if a.branch ~= b.branch then return a.branch < b.branch end
    if a.row ~= b.row then return a.row < b.row end
    if a.col ~= b.col then return a.col < b.col end
    return a.id < b.id
  end)
  res.list = raw
  -- 찍은 점수: 게임이 주는 값(spent) 먼저, 없으면 읽은 칸의 합(안 보이는 칸이 빠져도 줄지 않게)
  res.spent = Num(Field(cur, "spent")) or spent
  for b = 1, 3 do res.branches[b].minX = nil end
  return res
end

-- 노드 한 줄 글: "이름 2/5"
function TL.Label(n)
  return ("%s %d/%d"):format(n.name or ("칸 " .. tostring(n.id)), n.cur or 0, n.max or 0)
end
