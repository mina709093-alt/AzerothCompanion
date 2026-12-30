-- 파티 찾기: 조건 묶음(저장한 조건을 한 번에 바꾸기)·내 레벨에 맞는 던전·내 줄임말
--   db.presets = { { name, conds, mode, fav = 창 위에 단추로 보이기 }, ... }, db.before = 묶음을 쓰기 바로 전 조건
--   db.alias[낱말] = 던전·묶음 열쇠
local _, ns = ...
local R = { MAX = 20 }
ns.Presets = R

local function Copy(conds)
  local out = {}
  for i, cd in ipairs(conds) do
    local c = {}
    for k, v in pairs(cd) do c[k] = v end
    out[i] = c
  end
  return out
end

local function Sig(conds, mode)
  local out = {}
  for _, cd in ipairs(conds) do
    out[#out + 1] = table.concat({ cd.k, string.lower(cd.id or cd.text or ""), tostring(cd.on and true or false), tostring(cd.alert ~= false),
      tostring(cd.case and true or false), tostring(cd.part ~= false) }, "\1")
  end
  table.sort(out)
  return mode .. "\2" .. table.concat(out, "\2")
end

function R.Find(name) for i, p in ipairs(ns.db.presets) do if p.name == name then return p, i end end end
-- 지금 조건이 이 묶음과 같은지
function R.Active(p) return Sig(p.conds, p.mode) == Sig(ns.db.conds, ns.db.mode) end

-- 지금 조건을 저장. 같은 이름이 있으면 바꿔 씀. 돌려주는 값: 묶음 또는 nil, 알려 줄 글
function R.Save(name)
  name = tostring(name or ""):gsub("[|\r\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil, "묶음 이름을 써 주세요." end
  if #ns.db.conds == 0 then return nil, "저장할 조건이 없습니다." end
  local p = R.Find(name)
  if not p then
    if #ns.db.presets >= R.MAX then return nil, "묶음은 " .. R.MAX .. "개까지 저장할 수 있습니다." end
    p = { name = name, fav = true }
    ns.db.presets[#ns.db.presets + 1] = p
  end
  p.conds, p.mode = Copy(ns.db.conds), ns.db.mode
  ns.Changed()
  return p
end

local function Use(conds, mode)
  ns.db.before = { conds = ns.db.conds, mode = ns.db.mode }
  ns.db.conds, ns.db.mode = Copy(conds), mode
  ns.Filter.Done()
end
function R.Use(p) if not R.Active(p) then Use(p.conds, p.mode) end end
function R.Back()
  local b = ns.db.before
  if type(b) ~= "table" or type(b.conds) ~= "table" then return false end
  Use(b.conds, b.mode or "any")
  return true
end
function R.Remove(p)
  local _, i = R.Find(p.name)
  if i then table.remove(ns.db.presets, i) ns.Changed() end
end

-- 내 레벨이 들어가는 던전(공격대 빼고)
function R.LevelFit()
  local lv = tonumber(UnitLevel("player")) or 0
  local out = {}
  for _, d in ipairs(ns.Dict.dungeons) do if not d.raid and lv >= d[2] and lv <= d[3] then out[#out + 1] = d[1] end end
  return out, lv
end
function R.AddLevel()
  local ids = R.LevelFit()
  for _, id in ipairs(ids) do ns.Filter.Add("d", id) end
  return #ids
end

-- 내 줄임말 ---------------------------------------------------------------------

function R.AddAlias(word, id)
  word = ns.Parse.Norm(tostring(word or "")):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
  -- 한 글자 줄임말은 아무 글에나 걸리므로 받지 않음(한글 한 글자 = 3바이트)
  if #word < 2 or (word:byte(1) >= 128 and #word < 6) then return false, "두 글자 이상으로 써 주세요." end
  if #ns.Dict.Keys(id) == 0 then return false, "던전을 찾지 못했습니다." end
  ns.db.alias[word] = id
  ns.Parse.Reset()
  ns.Feed.Reparse()
  return true, "'" .. word .. "' = " .. ns.Dict.Name(id)
end
function R.RemoveAlias(word)
  ns.db.alias[word] = nil
  ns.Parse.Reset()
  ns.Feed.Reparse()
end
