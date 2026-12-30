-- 파티 찾기: 내 파티(모인 사람·역할·부족한 역할)
--   파티원·직업·역할은 게임이 알려 준 값만 씁니다. 역할이 비어 있으면 "역할 미정"이고, 사용자가 직접 정할 수 있습니다.
local _, ns = ...
local G = { ROLES = { { "tank", "탱커" }, { "heal", "힐러" }, { "dps", "딜러" } } }
ns.Group = G
local FROM = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }

function G.RoleName(k)
  for _, x in ipairs(G.ROLES) do if x[1] == k then return x[2] end end
end

local function Plain(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b = pcall(f, ...)
  if not ok or ns.IsSecret(a) or ns.IsSecret(b) then return nil end
  return a, b
end

local function Units()
  local out = {}
  if Plain(IsInRaid) then
    for i = 1, 40 do out[i] = "raid" .. i end
  else
    out[1] = "player"
    if Plain(IsInGroup) then for i = 1, 4 do out[#out + 1] = "party" .. i end end
  end
  return out
end

-- 모인 사람: { guid, name, cls, lv, role = tank·heal·dps 또는 nil, game = 게임이 알려 준 역할인지, me }
function G.Members()
  local out, myID = {}, Plain(UnitGUID, "player")
  for _, u in ipairs(Units()) do
    local guid = Plain(UnitExists, u) and Plain(UnitGUID, u)
    if type(guid) == "string" then
      local me = guid == myID
      local role = FROM[Plain(rawget(_G, "UnitGroupRolesAssigned"), u) or ""]
      local lv = tonumber((Plain(UnitLevel, u)))
      out[#out + 1] = { guid = guid, name = Plain(UnitName, u) or "?", cls = Plain(UnitClass, u), lv = lv and lv > 0 and lv or nil,
        role = role or (me and ns.db.role) or ns.db.roles[guid], game = role ~= nil, me = me }
    end
  end
  return out
end

function G.Has(guid)
  for _, m in ipairs(G.Members()) do if m.guid == guid then return true end end
  return false
end

-- 역할 정하기(게임이 역할을 알려 준 사람은 바꾸지 않음): 없음 → 탱커 → 힐러 → 딜러 → 없음
function G.Cycle(m)
  if m.game then return false end
  local nxt = { tank = "heal", heal = "dps" }
  local r
  if m.role == nil then r = "tank" else r = nxt[m.role] end
  if m.me then ns.db.role = r or false else ns.db.roles[m.guid] = r end
  ns.Changed()
  return true
end

-- 역할별 { want, have, miss }와 역할 미정 수
function G.State()
  local st, unknown, n = {}, 0, 0
  for _, x in ipairs(G.ROLES) do st[x[1]] = { want = tonumber(ns.db.want[x[1]]) or 0, have = 0 } end
  for _, m in ipairs(G.Members()) do
    n = n + 1
    if m.role then st[m.role].have = st[m.role].have + 1 else unknown = unknown + 1 end
  end
  for _, s in pairs(st) do s.miss = math.max(0, s.want - s.have) end
  return st, unknown, n
end

function G.MissText()
  local st, unknown = G.State()
  local out = {}
  for _, x in ipairs(G.ROLES) do if st[x[1]].miss > 0 then out[#out + 1] = x[2] .. " " .. st[x[1]].miss end end
  local s = #out > 0 and ("부족: " .. table.concat(out, ", ")) or "정한 역할이 모두 찼습니다"
  if unknown > 0 then s = s .. " · 역할 미정 " .. unknown .. "명" end
  return s
end

-- 파티를 구하는 글인데 그 사람이 하겠다는 역할이 내 파티에 이미 찼는지. 파티가 있고 분류가 확실할 때만 봅니다.
--   st = G.State()의 첫 값(목록을 그릴 때 한 번만 계산해서 넘김), n = 모인 사람 수
function G.Filled(p, st, n)
  if n < 2 or p.r.intent ~= "seek" or p.r.conf < ns.Parse.SURE or not p.r.roles then return false end
  local any = false
  for _, x in ipairs(G.ROLES) do
    local r = p.r.roles[x[1]]
    if r and not r.has then
      any = true
      if st[x[1]].miss > 0 then return false end
    end
  end
  return any
end
