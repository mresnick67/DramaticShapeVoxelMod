-- Which kind of machine this session is running on, answered once.
--
-- The mod's defaults are tuned on desktop GPUs, and a phone is not one: it
-- renders the same passes on a battery, behind glass, with no fan. Several
-- modules want to answer "is this a phone?" -- the render-scale default,
-- the shadow ladder, the sun-pass throttle -- and the question belongs in
-- one place so they can never disagree about it.
--
-- `mobile` is iOS OR Android deliberately: the two share the constraint
-- (a passively-cooled GPU driven at display resolution), so a tuning that
-- helps one helps the other. Anything genuinely iOS-only can read `ios`.
--
-- DS_FORCE_MOBILE=1 in the environment answers "yes" on a desktop, so the
-- mobile tuning can be exercised where there is a keyboard and a profiler.
-- Read through pcall like Perf's own probe: the loader's sandbox is not
-- obliged to hand a mod `os`, and platform detection must never be the
-- reason the mod fails to load.

local Platform = {}

local name = "unknown"
if love and love.system and love.system.getOS then
  local ok, got = pcall(love.system.getOS)
  if ok and got then name = got end
end

Platform.os = name
Platform.ios = name == "iOS"
Platform.android = name == "Android"
Platform.mobile = Platform.ios or Platform.android

local ok, forced = pcall(function() return os.getenv("DS_FORCE_MOBILE") end)
if ok and forced and forced ~= "" and forced ~= "0" then
  Platform.mobile = true
  Platform.forced = true
end

return Platform
