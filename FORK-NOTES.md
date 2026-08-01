# Perf fork notes (local, unpublished)

Personal fork of https://github.com/DramaticShape/DramaticShapeVoxelMod
tuned for phones (gated on iOS/Android; desktops bit-identical).
Base: upstream master @ eb231d2 ("water-reflections", v1.4.0).
See CHANGELOG.md "1.4.1 (performance fork)" for what changed and why;
`git diff master` shows the whole fork. Do not push anywhere public.

## Rebuild the installable zip

```sh
cd gen1recomp
python3 tools/modkit.py pack ../DramaticShapeVoxelMod-fork \
  -o ../DramaticShapeVoxelMod-1.4.1-perf.zip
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
- `DS_FORCE_MOBILE=1` exercises the phone tuning on a desktop
- tests/perf_smoke_driver.lua: self-contained POKEPORT_DRIVER smoke
  script (sim gotchas: mkdir SHOT_DIR from the host first -- os.execute
  is dead in the sandbox; print only reaches `simctl launch
  --console-pty`)
