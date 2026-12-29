#!/usr/bin/env python3
"""
Foothills Wrencher — Real-World Nevada City, CA Terrain, Roads & Buildings Pipeline (v2)
Center: Downtown Nevada City, CA (39.2616, -121.0161)
Coverage: 5-mile radius (16,000 m x 16,000 m) split into a 16x16 chunk grid (1,000 m chunks).
Grid: 2049 x 2049 (7.8125 m cell spacing) with carved road shelves, smooth longitudinal grades,
      and a forest clearance mask (0=blocked road/building, 1=roadside overhang, 2=deep forest).

Usage (run with Blender's bundled Python which includes numpy):
  "C:/Program Files/Blender Foundation/Blender 5.3/5.3/python/bin/python.exe" tools/generate_nevada_city.py --fetch
  "C:/Program Files/Blender Foundation/Blender 5.3/5.3/python/bin/python.exe" tools/generate_nevada_city.py --bake
"""

import argparse
import json
import math
import struct
import urllib.parse
import urllib.request
import zlib
from collections import defaultdict
from pathlib import Path

import numpy as np

ORIGIN_LAT = 39.2616
ORIGIN_LON = -121.0161
HALF_EXTENT_M = 8000.0        # 16,000 m x 16,000 m (~5-mile radius)
GRID_SIZE = 2049              # 16 * 128 + 1 => 7.8125 m per cell
CHUNKS_PER_AXIS = 16          # 16 x 16 chunks
CHUNK_CELLS = 128             # 129 x 129 height samples per chunk
CHUNK_SIZE_M = (HALF_EXTENT_M * 2.0) / CHUNKS_PER_AXIS  # 1000.0 m
CELL_SIZE_M = (HALF_EXTENT_M * 2.0) / (GRID_SIZE - 1)   # 7.8125 m
ZOOM = 13
SNOW_ELEV_REAL_M = 960.0      # ~3,150 ft => upper foothill snow pass
BUILDING_RADIUS_M = 3200.0

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / "tools" / "cache" / "nevada_city"
TILES_DIR = CACHE_DIR / "tiles"
OUT_DIR = ROOT / "data" / "maps" / "nevada_city"
OUT_CHUNKS = OUT_DIR / "chunks"

METERS_PER_DEG_LAT = 111020.0
METERS_PER_DEG_LON = 111320.0 * math.cos(math.radians(ORIGIN_LAT))

OVERPASS_URLS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://lz4.overpass-api.de/api/interpreter",
]

HIGHWAY_WIDTHS = {
    "motorway": 12.0,
    "trunk": 11.2,
    "primary": 10.2,
    "secondary": 9.4,
    "tertiary": 8.4,
    "unclassified": 7.6,
    "residential": 7.4,
    "service": 5.5,
    "track": 6.2,
}


def latlon_to_local(lat: float, lon: float) -> tuple[float, float]:
    x = (lon - ORIGIN_LON) * METERS_PER_DEG_LON
    z = -(lat - ORIGIN_LAT) * METERS_PER_DEG_LAT
    return x, z


def local_to_latlon(x: float, z: float) -> tuple[float, float]:
    lat = ORIGIN_LAT - z / METERS_PER_DEG_LAT
    lon = ORIGIN_LON + x / METERS_PER_DEG_LON
    return lat, lon


def latlon_to_tile_xy(lat: float, lon: float, z: int) -> tuple[float, float]:
    n = 2.0 ** z
    xt = (lon + 180.0) / 360.0 * n
    lat_r = math.radians(lat)
    yt = (1.0 - math.log(math.tan(lat_r) + 1.0 / math.cos(lat_r)) / math.pi) / 2.0 * n
    return xt, yt


def http_get_bytes(url: str, timeout: int = 45) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "FoothillsWrencherMapBuilder/2.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def overpass_query(ql: str, out_path: Path) -> None:
    data = urllib.parse.urlencode({"data": ql}).encode("utf-8")
    last_err = None
    for url in OVERPASS_URLS:
        print(f"  Querying Overpass: {url} ...")
        try:
            req = urllib.request.Request(
                url,
                data=data,
                headers={"User-Agent": "FoothillsWrencherMapBuilder/2.0"},
            )
            with urllib.request.urlopen(req, timeout=90) as resp:
                raw = resp.read()
            parsed = json.loads(raw.decode("utf-8"))
            elems = parsed.get("elements", [])
            out_path.write_bytes(raw)
            print(f"  Saved {out_path.name}: {len(elems)} elements ({len(raw) / 1024.0:.1f} KB)")
            return
        except Exception as exc:
            print(f"  [WARN] Mirror failed: {exc}")
            last_err = exc
    raise RuntimeError(f"All Overpass mirrors failed for {out_path.name}: {last_err}")


def fetch_all() -> None:
    TILES_DIR.mkdir(parents=True, exist_ok=True)
    south, west = local_to_latlon(-HALF_EXTENT_M - 300.0, HALF_EXTENT_M + 300.0)
    north, east = local_to_latlon(HALF_EXTENT_M + 300.0, -HALF_EXTENT_M - 300.0)

    x0_f, y0_f = latlon_to_tile_xy(north, west, ZOOM)
    x1_f, y1_f = latlon_to_tile_xy(south, east, ZOOM)
    x_min, x_max = int(math.floor(x0_f)), int(math.floor(x1_f))
    y_min, y_max = int(math.floor(y0_f)), int(math.floor(y1_f))
    total = (x_max - x_min + 1) * (y_max - y_min + 1)
    print(f"[FETCH] Downloading {total} Terrarium z={ZOOM} elevation tiles...")
    for tx in range(x_min, x_max + 1):
        for ty in range(y_min, y_max + 1):
            tpath = TILES_DIR / f"{ZOOM}_{tx}_{ty}.png"
            if tpath.exists() and tpath.stat().st_size > 100:
                continue
            url = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{ZOOM}/{tx}/{ty}.png"
            tpath.write_bytes(http_get_bytes(url))

    roads_path = CACHE_DIR / "roads.json"
    if not roads_path.exists():
        ql_roads = f"""
[out:json][timeout:60];
way["highway"~"^(motorway|trunk|primary|secondary|tertiary|residential|unclassified|track)$"]({south:.6f},{west:.6f},{north:.6f},{east:.6f});
out geom tags;
"""
        overpass_query(ql_roads, roads_path)

    bld_path = CACHE_DIR / "buildings.json"
    if not bld_path.exists():
        bs, bw = local_to_latlon(-BUILDING_RADIUS_M, BUILDING_RADIUS_M)
        bn, be = local_to_latlon(BUILDING_RADIUS_M, -BUILDING_RADIUS_M)
        ql_bld = f"""
[out:json][timeout:60];
way["building"]({bs:.6f},{bw:.6f},{bn:.6f},{be:.6f});
out geom tags;
"""
        overpass_query(ql_bld, bld_path)


def decode_png_rgb(path: Path) -> np.ndarray:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a valid PNG: {path}")
    pos = 8
    width = height = bit_depth = color_type = 0
    idat = bytearray()
    while pos < len(data):
        length, ctype = struct.unpack(">I4s", data[pos : pos + 8])
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, comp, flt, interlace = struct.unpack(">IIBBBBB", chunk)
            if bit_depth != 8 or interlace != 0:
                raise ValueError(f"Unsupported PNG format in {path}")
        elif ctype == b"IDAT":
            idat.extend(chunk)
        elif ctype == b"IEND":
            break

    channels = 3 if color_type == 2 else (4 if color_type == 6 else 1)
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    out = np.zeros((height, stride), dtype=np.uint8)
    idx = 0
    for y in range(height):
        ftype = raw[idx]
        idx += 1
        row = np.frombuffer(raw, dtype=np.uint8, count=stride, offset=idx).copy()
        idx += stride
        prev = out[y - 1] if y > 0 else np.zeros(stride, dtype=np.uint8)
        if ftype == 1:
            for c in range(channels, stride):
                row[c] = (int(row[c]) + int(row[c - channels])) & 0xFF
        elif ftype == 2:
            row = ((row.astype(np.uint16) + prev.astype(np.uint16)) & 0xFF).astype(np.uint8)
        elif ftype == 3:
            for c in range(stride):
                left = int(row[c - channels]) if c >= channels else 0
                row[c] = (int(row[c]) + ((left + int(prev[c])) >> 1)) & 0xFF
        elif ftype == 4:
            for c in range(stride):
                a = int(row[c - channels]) if c >= channels else 0
                b = int(prev[c])
                cc = int(prev[c - channels]) if c >= channels else 0
                p = a + b - cc
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - cc)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else cc)
                row[c] = (int(row[c]) + pr) & 0xFF
        out[y] = row
    return out.reshape((height, width, channels))[:, :, :3]


def build_heightmap_from_tiles() -> tuple[np.ndarray, float]:
    tile_files = sorted(TILES_DIR.glob(f"{ZOOM}_*_*.png"))
    if not tile_files:
        raise RuntimeError(f"No elevation tiles found in {TILES_DIR}. Run --fetch first.")
    coords = []
    for tf in tile_files:
        _, tx, ty = tf.stem.split("_")
        coords.append((int(tx), int(ty)))
    tx_min = min(c[0] for c in coords)
    tx_max = max(c[0] for c in coords)
    ty_min = min(c[1] for c in coords)
    ty_max = max(c[1] for c in coords)

    mosaic = np.zeros(((ty_max - ty_min + 1) * 256, (tx_max - tx_min + 1) * 256), dtype=np.float32)
    print(f"[BAKE] Decoding {len(tile_files)} Terrarium tiles into {mosaic.shape[1]}x{mosaic.shape[0]} mosaic...")
    for tx, ty in coords:
        rgb = decode_png_rgb(TILES_DIR / f"{ZOOM}_{tx}_{ty}.png").astype(np.float32)
        elev = (rgb[:, :, 0] * 256.0 + rgb[:, :, 1] + rgb[:, :, 2] / 256.0) - 32768.0
        ox = (tx - tx_min) * 256
        oy = (ty - ty_min) * 256
        mosaic[oy : oy + 256, ox : ox + 256] = elev

    xs = np.linspace(-HALF_EXTENT_M, HALF_EXTENT_M, GRID_SIZE, dtype=np.float64)
    zs = np.linspace(-HALF_EXTENT_M, HALF_EXTENT_M, GRID_SIZE, dtype=np.float64)
    n = 2.0 ** ZOOM

    lons = ORIGIN_LON + xs / METERS_PER_DEG_LON
    pxs = np.clip(((lons + 180.0) / 360.0 * n - tx_min) * 256.0 - 0.5, 0.0, mosaic.shape[1] - 1.001)
    lats = ORIGIN_LAT - zs / METERS_PER_DEG_LAT
    lat_r = np.radians(lats)
    pys = np.clip(((1.0 - np.log(np.tan(lat_r) + 1.0 / np.cos(lat_r)) / math.pi) / 2.0 * n - ty_min) * 256.0 - 0.5, 0.0, mosaic.shape[0] - 1.001)

    ix0 = np.floor(pxs).astype(np.int32)
    iy0 = np.floor(pys).astype(np.int32)
    fx = (pxs - ix0).astype(np.float32)[None, :]
    fy = (pys - iy0).astype(np.float32)[:, None]

    elev_grid = (
        mosaic[np.ix_(iy0, ix0)] * (1.0 - fx) * (1.0 - fy)
        + mosaic[np.ix_(iy0, ix0 + 1)] * fx * (1.0 - fy)
        + mosaic[np.ix_(iy0 + 1, ix0)] * (1.0 - fx) * fy
        + mosaic[np.ix_(iy0 + 1, ix0 + 1)] * fx * fy
    ).astype(np.float32)

    origin_elev = float(elev_grid[GRID_SIZE // 2, GRID_SIZE // 2])
    print(
        f"[BAKE] Real elevation range: {float(elev_grid.min()):.1f}m .. {float(elev_grid.max()):.1f}m "
        f"(relief {float(elev_grid.max() - elev_grid.min()):.1f}m, origin {origin_elev:.1f}m / {origin_elev * 3.28084:.0f} ft)"
    )
    return elev_grid, origin_elev


def sample_height(grid: np.ndarray, x: float, z: float) -> float:
    gx = max(0.0, min(GRID_SIZE - 1.001, (x + HALF_EXTENT_M) / CELL_SIZE_M))
    gz = max(0.0, min(GRID_SIZE - 1.001, (z + HALF_EXTENT_M) / CELL_SIZE_M))
    ix, iz = int(gx), int(gz)
    fx, fz = gx - ix, gz - iz
    return float(
        grid[iz, ix] * (1 - fx) * (1 - fz)
        + grid[iz, ix + 1] * fx * (1 - fz)
        + grid[iz + 1, ix] * (1 - fx) * fz
        + grid[iz + 1, ix + 1] * fx * fz
    )


def resample_polyline(pts: list[tuple[float, float]], step: float = 8.0) -> list[tuple[float, float]]:
    if len(pts) < 2:
        return pts
    out = [pts[0]]
    for i in range(len(pts) - 1):
        ax, az = pts[i]
        bx, bz = pts[i + 1]
        dx, dz = bx - ax, bz - az
        dist = math.hypot(dx, dz)
        if dist < 0.5:
            continue
        segs = max(1, int(math.ceil(dist / step)))
        for s in range(1, segs + 1):
            t = s / segs
            out.append((ax + dx * t, az + dz * t))
    return out


def carve_roads_and_build_mask(
    elev_rel: np.ndarray,
    roads: list[dict],
    buildings: list[dict],
) -> np.ndarray:
    """
    1. Smooth each road's longitudinal grade profile and store exact `pts_3d` ([x, smooth_y, z]).
    2. 100% carve terrain cells inside `half_w + 3.6m` strictly down to `smooth_y - 0.16m`
       so terrain NEVER pokes through roads and roads NEVER float above hillsides!
    3. Blend cut banks / embankments smoothly out to `half_w + 22.0m`.
    4. Rasterize `forest_mask.u8`: 0=blocked (road +3.2m or building +3.8m),
       1=roadside overhang band (half_w+3.2..half_w+11.5m), 2=deep forest hillside.
    """
    print(f"[BAKE] Carving road shelves & building forest mask across {GRID_SIZE}x{GRID_SIZE} grid...")
    # Precompute smooth_y for every road first
    for r in roads:
        pts = r["pts"]
        raw_ys = [sample_height(elev_rel, p[0], p[1]) for p in pts]
        smooth_ys = []
        win = 2
        for i in range(len(raw_ys)):
            lo = max(0, i - win)
            hi = min(len(raw_ys), i + win + 1)
            smooth_ys.append(sum(raw_ys[lo:hi]) / (hi - lo))
        r["pts_3d"] = [[round(p[0], 2), round(sy, 2), round(p[1], 2)] for p, sy in zip(pts, smooth_ys)]

    min_dist = np.full((GRID_SIZE, GRID_SIZE), 1e6, dtype=np.float32)
    min_hw = np.full((GRID_SIZE, GRID_SIZE), 4.0, dtype=np.float32)
    target_h = np.zeros((GRID_SIZE, GRID_SIZE), dtype=np.float32)
    shelf_h_acc = np.zeros((GRID_SIZE, GRID_SIZE), dtype=np.float64)
    shelf_w_acc = np.zeros((GRID_SIZE, GRID_SIZE), dtype=np.float64)

    # Vectorized-per-segment carving using compact bounding boxes
    for r in roads:
        pts3 = r["pts_3d"]
        hw = r["width"] * 0.5
        inner_r = hw + 3.6
        outer_r = hw + 22.0
        for p in pts3:
            px, py, pz = p[0], p[1], p[2]
            gx_c = int(round((px + HALF_EXTENT_M) / CELL_SIZE_M))
            gz_c = int(round((pz + HALF_EXTENT_M) / CELL_SIZE_M))
            rad = int(math.ceil(outer_r / CELL_SIZE_M))
            ix0 = max(0, gx_c - rad)
            ix1 = min(GRID_SIZE, gx_c + rad + 1)
            iz0 = max(0, gz_c - rad)
            iz1 = min(GRID_SIZE, gz_c + rad + 1)
            if ix0 >= ix1 or iz0 >= iz1:
                continue

            wx = -HALF_EXTENT_M + np.arange(ix0, ix1, dtype=np.float32) * CELL_SIZE_M
            wz = -HALF_EXTENT_M + np.arange(iz0, iz1, dtype=np.float32) * CELL_SIZE_M
            dx = wx[None, :] - px
            dz = wz[:, None] - pz
            d = np.sqrt(dx * dx + dz * dz)

            # Track nearest road distance for exact forest clearance & shelf
            sub_d = min_dist[iz0:iz1, ix0:ix1]
            closer = d < sub_d
            if np.any(closer):
                sub_d[closer] = d[closer]
                min_hw[iz0:iz1, ix0:ix1][closer] = hw
                target_h[iz0:iz1, ix0:ix1][closer] = py - 0.16

            # Weighted smooth shelf blend
            in_outer = d < outer_r
            if np.any(in_outer):
                t = np.clip((outer_r - d[in_outer]) / (outer_r - inner_r), 0.0, 1.0)
                w = t * t * (3.0 - 2.0 * t)
                shelf_h_acc[iz0:iz1, ix0:ix1][in_outer] += (py - 0.16) * w
                shelf_w_acc[iz0:iz1, ix0:ix1][in_outer] += w

    # Apply embankment blend smoothly where road influence exists
    has_inf = shelf_w_acc > 0.001
    avg_shelf = np.zeros_like(elev_rel)
    avg_shelf[has_inf] = (shelf_h_acc[has_inf] / shelf_w_acc[has_inf]).astype(np.float32)

    inner_edge = min_hw + 3.6
    outer_edge = min_hw + 22.0
    blend = np.clip((outer_edge - min_dist) / np.maximum(outer_edge - inner_edge, 1.0), 0.0, 1.0)
    blend = blend * blend * (3.0 - 2.0 * blend)
    elev_rel[has_inf] = elev_rel[has_inf] * (1.0 - blend[has_inf]) + avg_shelf[has_inf] * blend[has_inf]

    # Guarantee roadbed cells strictly sit below smooth_y so terrain NEVER pokes through!
    on_shelf = min_dist <= (min_hw + 3.6)
    elev_rel[on_shelf] = np.minimum(elev_rel[on_shelf], target_h[on_shelf])

    # Build forest_mask.u8: 2=deep forest, 1=roadside overhang, 0=blocked
    forest_mask = np.full((GRID_SIZE, GRID_SIZE), 2, dtype=np.uint8)
    roadside_band = (min_dist >= (min_hw + 3.2)) & (min_dist <= (min_hw + 12.5))
    forest_mask[roadside_band] = 1
    road_blocked = min_dist < (min_hw + 3.2)
    forest_mask[road_blocked] = 0

    # Block every building footprint + 3.8m margin
    for b in buildings:
        bx, bz = b["cx"], b["cz"]
        hw = b["w"] * 0.5 + 3.8
        hd = b["d"] * 0.5 + 3.8
        ix0 = max(0, int(math.floor((bx - hw + HALF_EXTENT_M) / CELL_SIZE_M)))
        ix1 = min(GRID_SIZE, int(math.ceil((bx + hw + HALF_EXTENT_M) / CELL_SIZE_M)) + 1)
        iz0 = max(0, int(math.floor((bz - hd + HALF_EXTENT_M) / CELL_SIZE_M)))
        iz1 = min(GRID_SIZE, int(math.ceil((bz + hd + HALF_EXTENT_M) / CELL_SIZE_M)) + 1)
        forest_mask[iz0:iz1, ix0:ix1] = 0

    pct_blocked = float(np.mean(forest_mask == 0) * 100.0)
    pct_edge = float(np.mean(forest_mask == 1) * 100.0)
    pct_deep = float(np.mean(forest_mask == 2) * 100.0)
    print(f"[BAKE] Forest mask ready: blocked={pct_blocked:.1f}%  roadside={pct_edge:.1f}%  deep_forest={pct_deep:.1f}%")
    return forest_mask


def bake_all() -> None:
    OUT_CHUNKS.mkdir(parents=True, exist_ok=True)
    elev_real, origin_elev = build_heightmap_from_tiles()
    elev_rel = (elev_real - origin_elev).astype(np.float32)

    raw_roads = json.loads((CACHE_DIR / "roads.json").read_text(encoding="utf-8"))
    roads = []
    for elem in raw_roads.get("elements", []):
        if elem.get("type") != "way":
            continue
        geom = elem.get("geometry", [])
        if len(geom) < 2:
            continue
        tags = elem.get("tags", {})
        hw = tags.get("highway", "residential")
        width = HIGHWAY_WIDTHS.get(hw, 7.6)
        surf_tag = tags.get("surface", "").lower()
        name = tags.get("name", "")
        pts_raw = []
        for g in geom:
            x, z = latlon_to_local(g["lat"], g["lon"])
            if -HALF_EXTENT_M - 50 <= x <= HALF_EXTENT_M + 50 and -HALF_EXTENT_M - 50 <= z <= HALF_EXTENT_M + 50:
                pts_raw.append((round(x, 2), round(z, 2)))
        if len(pts_raw) < 2:
            continue
        pts = resample_polyline(pts_raw, 8.0)
        avg_real_elev = sum(sample_height(elev_real, p[0], p[1]) for p in pts) / len(pts)
        if avg_real_elev >= SNOW_ELEV_REAL_M:
            surface = "snow"
        elif hw == "track" or surf_tag in ("unpaved", "gravel", "dirt", "ground", "fine_gravel", "compacted", "earth"):
            surface = "dirt"
        else:
            surface = "asphalt"
        roads.append({
            "name": name,
            "hw": hw,
            "surface": surface,
            "width": width,
            "pts": pts,
        })

    raw_bld = json.loads((CACHE_DIR / "buildings.json").read_text(encoding="utf-8"))
    buildings = []
    for elem in raw_bld.get("elements", []):
        if elem.get("type") != "way":
            continue
        geom = elem.get("geometry", [])
        if len(geom) < 3:
            continue
        tags = elem.get("tags", {})
        ring = []
        for g in geom:
            x, z = latlon_to_local(g["lat"], g["lon"])
            if -HALF_EXTENT_M <= x <= HALF_EXTENT_M and -HALF_EXTENT_M <= z <= HALF_EXTENT_M:
                ring.append((x, z))
        if len(ring) < 3:
            continue
        if math.hypot(ring[0][0] - ring[-1][0], ring[0][1] - ring[-1][1]) < 0.2:
            ring.pop()
        if len(ring) < 3:
            continue
        xs = [p[0] for p in ring]
        zs = [p[1] for p in ring]
        cx = sum(xs) / len(xs)
        cz = sum(zs) / len(zs)
        levels_str = tags.get("building:levels", "")
        try:
            levels = float(levels_str)
            h = max(3.8, min(14.0, levels * 3.4))
        except ValueError:
            b_kind = tags.get("building", "yes")
            h = 7.4 if b_kind in ("commercial", "retail", "public") else 5.2
        buildings.append({
            "cx": round(cx, 2),
            "cz": round(cz, 2),
            "w": round(max(4.5, min(38.0, max(xs) - min(xs))), 2),
            "d": round(max(4.5, min(38.0, max(zs) - min(zs))), 2),
            "h": round(h, 2),
            "name": tags.get("name", ""),
            "kind": tags.get("building", "yes"),
        })

    forest_mask = carve_roads_and_build_mask(elev_rel, roads, buildings)

    # Refresh building base elevations after carving
    for b in buildings:
        b["y"] = round(sample_height(elev_rel, b["cx"], b["cz"]), 2)

    # Choose cleanest downtown spawn point on Broad Street using exact smooth_y
    best_spawn = (0.0, 0.0, 0.0, 0.0, "Broad Street")
    best_dist = 1e9
    for r in roads:
        if r["surface"] != "asphalt":
            continue
        is_broad = "broad" in r["name"].lower()
        pts3 = r["pts_3d"]
        for i in range(len(pts3) - 1):
            ax, ay, az = pts3[i]
            bx, _, bz = pts3[i + 1]
            d = math.hypot(ax, az)
            score = d * (0.25 if is_broad else 1.0)
            if score < best_dist:
                best_dist = score
                yaw = math.atan2(-(bx - ax), -(bz - az))
                best_spawn = (ax, ay, az, yaw, r["name"] or "Downtown Rd")

    # Write heightmap.f32 and forest_mask.u8
    hm_path = OUT_DIR / "heightmap.f32"
    elev_rel.tofile(hm_path)
    fm_path = OUT_DIR / "forest_mask.u8"
    forest_mask.tofile(fm_path)

    # Partition roads (preserving exact baked smooth_y!) & buildings into 16x16 chunks
    chunk_roads = defaultdict(list)
    for r in roads:
        pts3 = r["pts_3d"]
        cur_key = None
        cur_pts = []
        for p in pts3:
            px, py, pz = p[0], p[1], p[2]
            cx = max(0, min(CHUNKS_PER_AXIS - 1, int((px + HALF_EXTENT_M) // CHUNK_SIZE_M)))
            cz = max(0, min(CHUNKS_PER_AXIS - 1, int((pz + HALF_EXTENT_M) // CHUNK_SIZE_M)))
            key = (cx, cz)
            if cur_key is None:
                cur_key = key
                cur_pts = [p]
            elif key == cur_key:
                cur_pts.append(p)
            else:
                cur_pts.append(p)
                if len(cur_pts) >= 2:
                    chunk_roads[cur_key].append({
                        "name": r["name"],
                        "hw": r["hw"],
                        "surface": r["surface"],
                        "width": r["width"],
                        "pts": cur_pts,
                    })
                cur_key = key
                cur_pts = [p]
        if cur_key is not None and len(cur_pts) >= 2:
            chunk_roads[cur_key].append({
                "name": r["name"],
                "hw": r["hw"],
                "surface": r["surface"],
                "width": r["width"],
                "pts": cur_pts,
            })

    chunk_blds = defaultdict(list)
    for b in buildings:
        cx = max(0, min(CHUNKS_PER_AXIS - 1, int((b["cx"] + HALF_EXTENT_M) // CHUNK_SIZE_M)))
        cz = max(0, min(CHUNKS_PER_AXIS - 1, int((b["cz"] + HALF_EXTENT_M) // CHUNK_SIZE_M)))
        chunk_blds[(cx, cz)].append(b)

    for old_f in OUT_CHUNKS.glob("c_*.json"):
        old_f.unlink()

    all_keys = sorted(set(chunk_roads.keys()) | set(chunk_blds.keys()))
    for (cx, cz) in all_keys:
        cpath = OUT_CHUNKS / f"c_{cx}_{cz}.json"
        payload = {
            "roads": chunk_roads.get((cx, cz), []),
            "buildings": chunk_blds.get((cx, cz), []),
        }
        cpath.write_text(json.dumps(payload, separators=(",", ":")), encoding="utf-8")

    manifest = {
        "name": "Nevada City, CA (5-Mile Radius, v2)",
        "origin_lat": ORIGIN_LAT,
        "origin_lon": ORIGIN_LON,
        "origin_elev_m": round(origin_elev, 2),
        "half_extent_m": HALF_EXTENT_M,
        "grid_size": GRID_SIZE,
        "cell_size_m": CELL_SIZE_M,
        "chunks_per_axis": CHUNKS_PER_AXIS,
        "chunk_cells": CHUNK_CELLS,
        "chunk_size_m": CHUNK_SIZE_M,
        "snow_elev_real_m": SNOW_ELEV_REAL_M,
        "min_elev_rel_m": round(float(elev_rel.min()), 2),
        "max_elev_rel_m": round(float(elev_rel.max()), 2),
        "relief_m": round(float(elev_rel.max() - elev_rel.min()), 2),
        "road_count": len(roads),
        "building_count": len(buildings),
        "non_empty_chunks": len(all_keys),
        "spawn": {
            "x": round(best_spawn[0], 2),
            "y": round(best_spawn[1] + 0.72, 2),
            "z": round(best_spawn[2], 2),
            "yaw": round(best_spawn[3], 4),
            "road_name": best_spawn[4],
        },
    }
    (OUT_DIR / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"[BAKE] DONE! v2 exported to {OUT_DIR}")
    print(f"  Heightmap: {hm_path.stat().st_size / 1024 / 1024:.2f} MB ({GRID_SIZE}x{GRID_SIZE})")
    print(f"  ForestMask: {fm_path.stat().st_size / 1024 / 1024:.2f} MB ({GRID_SIZE}x{GRID_SIZE})")
    print(f"  Roads: {len(roads)}  |  Buildings: {len(buildings)}  |  Chunks: {len(all_keys)}")
    print(f"  Spawn: ({manifest['spawn']['x']}, {manifest['spawn']['y']}, {manifest['spawn']['z']}) on '{manifest['spawn']['road_name']}'")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--fetch", action="store_true")
    parser.add_argument("--bake", action="store_true")
    args = parser.parse_args()
    if args.fetch:
        fetch_all()
    if args.bake:
        bake_all()
    if not args.fetch and not args.bake:
        parser.print_help()


if __name__ == "__main__":
    main()
