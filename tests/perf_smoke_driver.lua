-- Self-contained smoke driver for the DramaticShapeVoxelMod perf fork.
-- No dofile: the sim process cwd cannot resolve repo-relative paths.
return function(game)
  local DIR = os.getenv("SHOT_DIR") or "/tmp/ds_smoke"
  os.execute('mkdir -p "' .. DIR .. '" 2>/dev/null')
  local report = {}
  local function log(...)
    local parts = {}
    for _, v in ipairs({ ... }) do parts[#parts + 1] = tostring(v) end
    local line = table.concat(parts, " ")
    report[#report + 1] = line
    print("[smoke] " .. line)
  end
  local function flush()
    local f = io.open(DIR .. "/report.txt", "w")
    if f then f:write(table.concat(report, "\n") .. "\n") f:close() end
  end

  local frame = 0
  local function wait(n)
    for _ = 1, n do frame = frame + 1 coroutine.yield() end
  end
  local function shot(path)
    game.capturePath = path
    for _ = 1, 120 do
      if not game.capturePath then break end
      frame = frame + 1
      coroutine.yield()
    end
    wait(1)
    local f = io.open(path, "rb")
    if f then f:close() log("shot ok:", path) return true end
    log("SHOT FAILED:", path)
    return false
  end

  -- record what flows through the setWorldOverride seam: the canvas as the
  -- pipeline handed it over (pre-upscale) and as the renderer stored it
  local seen = {}
  do
    local Renderer = require("src.render.Renderer")
    local inner = Renderer.setWorldOverride
    Renderer.setWorldOverride = function(self, canvas)
      local r = inner(self, canvas)
      if canvas and canvas.getDimensions then
        local okd, w, h = pcall(canvas.getDimensions, canvas)
        if okd then seen.inW, seen.inH = w, h end
      end
      local out = self.worldOverride
      if out and out.getDimensions then
        local okd, w, h = pcall(out.getDimensions, out)
        if okd then seen.outW, seen.outH = w, h end
      end
      return r
    end
  end

  wait(30)

  local pw, ph = love.graphics.getPixelDimensions()
  log("os:", love.system.getOS(), "pixel dims:", pw, "x", ph)

  local handle = game.mods and game.mods.exports
                 and game.mods.exports["DRAMATIC_SHAPE"]
  if not (handle and handle.lib) then
    log("FAIL: DRAMATIC_SHAPE not loaded")
    flush()
    return
  end
  local V = handle.lib
  log("mod version:", tostring(handle.version))
  local Platform = V.require("Platform")
  local RenderScale = V.require("RenderScale")
  local ShadowMap = V.require("ShadowMap")
  local Water = V.require("Water")
  log("Platform.mobile:", Platform.mobile, "(os " .. Platform.os .. ")")
  log("RenderScale.factor:", RenderScale.factor())
  log("Water default:", Water.setting:get())
  log("ShadowMap.SIZES:", table.concat(ShadowMap.SIZES, ","),
      "MIN_INTERVAL:", ShadowMap.MIN_INTERVAL)

  -- straight into Pallet Town: outdoors, buildings, water to the south
  do
    while game.stack:top() do game.stack:pop() end
    local OverworldState = require("src.world.OverworldController")
    game.stack:push(OverworldState, "PALLET_TOWN", 10, 12, "down")
  end
  wait(10)
  shot(DIR .. "/0_flat.png")

  -- voxel mode on, mid rung, and let the async meshes build
  local Pipelines = require("src.render.Pipelines")
  local Voxel = V.require("VoxelState")
  Pipelines.setLevel("voxel", 3)
  local built = false
  for _ = 1, 600 do
    wait(1)
    if Voxel.ready then built = true break end
  end
  log("voxel meshes ready:", built, "level:", Pipelines.level("voxel"))
  wait(90)   -- let the camera tween finish
  shot(DIR .. "/1_voxel_rung3.png")
  log("scene canvas in:", seen.inW, "x", seen.inH,
      "composited out:", seen.outW, "x", seen.outH)

  -- the FULL preset (mobile flavor: tiltshift 1, water SKY)
  Pipelines.setLevel("voxel", Pipelines.maxLevel("voxel"))
  wait(150)
  shot(DIR .. "/2_voxel_full.png")
  log("FULL: tiltshift level:", Pipelines.level("tiltshift"),
      "water:", Water.setting:get(),
      "in:", seen.inW, "x", seen.inH, "out:", seen.outW, "x", seen.outH)

  -- walk into Route 1 grass until something bites, for the staged battle
  do
    while game.stack:top() do game.stack:pop() end
    local OverworldState = require("src.world.OverworldController")
    game.stack:push(OverworldState, "ROUTE_1", 10, 30, "down")
  end
  wait(30)
  local ow = game.overworld
  local inBattle = false
  local dirs = { "down", "up" }
  for round = 1, 40 do
    local d = dirs[round % 2 + 1]
    for _ = 1, 24 do
      table.insert(game.input.pressQueue, d)
      game.input.state[d] = true
      frame = frame + 1
      coroutine.yield()
      if game.stack:top() ~= ow then break end
    end
    game.input.state.down = false
    game.input.state.up = false
    if game.stack:top() ~= ow then inBattle = true break end
  end
  log("wild battle reached:", inBattle)
  if inBattle then
    wait(240)   -- through the wipe, onto the staged arena
    shot(DIR .. "/3_battle.png")
    log("battle: in:", seen.inW, "x", seen.inH,
        "out:", seen.outW, "x", seen.outH)
  end

  log("done at frame", frame)
  flush()
end
