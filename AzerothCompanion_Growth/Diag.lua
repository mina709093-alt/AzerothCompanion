-- 특성 API 진단 (/성장 진단)
--   이 클라이언트(Interface 16001)가 특성 정보를 어떤 모양으로 돌려주는지 읽어서 저장 자료에 남깁니다.
--   옛 방식(GetNumTalentTabs·GetTalentTabInfo·GetTalentInfo·UnitCharacterPoints)과
--   새 방식(C_ClassTalents·C_Traits·C_SpecializationInfo)을 모두 존재 검사 후 pcall로 부릅니다.
--   값은 바꾸지 않고 읽기만 합니다. 비밀값은 내용을 보지 않고 "<비밀값>"으로 적고 개수를 셉니다.
--   결과: AzerothCompanionGrowthDB.diagBy["이름-서버"] (캐릭터마다 마지막 1개), diagLast = 그 키
local ADDON, ns = ...
if not ns.AC then return end

local D = {}
ns.Diag = D

local MAX_TALENTS = 60   -- 옛 방식 탭 하나에서 읽을 특성 수 상한
local MAX_NODES = 400    -- 새 방식 트리 하나에서 읽을 노드 수 상한
local MAX_SAMPLE = 3     -- 모양을 통째로 남길 노드 수
local MAX_KEYS = 60      -- 표 하나에서 남길 칸 수
local MAX_ERRORS = 30

-- 값 적기 ----------------------------------------------------------------------

local function NewState()
  return { secret = 0, errors = {}, calls = 0 }
end

local function Err(st, where, e)
  if #st.errors < MAX_ERRORS then
    st.errors[#st.errors + 1] = tostring(where) .. ": " .. tostring(e)
  end
end

-- 저장할 수 있는 값으로 바꿈: 문자열·숫자·참거짓은 그대로, 비밀값은 표시, 나머지는 종류 이름
local function Val(v, st)
  if v == nil then return nil end
  if ns.IsSecret(v) then st.secret = st.secret + 1 return "<비밀값>" end
  local t = type(v)
  if t == "string" or t == "number" or t == "boolean" then return v end
  return "<" .. t .. ">"
end
D.Val = Val

-- 표를 depth 단계까지 그대로 옮김(칸 수 상한)
local function Dump(v, st, depth)
  if type(v) ~= "table" or ns.IsSecret(v) then return Val(v, st) end
  if depth <= 0 then return "<표>" end
  local out, n = {}, 0
  for k, x in pairs(v) do
    n = n + 1
    if n > MAX_KEYS then out["…"] = "칸 더 있음" break end
    local key = k
    if ns.IsSecret(k) then key = "<비밀키" .. n .. ">" st.secret = st.secret + 1
    elseif type(k) ~= "string" and type(k) ~= "number" then key = "<" .. type(k) .. n .. ">" end
    out[key] = Dump(x, st, depth - 1)
  end
  return out
end
D.Dump = Dump

-- 여러 반환값을 { n = 개수, [i] = 값 } 으로 (중간 nil은 "<nil>")
local function Pack(st, ...)
  local n = select("#", ...)
  local out = { n = n }
  for i = 1, n do
    local v = select(i, ...)
    if v == nil then out[i] = "<nil>" else out[i] = Dump(v, st, 2) end
  end
  return out
end

-- 함수가 있으면 pcall로 부르고 (성공, 반환값...)
local function Ret(st, where, ok, ...)
  if not ok then Err(st, where, (...)) return false end
  return true, ...
end
local function Call(st, where, fn, ...)
  if type(fn) ~= "function" then return false end
  st.calls = st.calls + 1
  return Ret(st, where, pcall(fn, ...))
end

local function Field(t, k)
  if type(t) ~= "table" or ns.IsSecret(t) then return nil end
  return t[k]
end

-- 비밀값이 아닌 표일 때만 참(# 나 색인 전에 씀)
local function Tbl(v) return type(v) == "table" and not ns.IsSecret(v) end

-- 표 안 함수 이름 목록(정렬)
local function FuncNames(t)
  if type(t) ~= "table" then return nil end
  local out = {}
  for k, v in pairs(t) do
    if type(k) == "string" and type(v) == "function" then out[#out + 1] = k end
  end
  table.sort(out)
  return out
end

-- 진단 조각 --------------------------------------------------------------------

local GLOBALS = {
  "GetNumTalentTabs", "GetTalentTabInfo", "GetNumTalents", "GetTalentInfo", "GetTalentPrereqs",
  "UnitCharacterPoints", "GetUnspentTalentPoints", "GetActiveTalentGroup", "GetNumTalentGroups",
  "GetActiveSpecGroup", "GetTalentLink", "LearnTalent", "issecretvalue",
}
local TABLES = { "C_ClassTalents", "C_Traits", "C_SpecializationInfo", "C_Spell" }

local function ApiList()
  local g = {}
  for _, n in ipairs(GLOBALS) do g[n] = type(rawget(_G, n)) == "function" end
  local t = {}
  for _, n in ipairs(TABLES) do
    local tb = rawget(_G, n)
    t[n] = FuncNames(tb) or false
  end
  return { globals = g, tables = t }
end

-- 옛 방식: 탭 → 특성
local function OldTalents(st)
  local out = { tabs = {} }
  local ok, n = Call(st, "GetNumTalentTabs", rawget(_G, "GetNumTalentTabs"))
  if not ok then out.none = true return out end
  out.numTabs = Val(n, st)
  n = ns.Num(n) or 0
  local GTI, GNT, GTA = rawget(_G, "GetTalentTabInfo"), rawget(_G, "GetNumTalents"), rawget(_G, "GetTalentInfo")
  local total = 0
  for tab = 1, math.min(n, 5) do
    local row = {}
    out.tabs[tab] = row
    row.info = Pack(st, select(2, Call(st, "GetTalentTabInfo(" .. tab .. ")", GTI, tab)))
    local okc, cnt = Call(st, "GetNumTalents(" .. tab .. ")", GNT, tab)
    row.count = okc and Val(cnt, st) or nil
    cnt = okc and ns.Num(cnt) or 0
    row.talents = {}
    for i = 1, math.min(cnt, MAX_TALENTS) do
      row.talents[i] = Pack(st, select(2, Call(st, ("GetTalentInfo(%d,%d)"):format(tab, i), GTA, tab, i)))
      total = total + 1
    end
  end
  out.total = total
  local okp = rawget(_G, "UnitCharacterPoints")
  if okp then out.characterPoints = Pack(st, select(2, Call(st, "UnitCharacterPoints", okp, "player"))) end
  local gu = rawget(_G, "GetUnspentTalentPoints")
  if gu then out.unspent = Pack(st, select(2, Call(st, "GetUnspentTalentPoints", gu))) end
  local ga = rawget(_G, "GetActiveTalentGroup")
  if ga then out.activeGroup = Pack(st, select(2, Call(st, "GetActiveTalentGroup", ga))) end
  return out
end

local function Spec(st)
  local S = rawget(_G, "C_SpecializationInfo")
  if type(S) ~= "table" then return nil end
  local out = {}
  local ok, n = Call(st, "GetNumSpecializations", S.GetNumSpecializations)
  if ok then out.num = Val(n, st) end
  local ok2, cur = Call(st, "GetSpecialization", S.GetSpecialization)
  if ok2 then out.current = Val(cur, st) end
  out.list = {}
  for i = 1, math.min(ns.Num(n) or 0, 5) do
    out.list[i] = Pack(st, select(2, Call(st, "GetSpecializationInfo(" .. i .. ")", S.GetSpecializationInfo, i)))
  end
  return out
end

-- 노드의 이름: 활성 항목(없으면 첫 항목) → 정의 → 주문 번호 → 주문 이름
local function NodeName(st, cfg, ni, rec)
  local CT = rawget(_G, "C_Traits")
  local entry = Field(Field(ni, "activeEntry"), "entryID")
  if entry == nil then entry = Field(Field(ni, "entryIDs"), 1) end
  rec.entry = Val(entry, st)
  if entry == nil or ns.IsSecret(entry) then return end
  local ok, ei = Call(st, "GetEntryInfo", CT.GetEntryInfo, cfg, entry)
  if not ok then return end
  local def = Field(ei, "definitionID")
  rec.def = Val(def, st)
  rec.entryType = Val(Field(ei, "type"), st)
  rec.entryMax = Val(Field(ei, "maxRanks"), st)
  if def == nil or ns.IsSecret(def) then return end
  local okd, di = Call(st, "GetDefinitionInfo", CT.GetDefinitionInfo, def)
  if not okd then return end
  local spell = Field(di, "spellID")
  rec.spell = Val(spell, st)
  local name = Field(di, "overrideName")
  if (name == nil or name == "") and spell ~= nil and not ns.IsSecret(spell) then
    local CS = rawget(_G, "C_Spell")
    if type(CS) == "table" then
      local okn, nm = Call(st, "GetSpellName", CS.GetSpellName, spell)
      if okn then name = nm end
      if name == nil then
        local oki, si = Call(st, "GetSpellInfo", CS.GetSpellInfo, spell)
        if oki then name = Field(si, "name") end
      end
    end
  end
  rec.name = Val(name, st)
  return ei, di
end

local function NodeRecord(st, cfg, id, ni)
  local rec = {
    id = Val(id, st),
    x = Val(Field(ni, "posX"), st), y = Val(Field(ni, "posY"), st),
    cur = Val(Field(ni, "currentRank"), st), act = Val(Field(ni, "activeRank"), st),
    bought = Val(Field(ni, "ranksPurchased"), st), max = Val(Field(ni, "maxRanks"), st),
    type = Val(Field(ni, "type"), st), flags = Val(Field(ni, "flags"), st),
    avail = Val(Field(ni, "isAvailable"), st), can = Val(Field(ni, "canPurchaseRank"), st),
    vis = Val(Field(ni, "isVisible"), st), edgeOk = Val(Field(ni, "meetsEdgeRequirements"), st),
    sub = Val(Field(ni, "subTreeID"), st),
  }
  local groups = Field(ni, "groupIDs")
  if Tbl(groups) then rec.groups = Dump(groups, st, 1) end
  local entries = Field(ni, "entryIDs")
  if Tbl(entries) then rec.entries = #entries end
  -- 이어지는 노드(선행 관계)
  local edges = Field(ni, "visibleEdges")
  if Tbl(edges) then
    local e = {}
    for i = 1, math.min(#edges, 10) do
      e[i] = Val(Field(edges[i], "targetNode"), st)
    end
    rec.edges = e
  end
  return rec
end

local function NewTalents(st)
  local CC, CT = rawget(_G, "C_ClassTalents"), rawget(_G, "C_Traits")
  local out = {}
  if type(CC) ~= "table" or type(CT) ~= "table" then out.none = true return out end
  local ok, cfg = Call(st, "GetActiveConfigID", CC.GetActiveConfigID)
  out.configID = ok and Val(cfg, st) or nil
  local okc, can = Call(st, "CanChangeTalents", CC.CanChangeTalents)
  if okc then out.canChange = Pack(st, can) end
  if not ok or cfg == nil or ns.IsSecret(cfg) then out.noConfig = true return out end
  local okI, info = Call(st, "GetConfigInfo", CT.GetConfigInfo, cfg)
  if okI then out.config = Dump(info, st, 2) end
  local trees = Field(info, "treeIDs")
  out.trees = {}
  if not Tbl(trees) then return out end
  for ti = 1, math.min(#trees, 4) do
    local tree = trees[ti]
    local T = { id = Val(tree, st) }
    out.trees[ti] = T
    if tree ~= nil and not ns.IsSecret(tree) then
      local okT, tinfo = Call(st, "GetTreeInfo", CT.GetTreeInfo, cfg, tree)
      if okT then T.info = Dump(tinfo, st, 2) end
      local okR, cur = Call(st, "GetTreeCurrencyInfo", CT.GetTreeCurrencyInfo, cfg, tree, false)
      if okR then T.currency = Dump(cur, st, 3) end
      local okN, nodes = Call(st, "GetTreeNodes", CT.GetTreeNodes, tree)
      T.nodes, T.samples = {}, {}
      local spent, named, total = 0, 0, 0
      if okN and Tbl(nodes) then
        T.numNodes = #nodes
        for i = 1, math.min(#nodes, MAX_NODES) do
          local id = nodes[i]
          local okn, ni = Call(st, "GetNodeInfo", CT.GetNodeInfo, cfg, id)
          if okn and type(ni) == "table" then
            total = total + 1
            local rec = NodeRecord(st, cfg, id, ni)
            local ei, di = NodeName(st, cfg, ni, rec)
            if type(rec.name) == "string" and rec.name ~= "<비밀값>" then named = named + 1 end
            local r = ns.Num(Field(ni, "currentRank"))
            if r then spent = spent + r end
            T.nodes[#T.nodes + 1] = rec
            -- 처음 몇 개는 노드·항목·정의 모양을 통째로
            if #T.samples < MAX_SAMPLE then
              T.samples[#T.samples + 1] = { node = Dump(ni, st, 3), entry = Dump(ei, st, 2), def = Dump(di, st, 2) }
            end
          end
        end
      end
      T.spent, T.named, T.read = spent, named, total
    end
  end
  return out
end

-- 남은 점수: 새 방식 화폐 → 옛 방식 UnitCharacterPoints 순서로 찾은 첫 숫자
local function Remaining(res)
  for _, T in ipairs((res.new and res.new.trees) or {}) do
    local c = T.currency
    if type(c) == "table" then
      local first = c[1]
      local q = type(first) == "table" and first.quantity
      if type(q) == "number" then return q, "화폐" end
    end
  end
  local cp = res.old and res.old.characterPoints
  if type(cp) == "table" and type(cp[1]) == "number" then return cp[1], "UnitCharacterPoints" end
  local up = res.old and res.old.unspent
  if type(up) == "table" and type(up[1]) == "number" then return up[1], "GetUnspentTalentPoints" end
  return nil
end
D.Remaining = Remaining

local function CharKey() return ns.CharKey() end

-- 진단 한 번: 결과 표를 돌려줌(저장은 Run이)
function D.Collect()
  local st = NewState()
  local res = { ver = ns.version }
  res.when = (date and date("%Y-%m-%d %H:%M")) or "?"
  if GetBuildInfo then res.build = Pack(st, select(2, Call(st, "GetBuildInfo", GetBuildInfo))) end
  res.level = Val(UnitLevel and UnitLevel("player"), st)
  if UnitClass then
    local _, token = UnitClass("player")
    res.class = Val(token, st)
  end
  res.api = ApiList()
  local function Part(key, fn)
    local ok, v = pcall(fn, st)
    if ok then res[key] = v else Err(st, key, v) end
  end
  Part("old", OldTalents)
  Part("spec", Spec)
  Part("new", NewTalents)
  res.remaining, res.remainingFrom = Remaining(res)
  res.secret, res.errors, res.calls = st.secret, st.errors, st.calls
  return res
end

-- 채팅 요약 줄 목록
function D.Summary(res)
  local lines = {}
  local function add(s) lines[#lines + 1] = s end
  local old = res.old or {}
  if old.none then add("옛 특성 API: 없음")
  else add(("옛 특성 API: 탭 %s개 · 특성 %d개 읽음"):format(tostring(old.numTabs), old.total or 0)) end
  local new = res.new or {}
  if new.none then add("새 특성 API(C_Traits): 없음")
  elseif new.noConfig then add("새 특성 API: 활성 설정 번호를 못 읽음(" .. tostring(new.configID) .. ")")
  else
    local nodes, spent, named = 0, 0, 0
    for _, T in ipairs(new.trees or {}) do
      nodes = nodes + (T.read or 0)
      spent = spent + (T.spent or 0)
      named = named + (T.named or 0)
    end
    add(("새 특성 API: 설정 %s · 트리 %d개 · 노드 %d개(이름 읽힘 %d) · 찍은 점수 %d"):format(
      tostring(new.configID), #(new.trees or {}), nodes, named, spent))
  end
  if res.remaining then add(("남은 점수: %s (%s)"):format(tostring(res.remaining), res.remainingFrom))
  else add("남은 점수: 확인 불가") end
  add(("비밀값 %d개 · 오류 %d개 · 호출 %d번"):format(res.secret or 0, #(res.errors or {}), res.calls or 0))
  return lines
end

function D.Run()
  if InCombatLockdown and InCombatLockdown() then
    ns.Print("전투 중에는 진단하지 않습니다. 전투가 끝나면 다시 /성장 진단 을 쳐 주세요.")
    return
  end
  local db = ns.db or ns.InitDB()
  local res = D.Collect()
  local key = CharKey()
  db.diagBy[key] = res
  db.diagLast = key
  ns.Print("특성 진단을 마쳤습니다 (" .. key .. ")")
  for _, s in ipairs(D.Summary(res)) do ns.Line(s) end
  ns.Line("/reload 하면 결과가 저장 파일에 남습니다. 그다음 알려 주세요.")
  return res
end
