# Perf fork notes (local, unpublished)

Personal fork of https://github.com/DramaticShape/DramaticShapeVoxelMod
tuned for phones (gated on iOS/Android; desktops bit-identical).
Base: upstream release v1.5.4 (9700806; horde mode, VR smooth turn,
and castdrian's iOS PR #48 -- PixelCanvas, which is our dpiscale fix
as upstream's own helper, though it only swept 4 of the 11 sites).
Fork version: 1.5.4.1 --
upstream's version plus a fork digit (free-form string; the engine's
semver parser ignores it for range math, which is fine).
See CHANGELOG.md "1.4.1 (performance fork)" for what changed and why;
`git diff master` shows the whole fork. Do not push anywhere public.

## Rebuild the installable zip

```sh
cd gen1recomp
python3 tools/modkit.py pack ../DramaticShapeVoxelMod-fork \
  -o ../DramaticShapeVoxelMod-1.5.4.1.zip  # (hand-packed; see below)
```

Install on the phone the usual way: launcher -> MODS -> Import mod .zip
(same mod id, so it replaces the installed 1.4.0 in place; Delete still
works because it is an imported zip, never fused).

## What changed

- dpiscale=1 on all 8 canvas allocations (the big one: every framebuffer
  was 3x per axis on iOS -- the scene was 9x the screen's pixels)
- RES options row: internal render scale FULL/75%/50%/35%, phone
  default 50%, self-upscale at the Renderer:setWorldOverride seam
- phone defaults: WATER=SKY, FULL preset picks tiltshift 1 + SKY
- shadow map clamped to 1024, sun-pass redraws throttled to 20 Hz
- upstream 1.5.3 disables the real shadow map on ALL of iOS (castdrian's
  Metal build loses it); this fork narrows the gate to Metal renderers,
  so the GLES build keeps its cast shadows
- dpiscale=1 on 1.5.4's new HordeHud panel
- dpiscale=1 also applied to new-in-1.5.x sites: Sky's sun/moon disc
  bake and OverworldBattle's battle-anim layer (candidates for a PR #52
  addendum; VR.lua's two sites are Windows-only and left alone)
- dpiscale=1 also applied to upstream 1.4.1's new AntiAlias fold buffer
  (their AA row composes with RES: it supersamples from the RES-scaled
  size, so 50% RES under 4X AA is the window's own pixel count, smoothed)
- manifest `github` points at this fork so the launcher's Update button
  cannot overwrite the fork with stock; flip it back if the features land
  upstream
- `DS_FORCE_MOBILE=1` exercises the phone tuning on a desktop
- tests/perf_smoke_driver.lua: self-contained POKEPORT_DRIVER smoke
  script (sim gotchas: mkdir SHOT_DIR from the host first -- os.execute
  is dead in the sandbox; print only reaches `simctl launch
  --console-pty`)
