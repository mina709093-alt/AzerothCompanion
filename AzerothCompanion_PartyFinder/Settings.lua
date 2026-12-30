-- 파티 찾기: 메인 창 설정 › 파티 찾기 (코어 Kit.Settings로만 조립)
local _, ns = ...
local AC = ns.AC
if not (AC and type(AC.RegisterPage) == "function") then return end

local ONOFF = { { "켬", true }, { "끔", false } }
local function Flag(key, label, desc)
  return { key = key, label = label, desc = desc, choices = ONOFF,
    get = function() return ns.db.alert[key] and true or false end,
    set = function(v)
      ns.db.alert[key] = v
      if key == "talk" then ns.Feed.Refilter() end
    end }
end
local function Num(key, label, desc, choices)
  return { key = key, label = label, desc = desc, choices = choices,
    get = function() return ns.db[key] end,
    set = function(v)
      ns.db[key] = v
      ns.Feed.Refilter()
    end }
end

local GROUPS = {
  { title = "아이콘 알림", defs = {
    Flag("count", "안 읽은 수", "아이콘 오른쪽 위에 숫자로 보입니다(99개를 넘으면 99+)"),
    Flag("blink", "깜빡임", "안 읽은 글이 있으면 아이콘 테두리가 은은하게 밝아집니다"),
    Flag("sound", "소리", "창을 보고 있지 않을 때만, 한꺼번에 여러 개가 와도 10초에 한 번"),
    Flag("flash", "작업 표시줄 깜빡임", "게임을 내려 두었을 때 새 글이 온 것을 알 수 있습니다"),
  } },
  { title = "알릴 글", defs = {
    Flag("reply", "답장", "내가 귓속말하거나 초대한 사람이 답하면 아이콘이 파란색으로 바뀝니다"),
    Flag("talk", "잡담·마감 글도 알림", "던전 이름만 나온 말이나 마감 글도 아이콘 숫자에 넣습니다"),
    Num("again", "같은 글 다시 알리기", "같은 사람이 같은 글을 또 올리면 줄 하나로 합치고, 이 시간이 지나야 다시 알립니다",
      { { "5분 뒤", 5 }, { "15분 뒤", 15 }, { "안 함", 0 } }),
    Num("hideSale", "거래·버스·길드 모집 글", "판매, 버스, 길드원 모집으로 보이는 글", { { "빼기", true }, { "보기", false } }),
    Num("hideDone", "마감·찬 역할 글", "모집이 끝났거나 내 파티에 이미 찬 역할로 파티를 구하는 글", { { "숨기기", true }, { "흐리게", false } }),
    Num("keep", "글 유지 시간", "이 시간이 지난 글은 목록에서 지웁니다(최대 200개)",
      { { "5분", 5, w = 56 }, { "15분", 15, w = 56 }, { "30분", 30, w = 56 }, { "60분", 60, w = 56 } }),
  } },
  { title = "아이콘 모양", defs = {
    { key = "scale", label = "아이콘 크기", desc = "아이콘은 끌어서 옮기고 자리를 기억합니다",
      choices = { { "작게", 0.75, w = 60 }, { "보통", 1, w = 60 }, { "크게", 1.25, w = 60 }, { "아주 크게", 1.5 } },
      get = function() return tonumber(ns.db.icon.scale) or 1 end,
      set = function(v) ns.Icon.SetScale(v) end },
    { key = "place", label = "창과 아이콘 자리", desc = "화면에서 잃어버렸을 때 처음 자리로 되돌립니다",
      action = { "처음으로", function() ns.Window.ResetPlace() ns.Icon.ResetPlace() end } },
  } },
}

AC.RegisterPage("settings", "partyfinder", { title = "파티 찾기", order = 40,
  build = function(parent, pg)
    pg.P = ns.Kit().Settings(parent, { groups = GROUPS, onChange = function() ns.Changed() end })
  end,
  refresh = function(pg) pg.P.Refresh() end })
