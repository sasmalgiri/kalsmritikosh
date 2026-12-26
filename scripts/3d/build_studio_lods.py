#!/usr/bin/env python3
"""Owner 2026-12-17 (Kalsmritikosh_Adaptive_3D_Agent.md §4): the deterministic offline generation of the three lower
detail levels of the seven studio meshes, and the app's resource set.

Input: the kit's Packed/ (schema 1, LOD0 only; verify it first with the kit's `python3 Tools/build_studio.py --verify`).
Output (default SyncCore/SpatialMapUI/StudioMeshes/): <Asset>.lod<N>.vertices / .indices for N = 0…3 and
spatial-studio-manifest.json listing every level with its counts, material groups and SHA-256 digests.

Method — vertex clustering inside each material group (so material boundaries are kept exactly): positions are snapped
to a cubic grid; each cell's representative is the mean position and the normalised mean normal of the group's vertices
in it; triangles whose three corners fall into fewer than three cells are dropped; duplicates removed. One grid size per
asset and level is chosen by bisection as the finest grid whose triangle total is within the level's budget:
  LOD1 ≤ 8,000 (aim ≥ 3,000)   LOD2 ≤ 2,000 (aim ≥ 500)   LOD3 ≤ 300 (aim ≥ 64)
Everything is in sorted order with fixed iteration counts: the same input always gives the same bytes.
Vertex layout (28 bytes, little-endian): position xyz, normal xyz (Float32), UInt32 part — ALWAYS 0 (the shader reads
instances[iid + part]; a material ID there would draw and pick another record). Indices: UInt32, global to the asset.

Usage:  python3 scripts/3d/build_studio_lods.py --kit /path/to/kit [--output DIR] [--verify]
"""
from pathlib import Path
from hashlib import sha256
import argparse, json, math, struct

VERTEX = struct.Struct('<6fI')
BUDGET = {1: (3000, 8000), 2: (500, 2000), 3: (64, 300)}
ROOT = Path(__file__).resolve().parents[2]


def require(cond, message):
    if not cond:
        raise ValueError(message)


def read_lod0(kit, asset):
    vb = (kit / 'Packed' / (asset['id'] + '.vertices')).read_bytes()
    ib = (kit / 'Packed' / (asset['id'] + '.indices')).read_bytes()
    require(sha256(vb).hexdigest() == asset['vertexSHA256'] and sha256(ib).hexdigest() == asset['indexSHA256'], 'digest: ' + asset['id'])
    verts = [VERTEX.unpack_from(vb, i * 28) for i in range(len(vb) // 28)]
    idx = list(struct.unpack('<%dI' % (len(ib) // 4), ib))
    require(all(v[6] == 0 for v in verts), 'part must be 0: ' + asset['id'])
    return verts, idx


def cluster(verts, idx, groups, cell):
    """All groups clustered on one grid; returns (vertices, indices, groups)."""
    out_v, out_i, out_g = [], [], []
    for g in groups:
        tris = idx[g['firstIndex']:g['firstIndex'] + g['indexCount']]
        used = sorted(set(tris))
        cells = {}
        for v in used:
            x, y, z, nx, ny, nz, _ = verts[v]
            key = (math.floor(x / cell), math.floor(y / cell), math.floor(z / cell))
            cells.setdefault(key, []).append(v)
        rep = {}
        base = len(out_v)
        for n, key in enumerate(sorted(cells)):
            members = cells[key]
            px = sum(verts[m][0] for m in members) / len(members)
            py = sum(verts[m][1] for m in members) / len(members)
            pz = sum(verts[m][2] for m in members) / len(members)
            nx = sum(verts[m][3] for m in members)
            ny = sum(verts[m][4] for m in members)
            nz = sum(verts[m][5] for m in members)
            ln = math.sqrt(nx * nx + ny * ny + nz * nz)
            if ln < 1e-9:
                nx, ny, nz, ln = verts[members[0]][3], verts[members[0]][4], verts[members[0]][5], 1.0
            out_v.append((px, py, pz, nx / ln, ny / ln, nz / ln, 0))
            for m in members:
                rep[m] = base + n
        first = len(out_i)
        seen = set()
        for t in range(0, len(tris), 3):
            a, b, c = rep[tris[t]], rep[tris[t + 1]], rep[tris[t + 2]]
            if a == b or b == c or a == c:
                continue
            k = (a, b, c)
            r = min(k, (b, c, a), (c, a, b))   # the same triangle with the same winding, however it starts
            if r in seen:
                continue
            seen.add(r)
            out_i.extend(k)
        count = len(out_i) - first
        if count == 0:
            continue    # a material too small for this level disappears whole (never a broken fragment)
        out_g.append(dict(group=g['group'], material=g['material'], linearRGBA=g['linearRGBA'], metallic=g['metallic'],
                          roughness=g['roughness'], firstIndex=first, indexCount=count))
    # Drop vertices no triangle uses (a group emptied at this level), keeping order.
    used = sorted(set(out_i))
    remap = {o: n for n, o in enumerate(used)}
    return [out_v[o] for o in used], [remap[i] for i in out_i], out_g


def level(verts, idx, groups, radius, lod):
    lo_t, hi_t = BUDGET[lod]
    lo, hi = radius / 400.0, radius * 1.2     # fine → coarse cell sizes
    best = None
    for _ in range(40):                       # fixed iterations: deterministic
        mid = math.sqrt(lo * hi)
        v, i, g = cluster(verts, idx, groups, mid)
        tris = len(i) // 3
        if tris <= hi_t:
            best = (v, i, g, mid)
            hi = mid                          # within budget: try finer
        else:
            lo = mid
    require(best is not None, 'no grid meets the budget')
    v, i, g, cell = best
    require(len(i) // 3 <= hi_t and len(i) > 0, 'budget')
    return v, i, g, cell


def pack(v, i):
    vb = bytearray()
    for x in v:
        require(all(math.isfinite(c) for c in x[:6]), 'non-finite')
        vb.extend(VERTEX.pack(*x))
    ib = struct.pack('<%dI' % len(i), *i)
    return bytes(vb), ib


def products(kit):
    manifest = json.loads((kit / 'Packed' / 'manifest.json').read_text())
    require(manifest['schema'] == 1 and manifest['vertexStride'] == 28 and manifest['indexStride'] == 4, 'kit schema')
    files, entries = {}, []
    for a in sorted(manifest['assets'], key=lambda a: a['id']):
        verts, idx = read_lod0(kit, a)
        groups = [dict(group=g['group'], material=g['material'], linearRGBA=g['linearRGBA'], metallic=g['metallic'],
                       roughness=g['roughness'], firstIndex=g['firstIndex'], indexCount=g['indexCount']) for g in a['groups']]
        levels = [(0, verts, idx, groups, 0.0)]
        for lod in (1, 2, 3):
            v, i, g, cell = level(verts, idx, groups, a['boundingRadius'], lod)
            levels.append((lod, v, i, g, cell))
        for lod, v, i, g, cell in levels:
            vb, ib = pack(v, i)
            name = '%s.lod%d' % (a['id'], lod)
            files[name + '.vertices'] = vb
            files[name + '.indices'] = ib
            entries.append(dict(id=a['id'], lod=lod, vertices=len(v), indices=len(i), triangles=len(i) // 3,
                                boundingRadius=a['boundingRadius'], groups=g, cell=round(cell, 6),
                                vertexSHA256=sha256(vb).hexdigest(), indexSHA256=sha256(ib).hexdigest(),
                                sourceSHA256=a['sourceSHA256']))
    out = dict(schema=1, byteOrder='little', vertexStride=28, indexStride=4,
               coordinates=manifest['coordinates'], generator='scripts/3d/build_studio_lods.py', levels=entries)
    files['spatial-studio-manifest.json'] = (json.dumps(out, indent=1, sort_keys=True) + '\n').encode()
    return files


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--kit', type=Path, required=True)
    p.add_argument('--output', type=Path, default=ROOT / 'SyncCore' / 'SpatialMapUI' / 'StudioMeshes')
    p.add_argument('--verify', action='store_true')
    args = p.parse_args()
    files = products(args.kit)
    if not args.verify:
        args.output.mkdir(parents=True, exist_ok=True)
    for name, content in sorted(files.items()):
        path = args.output / name
        if args.verify:
            require(path.is_file() and path.read_bytes() == content, 'missing or changed: ' + name)
        else:
            path.write_bytes(content)
    m = json.loads(files['spatial-studio-manifest.json'])
    for e in m['levels']:
        print('%-18s LOD%d %7d triangles %6d vertices %2d groups' % (e['id'], e['lod'], e['triangles'], e['vertices'], len(e['groups'])))
    print(('Verified ' if args.verify else 'Built ') + str(len(files)) + ' files.')


if __name__ == '__main__':
    main()
