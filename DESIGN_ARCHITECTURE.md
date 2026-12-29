# Foothills Wrencher — Design & Architecture

Engine: **Godot 4.6.1** (`Forward+`, **Jolt Physics 3D**, `120 Hz` physics ticks)

---

## 1. Core Vision & Standing Rules

Read this section first when starting a new bug-fix or feature chat:

- **Vibe & Scope:** Funny, tactile NorCal Foothills / **Nevada City, CA** life-sim and wrenching game (*My Summer Car* / *Mon Bazou* energy). You are a regular human who eats, drinks, gets intoxicated, talks to townsfolk at the bar, gambles, pays bills, and works as a mechanic fixing locals' cars across rain, slush, mud, dirt, and snow.
- **Approachable UX:** Magnetic parts tray, auto-match socket toggle, hoist ghost-snap, Lost-and-Found shop bin, and a starter beater car so you are never stuck Day 1.
- **Driving Philosophy (DiRT Rally Style):** Fun, controllable oversteer and drifting on keyboard or gamepad across slippery wet, dirt, snow, and ice surfaces—**never frustratingly stuck** (even the weakest FWD + Summer tire combo can always accelerate out of mud and ice). *Note: Oversteer/driving feel is currently tuned and paused unless a specific bug is reported.*
- **100% Brand-Neutral Constraint:** **ZERO** real-world automotive, tire, parts, or retail trademarks anywhere in code, assets, comments, or UI. Use original fictional marques only (`Hoshino`, `Minami`, `Sutter`, `Kuroda`, `Caldera`, `Nordvik`, `GripMax`, `Sierra`, `Tahoe Frost`, `Timberline`).
- **Vehicle Physics Rule:** Custom `RigidBody3D` + 4× `ShapeCast3D` `WheelController` (**never** `VehicleBody3D`).

---

## 2. 10 Vehicle Prototypes (`VehicleRegistry`)

Defined in `data/vehicles/*.tres` and `scenes/vehicles/`, indexed by `src/data/vehicle_registry.gd`:

| # | ID | Display Name | Layout / Diff | Weight | Handling Vibe |
|---|---|---|---|---|---|
| 1 | `fwd_compact_hatch` | **Minami Compact '96** | FWD / Open | `1020 kg` | Light econobox hatch; weakest traction baseline |
| 2 | `fwd_hot_hatch` | **Minami RS-T '01** | FWD / Helical LSD | `1160 kg` | Sporty turbo/revvy hot hatch that pulls through corners |
| 3 | `rwd_drift_coupe` | **Kuroda S-Coupe '93** | RWD / 2-Way Clutch LSD | `1240 kg` | Balanced drift coupe with wide steering angle |
| 4 | `rwd_muscle_sedan` | **Caldera Crown '88** | RWD / Viscous LSD | `1620 kg` | Heavy V8 muscle sedan with lazy tail-out slides |
| 5 | `rwd_pickup_truck` | **Sutter Hauler '94** | RWD / 2-Way Clutch LSD | `1680 kg` | Foothills pickup with light empty rear bed |
| 6 | `awd_4x4_part_time_truck` | **Sutter Timber 4x4 '97** | AWD / `LOCKED_4X4` | `1960 kg` | Heavy lifted utility truck with locked center transfer |
| 7 | `awd_open_commuter` | **Hoshino Borealis Base '98** | AWD / Open | `1290 kg` | Everyday all-weather foothill commuter |
| **8** | **`awd_viscous_rally`** *(default)* | **Hoshino Borealis Turbo '02** | **AWD / Viscous (`1.1:1`)** | **`1340 kg`** | **Balanced flat-4 turbo rally sedan (default index `7`)** |
| 9 | `awd_active_lock_rally` | **Hoshino Borealis RS-6 '05** | AWD / Active Center Lock | `1410 kg` | 6MT rally special with adjustable `35:65` center lock |
| 10 | `awd_ondemand_crossover` | **Nordvik Cross-Tour '04** | AWD / `ON_DEMAND_AWD` | `1520 kg` | Front-biased crossover that couples rear on slip |

Quick keys `[8]` (`AWD` Borealis), `[9]` (`FWD` Minami), and `[0]` (`RWD` Sutter) switch archetypes; the HUD dropdown selects all 10 prototypes.

---

## 3. Unified Multi-Perspective Scene Architecture

Driving, on-foot exploration, wrenching, drinking, and talking live in **one continuous 3D world** coordinated by `PlayerModeManager` + `CameraDirector` + `PlayerVitals`:

```text
MainM0 (Node3D — scenes/main_m0.tscn)
├── WorldEnvironment / DirectionalLight3D (warm low-angle autumn sun, deep blue sky)
├── NevadaCityWorld (default active map — real 5-mile radius terrain)
│   └── [F4] toggles with TestStrip (deterministic 7-surface proving ground)
├── RallyVehicle (RigidBody3D + 4x ShapeCast3D WheelController, NOT VehicleBody3D)
│   ├── PartAssembly (active CarPartResources + FitmentValidator)
│   ├── EngineSim (turbo/NA torque curves + 5MT/6MT ratios)
│   ├── DrivetrainController (AWD / FWD / RWD / LOCKED_4X4 / ON_DEMAND_AWD)
│   ├── VehicleAudioController (AudioStreamGenerator synth + gated Kenney foley/SFX)
│   └── WheelFL / WheelFR / WheelRL / WheelRR (suspension + fluid DepthProbe + combined-slip)
├── PlayerController (CharacterBody3D — active when ON_FOOT)
├── PlayerVitals (Hunger, Thirst, Fatigue, BAC Intoxication, Cash, Bills)
├── PlayerModeManager (DRIVING <-> ON_FOOT <-> WRENCHING <-> SOCIAL_DIALOGUE)
├── CameraDirector (single Camera3D, far = 4500 m, smooth perspective transitions)
├── UiAudioManager (Kenney CC0 UI clicks/toggles + [M] mute)
└── M0Hud (vehicle dropdown, telemetry, toggles, vitals, BAC vignette, Wrenching Inspector, Dale Dialogue)
```

---

## 4. Universal Bolt-On `CarPartResource` Fitment Graph

All swap mechanics are data-driven via `CarPartResource` + typed spec resources (`EngineSpecResource`, `DrivetrainSpecResource`, `BrakeHubSpecResource`, `SuspensionSpecResource`, `TireCompoundResource`, `FitmentWorkaroundResource`) validated by `FitmentValidator.validate_build(...)`:

| Swap Scenario | Validation Rule |
|---|---|
| **B4-20T Turbo into NA Borealis** | Requires `&"clearance:turbo_uppipe"` (turbo crossmember). Accepts sketchy workaround `&"mod:notched_na_crossmember"` (backyard angle-grinder notch) at `0.85x` rigidity + warning. |
| **Sport 5MT `1.1:1` Drop-Gear Trap** | Checks `abs((front_final_drive / transfer_drop_ratio) - rear_final_drive) < 0.03` on AWD builds. Pairing `3.90 / 1.1 = 3.545` with a `3.90` rear triggers `DRIVETRAIN_RATIO_MISMATCH`. Also validates `COMPACT_160` vs `HEAVY_180` axle housings. |
| **5x100 vs 5x114.3 Lug Pattern** | Compares `WHEELS.lug_pattern` against front/rear knuckle `lug_pattern` unless `&"adapter:5x100_to_5x114"` is installed. |
| **Big-4 Brake / 170↔190mm Drum** | Checks wheel diameter & caliper spoke clearance AND rear parking brake drum diameter (`170mm` compact vs `190mm` heavy hub) unless hybrid rotor/adapter shoes are present. |
| **Timberline Lift Struts (`+45mm`)** | Bolts onto compatible chassis with extra travel and emits a non-blocking advisory if `&"spacer:trailing_arm"` is missing. |

**Surfaces (`data/surfaces/`, 7 total):** `dry_asphalt`, `wet_puddle` (asymmetric hydroplaning), `slush_ridge`, `mud_bog`, `packed_snow`, `black_ice`, and `dirt_gravel`.

---

## 5. Real-World Nevada City, CA World (5-Mile Radius)

Centered on **Downtown Broad Street (`39.2616°N, -121.0161°W`, `753.7 m / 2,473 ft`)**:

- **Generator:** `tools/generate_nevada_city.py` (uses `tools/cache/`, which is gitignored).
- **Baked v2 Data (`data/maps/nevada_city/`):**
  - `heightmap.f32`: `2049 × 2049` (`7.8125 m/cell`, `16 km × 16 km` = 5-mile radius, `872.7 m` real relief, `-434.0 m` to `+438.7 m` relative).
  - `forest_mask.u8`: `2049 × 2049` (`0` = road/building cleared, `1` = roadside overhang band, `2` = deep forest).
  - `chunks/c_{cx}_{cz}.json`: `250` active `1 km × 1 km` chunks (`16 × 16` grid) containing **`1,985` OSM roads** and **`2,057` OSM buildings**.
- **Runtime World & v3 Visuals (`src/world/nevada_city_world.gd`):**
  - **Solid buildings:** `_add_outward_tri` / `_add_outward_quad` enforce Godot CW front-face winding so all 4 walls, gables, pitched roofs, and underside eaves render completely, with `-3.5 m` foundation skirts and dark-framed glass window bands across 1–2 stories.
  - **Continuous roads:** Every road vertex samples continuous carved `sample_height(x, z) + 0.28` to eliminate intersection curb steps; double-yellow/white stripes and sloped red-clay shoulders stitch roads cleanly into hillsides.
  - **Linear-space shaders:** Procedural GLSL `ShaderMaterial`s use `srgb_to_lin()` so shader colors match `StandardMaterial3D` shoulders 1:1. Terrain shows Sierra red-clay dirt beneath patchy green grass/moss on flatter slopes, granite cut banks on steep slopes, and snowline above `960 m` real elevation. Asphalt carries subtle red-clay dust.
  - **Dense detailed forest (`29,375` active trees, `0` on roads):** 4 multi-part meshes—ruffled multi-bough **Ponderosa Pines**, feathery cascading **Incense Cedars**, multi-surface **Foothill Oaks / Autumn Maples** (dark branching trunks unaffected by leaf tint + overhanging canopy oriented toward roads), and multi-stem **manzanita/chaparral scrub**—enforcing strict `3×3` clearance checks against `forest_mask.u8`.
  - **Utility infrastructure (`904` active poles):** Wooden utility poles with crossarms and ceramic insulators spaced `~52 m` along paved roads (`trunk`, `primary`, `secondary`, `tertiary`, `residential`), linked by 3 crossed sagging overhead power-line ribbons visible from street and aerial angles.
- **Other World Scenes:** `src/world/test_strip_builder.gd` / `scenes/world/test_strip.tscn` (active proving ground via `[F4]`); `src/world/penn_valley_builder.gd` / `scenes/world/penn_valley.tscn` (earlier greybox prototype, kept as unused reference).

---

## 6. Audio Architecture (`src/audio/`, `assets/audio/`)

- **Bus Layout (`default_bus_layout.tres`):** `Master`, `Engine (-6 dB)`, `TireSurface (-4 dB)`, `SFX (-3 dB)`, `UI (-5 dB)`.
- **Engine Synth (`VehicleAudioController`):** Procedural `AudioStreamGenerator` driven by 10 distinct per-vehicle profiles in `src/audio/vehicle_audio_profile.gd` (firing order, pitch scale, uneven pulse, gear whine, etc.).
- **Foley / SFX / UI (`assets/audio/{surface,sfx,ui}/`):** 40 CC0 `.ogg` clips sourced from Kenney (license preserved in `assets/audio/KENNEY_CC0_LICENSE.txt`). Gated surface/impact playback with no white-noise loops. `[M]` toggles mute via `UiAudioManager`.

---

## 7. Controls & Launchers

### Windows Double-Click Launchers (Repo Root)
- `Play Foothills Wrencher.bat` — launches the game directly with `C:\Tools\Godot\Godot_v4.6.1-stable_win64.exe`.
- `Open in Godot Editor.bat` — opens the project in the Godot 4.6.1 editor.

### Controls

| Key | Action |
|---|---|
| `W/A/S/D` or Arrows | Drive / Steer (Gamepad RT/LT/Left Stick supported) |
| `Space` | Handbrake (auto-unlocks AWD Active Center Lock) |
| `8 / 9 / 0` | Quick switch: Borealis (`AWD`) / Minami (`FWD`) / Sutter (`RWD`) |
| `1 / 2 / 3` | Swap Tires: GripMax Summer / Sierra M+S / Tahoe Frost Winter |
| `4 / 5 / 6` | Swap Diff (adapts to AWD / FWD / RWD layout) |
| `Q / E` | Manual Active Center Lock Down / Up (while driving AWD) |
| `7` | Toggle Stock Struts vs Timberline Lift Struts (`+45mm`) |
| `C` | Cycle Camera: Rally Chase / Cockpit / Hood |
| `F4` | Toggle Map: Nevada City <-> Proving Ground Test Strip |
| `M` | Toggle Audio Mute |
| `G` | Exit / Enter Car (`DRIVING` <-> `ON_FOOT`) |
| `F2` / `F3` | Wrenching Inspector / Talk to Salty Dale |
| `B` / `H` | Quick test: Cold One (`+BAC`, `-$4`) / Coffee (`-BAC`, `-$3`) |
| `V` / `R` / `F` | Toggle 3D Force Vectors / Reset / Flip Upright |

---

## 8. Development & Verification Guide

- **Headless Test Suite (currently `85 passed, 0 failed`):**
  ```powershell
  & "C:\Tools\Godot\godot.cmd" --headless --path . --log-file "$env:TEMP\godot_m0_suite.log" --script res://tests/test_m0_suite.gd
  ```
- **Known Engine & Sandbox Gotchas:**
  1. Always pass `--log-file "$env:TEMP\..."` when running Godot headless inside a restricted sandbox (otherwise `user://logs` creation crashes with signal 11).
  2. Godot 4.6 uses **clockwise (CW)** front-face winding viewed from outside: `(c - a).cross(b - a)` points along the outward normal. Always use `_add_outward_tri` / `_add_outward_quad` for procedural meshes.
  3. Godot 4 `ShaderMaterial` `ALBEDO` expects **linear** RGB, whereas `StandardMaterial3D` converts sRGB automatically. Wrap authored sRGB colors in `pow(max(c, vec3(0.0)), vec3(2.2))` inside GLSL shaders so materials match.
  4. Under **Jolt Physics**, teleporting a `RigidBody3D` requires `PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, tf)` (and zeroing linear/angular velocity), not just setting `global_transform`.
