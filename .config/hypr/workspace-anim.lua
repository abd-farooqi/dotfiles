-- Workspace switch animations you can flip through live.
--
--   Super+Alt+W            next mode (a notification names it)
--   Super+Alt+Shift+W      previous mode
--   ws-anim [list|next|prev|<mode>]   the same from a terminal
--
-- Static modes set one animation. Dynamic modes pick the animation for each
-- switch just before it happens, so the workspace keys (Super+1..0, Super+Tab,
-- Super+Shift+Tab, Super+Alt+Left/Right) are wrapped here.
-- The chosen mode is remembered in ~/.local/state/ws-anim.

local STATE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/ws-anim"

-- Curves -------------------------------------------------------------------
-- Rubber band: an under-damped spring that overshoots and wobbles back.
hl.curve("wsRubber",   { type = "spring", mass = 1.0, stiffness = 170.0, damping = 9.0 })
-- Elevator: slow start, smooth glide, soft stop.
hl.curve("wsElevator", { type = "bezier", points = { { 0.65, 0.0 }, { 0.35, 1.0 } } })
-- Ghost drift: eases in late and settles slowly.
hl.curve("wsGhost",    { type = "bezier", points = { { 0.22, 0.61 }, { 0.12, 1.0 } } })
-- Warp: almost nothing, then everything.
hl.curve("wsWarp",     { type = "bezier", points = { { 0.95, 0.0 }, { 0.05, 1.0 } } })
-- Night: a calm, slow dissolve.
hl.curve("wsCalm",     { type = "bezier", points = { { 0.4, 0.0 }, { 0.2, 1.0 } } })

-- Presets ------------------------------------------------------------------
local P = {
  noman    = { spring = "tahoeMove", speed = 3.2, style = "slide" },
  rubber   = { spring = "wsRubber",  speed = 4.0, style = "slide" },
  elevator = { bezier = "wsElevator", speed = 6.0, style = "slidevert" },
  ghost    = { bezier = "wsGhost",   speed = 5.0, style = "slidefade 20%" },
  warp     = { bezier = "wsWarp",    speed = 3.0, style = "slidefade 70%" },
  calm     = { bezier = "wsCalm",    speed = 8.0, style = "fade" },
  blink    = { bezier = "wsGhost",   speed = 2.0, style = "fade" },
}

local function apply(name)
  local p = P[name] or P.noman
  local anim = { leaf = "workspaces", enabled = true, speed = p.speed, style = p.style }
  if p.spring then anim.spring = p.spring else anim.bezier = p.bezier end
  hl.animation(anim)
end

-- Modes --------------------------------------------------------------------
local MODES = {
  { id = "noman",       label = "Noman's spring slide" },
  { id = "rubber",      label = "1 · Rubber band" },
  { id = "elevator",    label = "2 · Elevator" },
  { id = "ghost",       label = "3 · Ghost drift" },
  { id = "warp",        label = "4 · Warp jump" },
  { id = "distance",    label = "5 · Distance-aware (slide next door, warp far)" },
  { id = "personality", label = "6 · Workspace personalities (1 slide, 2 elevator, 3 ghost, 4 rubber)" },
  { id = "chaos",       label = "7 · Chaos (random every switch)" },
  { id = "prayer",      label = "8 · Prayer moods (calm Maghrib→Fajr, rubber by day)" },
}

local function mode_index(id)
  for i, m in ipairs(MODES) do if m.id == id then return i end end
  return 1
end

local function read_mode()
  local f = io.open(STATE, "r")
  if not f then return "ghost" end
  local id = (f:read("*l") or ""):gsub("%s+", "")
  f:close()
  return MODES[mode_index(id)].id
end

local function write_mode(id)
  os.execute("mkdir -p '" .. STATE:match("(.*)/") .. "'")
  local f = io.open(STATE, "w")
  if f then f:write(id .. "\n"); f:close() end
end

-- Prayer moods: night between today's Maghrib and Fajr, from the offline
-- prayer-times cache (~/.cache/omarchy-prayer-times/<key>-<year>-<month>.json).
local function is_night()
  local dir = (os.getenv("HOME") or "") .. "/.cache/omarchy-prayer-times"
  local p = io.popen("ls -t '" .. dir .. "'/*-" .. os.date("%Y") .. "-" .. tostring(tonumber(os.date("%m"))) .. ".json 2>/dev/null | head -1")
  local path = p and p:read("*l") or nil
  if p then p:close() end
  local hhmm = tonumber(os.date("%H")) * 60 + tonumber(os.date("%M"))
  local fajr, maghrib = 5 * 60, 17 * 60
  if path then
    local f = io.open(path, "r")
    local s = f and f:read("*a") or ""
    if f then f:close() end
    local day, n = tonumber(os.date("%d")), 0
    for timings in s:gmatch('"timings": %b{}') do
      n = n + 1
      if n == day then
        local fh, fm = timings:match('"Fajr": "(%d+):(%d+)')
        local mh, mm = timings:match('"Maghrib": "(%d+):(%d+)')
        if fh then fajr = tonumber(fh) * 60 + tonumber(fm) end
        if mh then maghrib = tonumber(mh) * 60 + tonumber(mm) end
        break
      end
    end
  end
  return hhmm >= maghrib or hhmm < fajr
end

local CHAOS = { "rubber", "elevator", "ghost", "warp", "blink", "noman" }
local PERSONALITY = { [1] = "noman", [2] = "elevator", [3] = "ghost", [4] = "rubber" }
local PERSONALITY_REST = { "warp", "blink", "calm" }

-- Pick the animation for a switch from `from` to `to` (workspace numbers).
local function before(to)
  local mode = read_mode()
  local cur = hl.get_active_workspace()
  local from = cur and cur.id or 0
  if mode == "distance" then
    apply((to and from > 0 and math.abs(to - from) >= 2) and "warp" or "rubber")
  elseif mode == "personality" then
    local slot = to or 0
    apply(PERSONALITY[slot] or PERSONALITY_REST[(slot % #PERSONALITY_REST) + 1])
  elseif mode == "chaos" then
    apply(CHAOS[math.random(1, #CHAOS)])
  elseif mode == "prayer" then
    apply(is_night() and "calm" or "rubber")
  else
    apply(mode)
  end
end

local function set_mode(id, announce)
  write_mode(id)
  before(nil)
  if announce then
    local label = MODES[mode_index(id)].label
    hl.exec_cmd("notify-send -a 'Workspace animation' -t 2500 'Workspace animation' \"" .. label .. "\"")
  end
end

local function step(delta)
  local i = mode_index(read_mode()) + delta
  if i > #MODES then i = 1 elseif i < 1 then i = #MODES end
  set_mode(MODES[i].id, true)
end

-- For `ws-anim` (hyprctl eval).
_G.wsanim = {
  set = function(id) set_mode(MODES[mode_index(id)].id, true) end,
  next = function() step(1) end,
  prev = function() step(-1) end,
  before = function(to) before(to) end,
}

math.randomseed(os.time())
before(nil)

-- Keys ---------------------------------------------------------------------
local function wrap(target_fn, action)
  return function()
    before(target_fn())
    action()
  end
end

local function active_id()
  local w = hl.get_active_workspace()
  return w and w.id or nil
end

for slot = 1, 10 do
  local key = "SUPER + code:" .. tostring(slot + 9)
  o.rebind(key, "Switch to workspace " .. slot, wrap(function() return slot end, o.workspaces.focus(slot)))
end
o.rebind("SUPER + TAB", "Next workspace", wrap(function() local id = active_id(); return id and id + 1 end,
  function() hl.dispatch(hl.dsp.focus({ workspace = "m+1" })) end))
o.rebind("SUPER + SHIFT + TAB", "Previous workspace", wrap(function() local id = active_id(); return id and id - 1 end,
  function() hl.dispatch(hl.dsp.focus({ workspace = "m-1" })) end))
o.rebind("SUPER + ALT + LEFT", "Previous workspace", wrap(function() local id = active_id(); return id and id - 1 end,
  function() hl.dispatch(hl.dsp.focus({ workspace = "r-1" })) end))
o.rebind("SUPER + ALT + RIGHT", "Next workspace", wrap(function() local id = active_id(); return id and id + 1 end,
  function() hl.dispatch(hl.dsp.focus({ workspace = "r+1" })) end))

o.bind("SUPER + ALT + W", "Next workspace animation", function() step(1) end)
o.bind("SUPER + ALT + SHIFT + W", "Previous workspace animation", function() step(-1) end)
