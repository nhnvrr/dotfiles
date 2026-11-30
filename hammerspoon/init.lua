-- cmd+§ (laptop, keycode 10) and cmd+` (US keyboard, keycode 50) cycle the
-- front app's windows. Raw keycodes: the layout decides which glyph each key has.
local function nextWindow()
  local app = hs.application.frontmostApplication()
  local wins = hs.fnutils.filter(hs.window.orderedWindows(), function(w)
    return w:application() == app
  end)
  if #wins > 1 then wins[#wins]:focus() end
end

hs.hotkey.bind({ 'cmd' }, 10, nextWindow)
hs.hotkey.bind({ 'cmd' }, 50, nextWindow)

-- Placement, GAP px off each edge and between halves.
local GAP = 8

local function full(f)
  return { x = f.x + GAP, y = f.y + GAP, w = f.w - 2 * GAP, h = f.h - 2 * GAP }
end

local function left(f)
  return { x = f.x + GAP, y = f.y + GAP, w = (f.w - 3 * GAP) / 2, h = f.h - 2 * GAP }
end

local function right(f)
  local w = (f.w - 3 * GAP) / 2
  return { x = f.x + 2 * GAP + w, y = f.y + GAP, w = w, h = f.h - 2 * GAP }
end

local function place(w, rect)
  if w and w:isStandard() then w:setFrame(rect(w:screen():frame()), 0) end
end

local function focused(rect)
  return function() place(hs.window.focusedWindow(), rect) end
end

hs.hotkey.bind({ 'cmd', 'alt' }, '-', focused(left))
hs.hotkey.bind({ 'cmd', 'alt' }, '=', focused(right))
hs.hotkey.bind({ 'cmd', 'alt' }, '0', focused(full))
hs.hotkey.bind({ 'ctrl', 'cmd', 'alt' }, '0', function()
  for _, w in ipairs(hs.window.visibleWindows()) do place(w, full) end
end)
