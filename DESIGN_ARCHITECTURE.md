# Foothills Wrencher — Design & Architecture (M0)

Engine: **Godot 4.6.1** (`Forward+`, **Jolt Physics 3D**, `120 Hz` physics ticks)

## 1. Original Fictional Marque Lineup (100% Brand-Neutral)

All real-world vehicle, part, tire, and retail trademarks have been decoupled in favor of original fictional marques while keeping universal rally & bolt-on car customization physics:

| Key | Archetype | Drivetrain | Weight / CoM Vibe |
|---|---|---|---|
| `[8]` | **Hoshino Borealis '99** | **AWD** (`B4-20T` flat-4 turbo) | Low CoM, balanced rally sedan; Open / Viscous `1.1:1` drop / Active Center Lock (`35:65`) |
| `[9]` | **Minami Compact '96** | **FWD** (`I4-16V` 8,000 rpm NA) | Light front-heavy hatch (`1060 kg`), torque steer tug on uneven traction; Open / Viscous / Helical LSD |
| `[0]` | **Sutter Hauler '94** | **RWD** (`V6-3400` torque) | Tall foothills pickup (`1660 kg`), light empty rear bed, tail-happy power-oversteer; Open / Viscous / 2-Way Clutch LSD |

---

## 2. Unified Multi-Perspective Scene Architecture

Instead of splitting driving, wrenching, drinking, and talking into disconnected scenes that reload and lose state, **everything lives in one continuous 3D world** coordinated by `PlayerModeManager` + `CameraDirector` + `PlayerVitals`:

```text
MainM0 (Node3D)
├── WorldEnvironment / DirectionalLight3D
├── TestStrip (Penn Valley Proving Ground -> expanded into town map in M1+)
│   ├── 6 Surface Zones (Dry, Wet Puddle, Slush Ridge, Mud Bog, Packed Snow, Black Ice)
│   └── SaltyDale (NpcInteractable) + Beer Cooler
├── RallyVehicle (RigidBody3D + 4x ShapeCast3D WheelController, NOT VehicleBody3D)
│   ├── PartAssembly (holds active CarPartResources & runs FitmentValidator)
│   ├── EngineSim (turbo/NA torque curves + 5MT/6MT ratios, driven-wheel RPM)
│   ├── DrivetrainController (AWD / FWD / RWD torque routing + LSD / ACL math)
│   └── WheelFL/FR/RL/RR (suspension + fluid DepthProbe + combined-slip tire math)
├── PlayerController (CharacterBody3D — active when ON_FOOT)
├── PlayerVitals (Hunger, Thirst, Fatigue, BAC Intoxication, Cash, Bills)
├── PlayerModeManager (DRIVING <-> ON_FOOT <-> WRENCHING <-> SOCIAL_DIALOGUE)
├── CameraDirector (single Camera3D smoothly transitioning across perspectives)
└── M0Hud (telemetry, toggles, vitals, BAC vignette, Wrenching Inspector, Dale Dialogue)
```

---

## 3. Universal Bolt-On `CarPartResource` Fitment Graph

All swap mechanics are defined purely in data via `CarPartResource` + typed spec sub-resources (`EngineSpecResource`, `DrivetrainSpecResource`, `BrakeHubSpecResource`, `SuspensionSpecResource`, `TireCompoundResource`, `FitmentWorkaroundResource`) validated by `FitmentValidator.validate_build(...)`:

| Swap Scenario | Validation Rule |
|---|---|
| **B4-20T Turbo into NA Borealis** | Requires `&"clearance:turbo_uppipe"` (turbo crossmember). Accepts sketchy workaround `&"mod:notched_na_crossmember"` (backyard angle-grinder notch) at `0.85x` rigidity + warning. |
| **Sport 5MT `1.1:1` Drop-Gear Trap** | Checks `abs((front_final_drive / transfer_drop_ratio) - rear_final_drive) < 0.03` on AWD builds. Pairing `3.90 / 1.1 = 3.545` with a `3.90` rear triggers `DRIVETRAIN_RATIO_MISMATCH`. Also validates `COMPACT_160` vs `HEAVY_180` axle housings. |
| **5x100 vs 5x114.3 Lug Pattern** | Compares `WHEELS.lug_pattern` against front/rear knuckle `lug_pattern` unless `&"adapter:5x100_to_5x114"` is installed. |
| **Big-4 Brake / 170↔190mm Drum** | Checks wheel diameter & caliper spoke clearance AND rear parking brake drum diameter (`170mm` compact vs `190mm` heavy hub) unless hybrid rotor/adapter shoes are present. |
| **Timberline Lift Struts (`+45mm`)** | Bolts onto compatible chassis with extra travel and emits a non-blocking advisory if `&"spacer:trailing_arm"` is missing. |

---

## 4. Penn Valley, CA (`39.196°N, 121.188°W`) Real-World 3D Map Pipeline

1. **Elevation Heightmap (USGS 3DEP)**: Download a 1m/10m DEM GeoTIFF around Penn Valley Dr / Pleasant Valley Rd / Spenceville Rd / Hwy 20 -> convert to 16-bit grayscale heightmap PNG -> import into Godot Terrain3D or chunked mesh.
2. **Streets & Building Shells (OpenStreetMap -> Blender -> Godot)**: Import road splines and building footprints via **Blender + Blosm**, align onto terrain, export `.glb` into `res://assets/world/penn_valley/`.
3. **Gameplay Dressing (M1+)**: Player's Foothills Garage (hoist, magnetic parts tray, Lost-and-Found shop bin, bills mailbox), Penn Valley Saloon (gambling, regulars, job board), Auto Parts & Tire Shop, customer driveways, and the Hwy 20 climb from rain to snow/ice.

---

## 5. M0 Controls Reference

| Key | Action |
|---|---|
| `W/A/S/D` or Arrows | Drive / Steer (Gamepad RT/LT/Left Stick supported) |
| `Space` | Handbrake (auto-unlocks AWD Active Center Lock!) |
| `8 / 9 / 0` | Switch Vehicle: Borealis (`AWD`) / Minami (`FWD`) / Sutter (`RWD`) |
| `1 / 2 / 3` | Swap Tires: GripMax Summer / Sierra M+S / Tahoe Frost Winter |
| `4 / 5 / 6` | Swap Diff (adapts to AWD / FWD / RWD layout) |
| `Q / E` | Manual Active Center Lock Down / Up (while driving AWD) |
| `7` | Toggle Stock Struts vs Timberline Lift Struts (`+45mm`) |
| `C` | Cycle Camera: Rally Chase / Cockpit / Hood |
| `G` | Exit / Enter Car (`DRIVING` <-> `ON_FOOT`) |
| `F2` / `F3` | Wrenching Inspector / Talk to Salty Dale |
| `B` / `H` | Quick test: Cold One (`+BAC`, `-$4`) / Coffee (`-BAC`, `-$3`) |
| `V` / `R` / `F` | Toggle 3D Force Vectors / Reset / Flip Upright |
