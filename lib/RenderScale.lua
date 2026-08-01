-- The diorama's internal resolution, and the one blit that hides it.
--
-- Every 3D pass in this mod renders at the window's PIXEL dimensions -- on
-- a modern phone that is over three million pixels, and every pass that
-- follows (the water's mirror copy and ray march, the tilt-shift blur, the
-- battle's depth of field) inherits the size and multiplies the cost. A
-- desktop GPU shrugs; a phone renders it on a battery behind glass, and
-- the heat is the fan it does not have.
--
-- The fix is the one every modern console game ships: render the scene on
-- a SMALLER canvas and stretch it to the screen at the very end. This is
-- pixel art -- the flat game draws 160x144 and magnifies it 10x or more --
-- so the diorama at half the window's pixels still carries several device
-- pixels per world pixel, and under the tilt-shift blur the difference is
-- nearly invisible. Half the edge is a QUARTER of the pixels, in every
-- pass at once.
--
-- Two seams make it work, both this mod's own:
--
--   size()      what beginScene should be asked for instead of the window's
--               pixel dimensions. Everything downstream sizes itself from
--               the canvas it is handed, so the water, the blur and the
--               frost all shrink with it -- no other pass changes.
--
--   present()   the stretch back up, installed as a wrap on
--               Renderer:setWorldOverride -- the seam EVERY finished world
--               image passes through, free-roam and staged battle alike,
--               AFTER the whole worldPresent chain has run (so the
--               tilt-shift blurs the small canvas, not the big one). The
--               engine's own blit assumes a window-sized image
--               (Renderer.endFrame draws it at 1/dpi); this hands it one.
--
-- Nearest-filtered, like every other canvas in the mod: at the 50% rung
-- each scene pixel becomes an exact 2x2 block, which reads as pixel art
-- rather than as a soft photograph. 50% is the phone default -- the clean
-- integer ratio -- with 75% and 35% either side of it and FULL what every
-- desktop keeps.

-- the mod namespace (see main.lua): V.require loads a sibling module
local V = ...

local ModSetting = V.require("ModSetting")
local Platform = V.require("Platform")

local RenderScale = {}

RenderScale.KEY = "renderScale"
RenderScale.LABEL = "RES"

local FACTORS = { full = 1, ["75"] = 0.75, ["50"] = 0.5, ["35"] = 0.35 }

RenderScale.setting = ModSetting.new(RenderScale.KEY, RenderScale.LABEL,
                                     { "full", "75", "50", "35" },
                                     { "FULL", "75%", "50%", "35%" },
                                     Platform.mobile and "50" or nil)

-- Scene pixels per window pixel, 0..1.
function RenderScale.factor()
  return FACTORS[RenderScale.setting:get()] or 1
end

-- The size the scene canvas should be for a `pw` x `ph` pixel window, and
-- the factor it was scaled by (callers that anchor 2D draws into the scene
-- need it -- see main.lua's drawFx overlay).
function RenderScale.size(pw, ph)
  local f = RenderScale.factor()
  if f >= 1 then return pw, ph, 1 end
  return math.max(1, math.floor(pw * f)), math.max(1, math.floor(ph * f)), f
end

-- The window-sized canvas present() stretches into. One, cached, remade
-- only when the window's pixel size changes -- the same discipline as
-- Voxel3D's scene slots.
local up, upW, upH = nil, 0, 0

local function upscaleCanvas(w, h)
  if up and upW == w and upH == h then return up end
  if up and up.release then pcall(up.release, up) end
  up = nil
  -- dpiscale 1: `w`/`h` are the window's PIXEL dimensions, and the highdpi
  -- default would make the stretch target density^2 the screen's area --
  -- and on a 3x display push one axis past common texture limits, which is
  -- how this failed before it was wasteful (see Voxel3D.newDepth)
  local ok, c = pcall(love.graphics.newCanvas, w, h, { dpiscale = 1 })
  if not (ok and c) then return nil end
  c:setFilter("nearest", "nearest")
  up, upW, upH = c, w, h
  return c
end

-- Stretch a sub-window canvas up to window pixel size; anything else
-- passes through untouched. Every piece of graphics state the blit touches
-- is saved and put back by hand -- the same discipline BattleHud's frost
-- pass uses -- because this runs inside somebody else's frame.
--
-- The copy is replace/premultiplied over the whole target, exactly like
-- Voxel3D's mirror copy and for the same reason: every channel lands as it
-- stood, INCLUDING alpha, so a canvas with a transparent void (the low
-- camera rungs) composites downstream exactly as the unscaled one did.
function RenderScale.present(canvas)
  if type(canvas) ~= "userdata" then return canvas end
  if not (love.graphics and love.graphics.getPixelDimensions) then
    return canvas
  end
  local pw, ph = love.graphics.getPixelDimensions()
  if not (pw and ph and pw > 0 and ph > 0) then return canvas end
  local ok, cw, ch = pcall(canvas.getDimensions, canvas)
  if not (ok and cw and ch and cw > 0 and ch > 0) then return canvas end
  if cw >= pw and ch >= ph then return canvas end
  local target = upscaleCanvas(pw, ph)
  if not target then return canvas end

  local prevCanvas = love.graphics.getCanvas()
  local prevShader = love.graphics.getShader()
  local prevBlend, prevAlpha = love.graphics.getBlendMode()
  local pr, pg, pb, pa = love.graphics.getColor()
  local scX, scY, scW, scH = love.graphics.getScissor()

  -- push/pop OUTSIDE the pcall, so a draw that throws midway cannot leave
  -- the transform stack a level deep for the rest of the frame
  love.graphics.push()
  local okDraw = pcall(function()
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader()
    love.graphics.setCanvas(target)
    love.graphics.setBlendMode("replace", "premultiplied")
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(canvas, 0, 0, 0, pw / cw, ph / ch)
  end)
  love.graphics.pop()

  if prevCanvas then
    pcall(love.graphics.setCanvas, prevCanvas)
  else
    love.graphics.setCanvas()
  end
  love.graphics.setShader(prevShader)
  love.graphics.setBlendMode(prevBlend or "alpha", prevAlpha)
  love.graphics.setColor(pr or 1, pg or 1, pb or 1, pa or 1)
  if scX then love.graphics.setScissor(scX, scY, scW, scH) end

  return okDraw and target or canvas
end

-- Drop the GPU object (window resize is handled by the size check; this is
-- for hot reload and the pipeline's own invalidate).
function RenderScale.invalidate()
  if up and up.release then pcall(up.release, up) end
  up, upW, upH = nil, 0, 0
end

-- Wrap Renderer:setWorldOverride, once. This is the one seam both finished
-- world images pass through -- VoxelScene's via the pipeline registry,
-- BattleScene's via OverworldBattle -- and it runs after every
-- worldPresent pass, which is what keeps the tilt-shift working on the
-- small canvas. The engine already rejects non-canvases on its side of the
-- wrap, so present()'s own type guard is belt on braces.
function RenderScale.install()
  local Renderer = require("src.render.Renderer")
  if Renderer.dramaticShapeScaleHook then return end
  local inner = Renderer.setWorldOverride
  function Renderer:setWorldOverride(canvas)
    return inner(self, RenderScale.present(canvas))
  end
  Renderer.dramaticShapeScaleHook = true
end

return RenderScale
