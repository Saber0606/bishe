#!/usr/bin/env python3
"""从 16 体实跑 futi_16body.dat 抽出各单体并自动封闭水下切口盖板，生成 AQWA 单体静水刚度校核用 .dat 文件。

用法:
  python3 gen_capped_single_body_dat.py
输出:
  dat/cap_body01_CEN.dat ... dat/cap_body16_300_COL.dat（16 个封闭单体输入文件，仅含 1 频点以秒级输出 .LIS/.AH1）
"""

import os
import re
from collections import Counter, defaultdict

DAT_IN = os.path.abspath(
    os.path.join(
        os.path.dirname(__file__),
        "..",
        "w3-dat-assembly",
        "output",
        "futi_16body.dat",
    )
)
OUT_DIR = os.path.join(os.path.dirname(__file__), "dat")

BODY_NAMES = {
    1: "CEN",
    2: "180_S1",
    3: "180_S2",
    4: "180_S3",
    5: "180_S4",
    6: "180_COL",
    7: "60_S1",
    8: "60_S2",
    9: "60_S3",
    10: "60_S4",
    11: "60_COL",
    12: "300_S1",
    13: "300_S2",
    14: "300_S3",
    15: "300_S4",
    16: "300_COL",
}

W1_VOL = {
    1: 2482.60,
    2: 831.40,
    3: 831.40,
    4: 831.40,
    5: 831.40,
    6: 2566.09,
    7: 831.39,
    8: 831.43,
    9: 831.41,
    10: 831.41,
    11: 2566.40,
    12: 831.39,
    13: 831.43,
    14: 831.41,
    15: 831.41,
    16: 2565.87,
}


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def parse_dat(path):
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    nodes = {}
    blocks = defaultdict(list)
    zlwl_line = "    02ZLWL           (     0.000)"
    mass_str = {}
    inert_vals = {}
    cur = None

    for l in lines:
        if l.startswith("    01") and "COOR" not in l and "NOD5" not in l:
            nid = int(l[6:12])
            x = float(l[12:30])
            y = float(l[30:40])
            z = float(l[40:50])
            nodes[nid] = (x, y, z)
            continue

        m = re.match(r"\s*02\s+EL(?:M|)(\d+)", l)
        if m:
            cur = int(m.group(1))
            continue
        if l.strip().startswith("END02"):
            cur = None
            continue
        if cur is not None:
            if "ZLWL" in l:
                zlwl_line = l
            elif "QPPL" in l or "TPPL" in l:
                diff = "DIFF" in l
                typ = "QPPL" if "QPPL" in l else "TPPL"
                ids = [int(x) for x in re.findall(r"\(\s*(\d+)\)", l)[1:]]
                blocks[cur].append((typ, diff, ids))
            continue

        if l.startswith("    03") and "MATE" not in l and "END03" not in l:
            s = l[6:].strip()
            # format: <body_idx><%.4E>, e.g. 11.1201E+06 or 109.6153E+05
            m3 = re.match(r"^(\d+)(\d\.\d{4}E[+-]\d{2})$", s)
            if m3:
                # disambiguate 1-digit vs 2-digit body index using 1..16 order
                mass_str[len(mass_str) + 1] = l
            continue

        if l.startswith("    04PMAS"):
            bid = int(l[10:20])
            inert_vals[bid] = l[20:]
            continue

    # parse exact mass values from Deck 03 lines in order 1..16
    masses = {}
    for bid in range(1, 17):
        s = mass_str[bid][6:].strip()
        prefix = str(bid)
        assert s.startswith(prefix), f"Deck 03 body {bid} mismatch: {s}"
        masses[bid] = s[len(prefix) :]

    return nodes, blocks, zlwl_line, masses, inert_vals


def find_boundary_loops(panels):
    directed_counts = Counter()
    for _, _, ids in panels:
        k = len(ids)
        for i in range(k):
            directed_counts[(ids[i], ids[(i + 1) % k])] += 1

    # boundary directed edges are (u -> v) where reverse (v -> u) does not appear
    bedges = []
    for (u, v), c in directed_counts.items():
        if directed_counts[(v, u)] == 0:
            bedges.append((u, v))

    # trace oriented loops along bedges
    next_map = defaultdict(list)
    for u, v in bedges:
        next_map[u].append(v)

    used = set()
    loops = []
    for u, v in sorted(bedges):
        if (u, v) in used:
            continue
        loop = [u]
        cur_u, cur_v = u, v
        while True:
            used.add((cur_u, cur_v))
            if cur_v == loop[0]:
                break
            loop.append(cur_v)
            cands = [w for w in next_map[cur_v] if (cur_v, w) not in used]
            assert len(cands) == 1, f"Non-manifold boundary at node {cur_v}: {cands}"
            cur_u, cur_v = cur_v, cands[0]
        loops.append(loop)
    return loops


def mesh_checks(nodes, panels):
    # closed-surface divergence & enclosed volume (only exact for closed underwater bodies)
    sum_an = [0.0, 0.0, 0.0]
    vol_signed = 0.0
    sub_dir_counts = Counter()
    for _, diff, ids in panels:
        pts = [nodes[n] for n in ids]
        # split quad/tri into triangles from pts[0]
        for i in range(1, len(pts) - 1):
            p0, p1, p2 = pts[0], pts[i], pts[i + 1]
            c = cross(sub(p1, p0), sub(p2, p0))
            for k in range(3):
                sum_an[k] += 0.5 * c[k]
            vol_signed += dot(p0, cross(p1, p2)) / 6.0
        if diff:
            k = len(ids)
            for i in range(k):
                sub_dir_counts[(ids[i], ids[(i + 1) % k])] += 1
    open_diff = sum(1 for (u, v) in sub_dir_counts if sub_dir_counts[(v, u)] == 0)
    return sum_an, vol_signed, open_diff


def node_line(nid, x, y, z):
    return f"    01{nid:5d}" + " " * 9 + f"{x:10.3f}{y:10.3f}{z:10.3f}"


def elem_line(kw, nid_list, elem_no):
    base = "    02" + kw.ljust(15) + "(1)" + "".join(f"({n:5d})" for n in nid_list)
    return base + str(elem_no).rjust(80 - len(base))


def build_capped_dat(bid, nodes, blocks, zlwl_line, mass_str, inert_tail):
    panels = list(blocks[bid])
    used_nodes = sorted({n for _, _, ids in panels for n in ids})
    # map original node ids sequentially 1..N to stay ultra-clean in AQWA
    remap = {old: idx + 1 for idx, old in enumerate(used_nodes)}
    local_nodes = {remap[old]: nodes[old] for old in used_nodes}
    local_panels = [(typ, diff, [remap[n] for n in ids]) for typ, diff, ids in panels]

    loops = find_boundary_loops(local_panels)
    next_nid = len(local_nodes) + 1
    capped_loops = 0
    kept_top_loops = 0
    for loop in loops:
        max_z = max(local_nodes[n][2] for n in loop)
        if max_z >= 14.5:
            kept_top_loops += 1
            continue
        # cap underwater cut loop with outward-oriented TPPL DIFF triangles:
        # panel boundary edge is u -> v, so adjacent cap triangle must traverse v -> u -> centroid
        cx = sum(local_nodes[n][0] for n in loop) / len(loop)
        cy = sum(local_nodes[n][1] for n in loop) / len(loop)
        cz = sum(local_nodes[n][2] for n in loop) / len(loop)
        cid = next_nid
        next_nid += 1
        local_nodes[cid] = (cx, cy, cz)
        for i in range(len(loop)):
            u = loop[i]
            v = loop[(i + 1) % len(loop)]
            local_panels.append(("TPPL", True, [v, u, cid]))
        capped_loops += 1

    # PMAS node = CoG from W2 v2 / dat
    # extract exact CoG from futi_16body.dat node 99983 + bid
    pmas_old = 99983 + bid
    cog = nodes[pmas_old]
    pmas_nid = 99999
    local_nodes[pmas_nid] = cog

    sum_an, vol_signed, open_diff = mesh_checks(local_nodes, local_panels)

    # assemble AQWA dat (1 frequency only for ~1s run yielding full LIS + AH1)
    out = [
        "*************************************************************",
        f"* Single-body capped hydrostatic check for Body {bid} ({BODY_NAMES[bid]})",
        "* Extracted from futi_16body.dat; below-water cut loops capped with TPPL DIFF",
        "*************************************************************",
        "JOB AQWA  LINE",
        f"TITLE  Body {bid} ({BODY_NAMES[bid]}) Capped Hydrostatic Check",
        "OPTIONS REST GOON AHD1 END",
        "RESTART   1  3",
        "    01    COOR",
        "    01NOD5",
    ]
    for nid in sorted(local_nodes):
        out.append(node_line(nid, *local_nodes[nid]))
    out += [" END01", "*", "    02    ELM1", zlwl_line]

    eno = 1
    for typ, diff, ids in local_panels:
        kw = typ + (" DIFF" if diff else "")
        out.append(elem_line(kw, ids, eno))
        eno += 1
    pmas_base = "    02" + "PMAS".ljust(15) + f"(1)({pmas_nid:5d})(    1)(    1)"
    out.append(pmas_base + str(eno).rjust(80 - len(pmas_base)))
    out += [" END02", "    02    FINI", "*"]
    out += [
        "    03    MATE",
        "    03" + ("1" + mass_str).rjust(24),
        " END03",
        "*",
        "    04    GEOM",
        "    04PMAS" + f"{1:10d}" + inert_tail,
        " END04",
        "*",
        "    05    GLOB",
        "    05DPTH     200.0",
        "    05DENS 1.025E+03",
        " END05ACCG     9.810",
        "*",
        "    06    FDR1",
        "    06FREQ    1    1    0.1000",
        "    06DIRN        25      -180       180",
        " END06",
        "    07    NONE",
        "    08    NONE",
    ]

    return "\n".join(out) + "\n", {
        "body": bid,
        "name": BODY_NAMES[bid],
        "orig_panels": len(panels),
        "capped_panels": len(local_panels),
        "capped_loops": capped_loops,
        "kept_top_loops": kept_top_loops,
        "open_diff_edges": open_diff,
        "sum_an": sum_an,
        "vol_closed": vol_signed,
        "w1_vol": W1_VOL[bid],
    }


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    nodes, blocks, zlwl_line, masses, inert_vals = parse_dat(DAT_IN)
    print(f"Loaded {DAT_IN}: {len(nodes)} nodes, {len(blocks)} bodies")
    print(
        f"{'Body':>4s} {'Name':<8s} {'Orig':>5s} {'Cap':>5s} {'Loops':>5s} "
        f"{'OpenDiff':>8s} {'|SumAn|':>10s} {'Vol_m3':>10s} {'W1_m3':>10s} {'Dev%':>7s}"
    )
    for bid in range(1, 17):
        txt, info = build_capped_dat(
            bid, nodes, blocks, zlwl_line, masses[bid], inert_vals[bid]
        )
        fn = f"cap_body{bid:02d}_{BODY_NAMES[bid]}.dat"
        fp = os.path.join(OUT_DIR, fn)
        with open(fp, "w", newline="\n") as f:
            f.write(txt)
        san = (sum(x * x for x in info["sum_an"])) ** 0.5
        dev = (info["vol_closed"] - info["w1_vol"]) / info["w1_vol"] * 100.0
        # For surface-piercing bodies (1, 6, 11, 16) with open z=+15 deck, closed vol formula omits z=+15 cap so skip dev check
        dev_str = f"{dev:+6.2f}%" if info["kept_top_loops"] == 0 else " (open top)"
        print(
            f"{bid:4d} {info['name']:<8s} {info['orig_panels']:5d} {info['capped_panels']:5d} "
            f"{info['capped_loops']:5d} {info['open_diff_edges']:8d} {san:10.2e} "
            f"{info['vol_closed']:10.2f} {info['w1_vol']:10.2f} {dev_str}"
        )


if __name__ == "__main__":
    main()
