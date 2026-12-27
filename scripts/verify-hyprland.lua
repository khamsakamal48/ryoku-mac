-- Test only. `Hyprland --verify-config` crashes on any hl.timer() call, on x86 too (0.57.2: no event
-- loop in that mode), so timers are stubbed; every other call in Ryoku's config is the real one.
local real = hl
local noop = setmetatable({}, { __index = function() return function() end end })
hl = setmetatable({ timer = function() return noop end }, { __index = real, __newindex = function(_, k, v) real[k] = v end })
local dir = os.getenv("HOME") .. "/.config/hypr"
package.path = dir .. "/?.lua;" .. dir .. "/?/init.lua;" .. package.path
dofile(dir .. "/hyprland.lua")
