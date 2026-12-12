-- /제작 진단: 이 클라이언트에 전문기술·상급자 API와 이벤트가 있는지 확인합니다(1단계, 추측으로 API를 쓰지 않기 위함).
--   값을 바꾸는 함수는 부르지 않습니다. 읽는 함수만 pcall로 부르고, 비밀값은 "<비밀값>"으로 적습니다.
--   이벤트는 이 파일의 임시 프레임에 등록해 보고 바로 해제합니다(C_EventUtils.IsEventValid가 있으면 그것을 먼저 씀).
--   결과는 채팅에 요약하고, 전체는 AzerothCompanionCraftDB.diag[상황]에 저장합니다(/reload 하면 파일로 남음).
--   상황: "기본", "전문기술 창"(창이 열려 있을 때), "상급자 창"(상급자 창이 열려 있을 때)
local _, ns = ...
if not ns.AC then return end
local Safe, IsSecret = ns.Safe, ns.IsSecret

local FUNCS = {
  { "기본", { "GetBuildInfo", "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo",
    "GetItemInfo", "GetSpellInfo", "GetCoinTextureString" } },
  { "예전 전문기술 창", { "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillReagentInfo", "GetTradeSkillNumReagents",
    "GetTradeSkillLine", "GetTradeSkillItemLink", "GetTradeSkillRecipeLink", "GetCraftInfo", "GetNumCrafts" } },
  { "상급자 창", { "GetNumTrainerServices", "GetTrainerServiceInfo", "GetTrainerServiceCost", "GetTrainerServiceSkillReq",
    "GetTrainerServiceLevelReq", "GetTrainerServiceNumAbilityReq", "GetTrainerServiceAbilityReq",
    "GetTrainerServiceItemLink", "GetTrainerServiceStepIndex", "GetTrainerTradeskillRankValues", "GetTrainerServiceTypeFilter" } },
  { "메뉴", { "UIDropDownMenu_Initialize", "EasyMenu" } },
}

local TABLE_FUNCS = {
  { "C_TradeSkillUI", { "GetAllRecipeIDs", "GetFilteredRecipeIDs", "GetRecipeInfo", "GetRecipeSchematic",
    "GetRecipeOutputItemData", "GetBaseProfessionInfo", "GetChildProfessionInfo", "GetProfessionInfoBySkillLineID",
    "GetCraftableCount", "GetRecipeRequirements", "GetRecipeLink", "IsTradeSkillLinked", "IsTradeSkillGuild",
    "IsDataSourceChanging", "IsRecipeProfessionLearned", "GetTradeSkillLineForRecipe", "GetCategoryInfo",
    "GetCategories", "OpenTradeSkill", "CanTradeSkillShowCraftingUI" } },
  { "C_Trainer", {} },
  { "MenuUtil", { "CreateContextMenu" } },
  { "C_EventUtils", { "IsEventValid" } },
  { "C_Item", { "GetItemInfo", "GetItemNameByID", "RequestLoadItemDataByID" } },
}

local EVENTS = { "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "TRADE_SKILL_DATA_SOURCE_CHANGING", "TRADE_SKILL_UPDATE", "TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED",
  "LEARNED_SPELL_IN_SKILL_LINE", "SKILL_LINES_CHANGED", "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED",
  "CHAT_MSG_SKILL", "CRAFT_SHOW", "CRAFT_UPDATE" }

-- 값을 짧은 글로
local function Show(v)
  if IsSecret(v) then return "<비밀값>" end
  local t = type(v)
  if t == "string" then return string.format("%q", v) end
  if t == "table" then
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    return "{표 " .. n .. "칸}"
  end
  return tostring(v)
end

-- 표의 칸 이름과 값 (이름순)
local function Fields(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    local v = t[k]
    if v == nil then v = t[tonumber(k)] end
    parts[#parts + 1] = k .. "=" .. Show(v)
  end
  return table.concat(parts, ", ")
end

local function Pack(...) return { n = select("#", ...), ... } end
local function ShowAll(p)
  local parts = {}
  for i = 1, p.n do parts[i] = Show(p[i]) end
  return table.concat(parts, ", ")
end

-- 함수 부르기 (읽기 전용 함수만 넘깁니다)
local function Try(fn, ...)
  if type(fn) ~= "function" then return nil, "없음" end
  local r = Pack(pcall(fn, ...))
  if not r[1] then return nil, "오류: " .. tostring(r[2]) end
  table.remove(r, 1)
  r.n = r.n - 1
  return r
end

local trainerOpen = false
ns.On("TRAINER_SHOW", function() trainerOpen = true end)
ns.On("TRAINER_CLOSED", function() trainerOpen = false end)

local function EventValid(e)
  local EU = rawget(_G, "C_EventUtils")
  if type(EU) == "table" and type(EU.IsEventValid) == "function" then
    local ok, r = pcall(EU.IsEventValid, e)
    if ok and type(r) == "boolean" then return r end
  end
  local f = CreateFrame("Frame")
  local ok, res = pcall(f.RegisterEvent, f, e)
  pcall(f.UnregisterAllEvents, f)
  return ok and res ~= false
end

local function Build()
  local L = {}
  local function add(s) L[#L + 1] = s end
  local summary = {}

  local b = Try(rawget(_G, "GetBuildInfo"))
  add("빌드: " .. (b and ShowAll(b) or "모름"))
  add("제작 비서 " .. tostring(ns.version) .. ", 코어 version " .. tostring(ns.AC.version))

  for _, g in ipairs(FUNCS) do
    local yes, no = {}, {}
    for _, name in ipairs(g[2]) do
      if type(rawget(_G, name)) == "function" then yes[#yes + 1] = name else no[#no + 1] = name end
    end
    add(string.format("[%s] 있음 %d: %s", g[1], #yes, table.concat(yes, " ")))
    add(string.format("[%s] 없음 %d: %s", g[1], #no, table.concat(no, " ")))
    summary[#summary + 1] = string.format("%s %d/%d", g[1], #yes, #g[2])
  end

  for _, g in ipairs(TABLE_FUNCS) do
    local t = rawget(_G, g[1])
    if type(t) ~= "table" then
      add(string.format("[%s] 표 없음", g[1]))
      summary[#summary + 1] = g[1] .. " 없음"
    else
      local all = {}
      for k, v in pairs(t) do if type(v) == "function" then all[#all + 1] = tostring(k) end end
      table.sort(all)
      local missing = {}
      for _, name in ipairs(g[2]) do if type(t[name]) ~= "function" then missing[#missing + 1] = name end end
      add(string.format("[%s] 함수 %d개, 찾던 것 중 없음: %s", g[1], #all, #missing > 0 and table.concat(missing, " ") or "없음"))
      add(string.format("[%s] 전체: %s", g[1], table.concat(all, " ")))
      summary[#summary + 1] = string.format("%s 함수 %d개(빠짐 %d)", g[1], #all, #missing)
    end
  end

  local Enum_ = rawget(_G, "Enum")
  local rd = type(Enum_) == "table" and Enum_.TradeskillRelativeDifficulty
  add("Enum.TradeskillRelativeDifficulty: " .. (type(rd) == "table" and Fields(rd) or "없음"))

  local okE, badE = {}, {}
  for _, e in ipairs(EVENTS) do
    if EventValid(e) then okE[#okE + 1] = e else badE[#badE + 1] = e end
  end
  add("이벤트 있음: " .. table.concat(okE, " "))
  add("이벤트 없음: " .. (#badE > 0 and table.concat(badE, " ") or "없음"))
  summary[#summary + 1] = string.format("이벤트 %d/%d", #okE, #EVENTS)

  -- 배운 전문기술 (GetProfessions → GetProfessionInfo 반환값 전부)
  local GP, GPI = rawget(_G, "GetProfessions"), rawget(_G, "GetProfessionInfo")
  local p = Try(GP)
  if p then
    add("GetProfessions: " .. ShowAll(p))
    for i = 1, p.n do
      if type(p[i]) == "number" and not IsSecret(p[i]) then
        local r, why = Try(GPI, p[i])
        add(string.format("  GetProfessionInfo(%s): %s", tostring(p[i]), r and ShowAll(r) or why))
        -- (2단계) 창을 열지 않고 skillLine 번호로 전문기술 정보를 얻을 수 있는지
        local sl = r and r[7]
        local TSU = rawget(_G, "C_TradeSkillUI")
        if type(sl) == "number" and not IsSecret(sl) and type(TSU) == "table" then
          local b2 = Try(TSU.GetProfessionInfoBySkillLineID, sl)
          add(string.format("    GetProfessionInfoBySkillLineID(%d): %s", sl,
            b2 and (type(b2[1]) == "table" and Fields(b2[1]) or ShowAll(b2)) or "실패"))
        end
      end
    end
  end

  -- 상황별
  local ctx = "기본"
  if ns.tradeOpen then
    ctx = "전문기술 창"
    local TS = rawget(_G, "C_TradeSkillUI")
    if type(TS) == "table" then
      local r = Try(TS.GetBaseProfessionInfo)
      add("GetBaseProfessionInfo: " .. (r and (type(r[1]) == "table" and Fields(r[1]) or ShowAll(r)) or "실패"))
      r = Try(TS.GetChildProfessionInfo)
      add("GetChildProfessionInfo: " .. (r and (type(r[1]) == "table" and Fields(r[1]) or ShowAll(r)) or "실패"))
      local ids = Try(TS.GetAllRecipeIDs)
      local list = ids and type(ids[1]) == "table" and ids[1] or nil
      add("GetAllRecipeIDs: " .. (list and (#list .. "개") or "실패"))
      summary[#summary + 1] = "레시피 " .. (list and #list or "?") .. "개"
      if list and list[1] then
        for i = 1, math.min(3, #list) do
          local id = list[i]
          local info = Try(TS.GetRecipeInfo, id)
          add(string.format("GetRecipeInfo(%s): %s", tostring(id),
            info and (type(info[1]) == "table" and Fields(info[1]) or ShowAll(info)) or "실패"))
          local sc = Try(TS.GetRecipeSchematic, id, false)
          local s = sc and sc[1]
          if type(s) == "table" then
            add(string.format("GetRecipeSchematic(%s): %s", tostring(id), Fields(s)))
            local slots = s.reagentSlotSchematics
            if type(slots) == "table" and type(slots[1]) == "table" then
              add("  재료 칸 1: " .. Fields(slots[1]))
              local rg = slots[1].reagents
              if type(rg) == "table" and type(rg[1]) == "table" then add("  재료 칸 1 reagents[1]: " .. Fields(rg[1])) end
            end
          else
            add(string.format("GetRecipeSchematic(%s): 실패", tostring(id)))
          end
          local out = Try(TS.GetRecipeOutputItemData, id)
          if out then add(string.format("GetRecipeOutputItemData(%s): %s", tostring(id),
            type(out[1]) == "table" and Fields(out[1]) or ShowAll(out))) end
        end
      end
      -- (2단계) 배운 것·안 배운 것 하나씩: 습득처 글과 조건
      if list then
        local picked = {}
        for i = 1, math.min(#list, 300) do
          local info = Try(TS.GetRecipeInfo, list[i])
          local t = info and info[1]
          if type(t) == "table" then
            local kind = t.learned == true and "배움" or "안 배움"
            if not picked[kind] then picked[kind] = list[i] end
          end
          if picked["배움"] and picked["안 배움"] then break end
        end
        for _, kind in ipairs({ "안 배움", "배움" }) do
          local id = picked[kind]
          if id then
            local st = Try(TS.GetRecipeSourceText, id)
            add(string.format("GetRecipeSourceText(%s, %s): %s", tostring(id), kind, st and ShowAll(st) or "실패"))
            local rq = Try(TS.GetRecipeRequirements, id)
            local rqs = "실패"
            if rq then
              if type(rq[1]) == "table" then
                local parts = {}
                for i, x in ipairs(rq[1]) do parts[i] = type(x) == "table" and ("{" .. Fields(x) .. "}") or Show(x) end
                rqs = #parts .. "개 " .. table.concat(parts, " ")
              else
                rqs = ShowAll(rq)
              end
            end
            add(string.format("GetRecipeRequirements(%s, %s): %s", tostring(id), kind, rqs))
          end
        end
      end
    end
    local n = Try(rawget(_G, "GetNumTradeSkills"))
    if n then add("GetNumTradeSkills: " .. ShowAll(n)) end
  end

  local numT = Try(rawget(_G, "GetNumTrainerServices"))
  if trainerOpen or (numT and type(numT[1]) == "number" and not IsSecret(numT[1]) and numT[1] > 0) then
    if ctx == "기본" then ctx = "상급자 창" end
    add("GetNumTrainerServices: " .. (numT and ShowAll(numT) or "실패"))
    local rv = Try(rawget(_G, "GetTrainerTradeskillRankValues"))
    add("GetTrainerTradeskillRankValues: " .. (rv and ShowAll(rv) or "실패"))
    local count = numT and type(numT[1]) == "number" and not IsSecret(numT[1]) and numT[1] or 0
    for i = 1, math.min(3, count) do
      local r = Try(rawget(_G, "GetTrainerServiceInfo"), i)
      add(string.format("GetTrainerServiceInfo(%d): %s", i, r and ShowAll(r) or "실패"))
      r = Try(rawget(_G, "GetTrainerServiceCost"), i)
      add(string.format("  Cost: %s", r and ShowAll(r) or "실패"))
      r = Try(rawget(_G, "GetTrainerServiceSkillReq"), i)
      add(string.format("  SkillReq: %s", r and ShowAll(r) or "실패"))
      r = Try(rawget(_G, "GetTrainerServiceLevelReq"), i)
      add(string.format("  LevelReq: %s", r and ShowAll(r) or "실패"))
    end
    summary[#summary + 1] = "상급자 항목 " .. count .. "개"
  end

  return ctx, L, summary
end
ns.DiagBuild = Build

local function Run()
  local ctx, lines, summary = Build()
  local db = ns.db
  if db then
    if type(db.diag) ~= "table" then db.diag = {} end
    db.diag[ctx] = { at = time(), lines = lines }
  end
  ns.Print("진단 (" .. ctx .. "): " .. table.concat(summary, " · "))
  for i = 1, math.min(#lines, 14) do ns.PrintLine(lines[i]) end
  if #lines > 14 then ns.PrintLine("... 나머지 " .. (#lines - 14) .. "줄은 저장했습니다.") end
  ns.PrintLine("전문기술 창과 상급자 창을 연 채로도 한 번씩 /제작 진단 한 뒤 /reload 하면 결과가 파일로 남습니다.")
end
ns.DiagRun = Run

ns.commands["진단"] = { order = 10, help = "API·이벤트 확인 (전문기술 창·상급자 창을 연 채로도 한 번씩)", fn = function()
  Safe("진단", Run)
end }
ns.commands["diag"] = { fn = function() Safe("진단", Run) end }
