#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Single-body mesh convergence `.dat` assembler and pre-flight checker.

Purpose:
  1. Take a raw AQWA `.dat` exported from ANSYS `futi.db` via `anstoaqwa`
     (coarse or fine mesh, or baseline reproducibility export).
  2. Extract ONLY Deck 01 (nodes, excluding any 99999) and Deck 02 surface
     panels (`02QPPL` / `02TPPL`, DIFF and non-DIFF).
  3. Inject the exact CoG node `99999`, `02ZLWL (0.000)`, and `02PMAS`, then
     append header + Deck 03..08 verbatim from `futi_lowfreq.dat` so the mesh
     is the ONLY variable across coarse / medium / fine runs.
  4. Run geometric and formatting sanity checks (catches accidental meshing of
     internal Z=0 cut plane or Z=+15 m top caps, wet area / volume drift, etc.).

Usage:
  Assemble from raw ANSTOAQWA export:
    python3 build-mesh-dat.py --raw futi_coarse_raw.dat --out output/futi_coarse.dat
  Verify an already-assembled `.dat` against `futi_lowfreq.dat`:
    python3 build-mesh-dat.py --check output/futi_coarse.dat
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple


DEFAULT_REF_DAT = Path(__file__).resolve().parent / "output" / "futi_lowfreq.dat"
REF_WET_AREA = 8038.28
REF_SIGNED_VOL = 20157.83

NODE_RE = re.compile(
    r"^\s*01\s*(\d+)\s+"
    r"([+-]?(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?)\s+"
    r"([+-]?(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?)\s+"
    r"([+-]?(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?)\s*$"
)
PANEL_RE = re.compile(r"^\s*02(QPPL|TPPL)\s*(DIFF)?\s*(.*?)\s*(\d+)\s*$")
PMAS_LINE_RE = re.compile(r"^\s*02PMAS\b")
ZLWL_LINE_RE = re.compile(r"^\s*02ZLWL\b")
DECK2_CTRL_RE = re.compile(r"^\s*(?:02\s+(?:ELM1|FINI)|END02)\s*$")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def split_reference_dat(ref_path: Path) -> dict:
    """Extract invariant header, node 99999 line, ZLWL line, and Deck 03..EOF."""
    raw = ref_path.read_bytes()
    eol = "\r\n" if b"\r\n" in raw else "\n"
    lines = raw.decode("latin1").splitlines()

    i_01_coor = next(i for i, ln in enumerate(lines) if ln.strip() == "01    COOR")
    i_01_nod5 = next(i for i, ln in enumerate(lines) if ln.strip() == "01NOD5")
    assert i_01_nod5 == i_01_coor + 1
    header = lines[: i_01_nod5 + 1]

    node_99999 = next(
        ln for ln in lines[: i_01_nod5 + 7000]
        if (m := NODE_RE.match(ln)) and int(m.group(1)) == 99999
    )
    zlwl_line = next(ln for ln in lines if ZLWL_LINE_RE.match(ln))

    i_end02 = next(i for i, ln in enumerate(lines) if ln.strip() == "END02")
    tail = lines[i_end02:]
    assert any(ln.strip().startswith("03") for ln in tail)
    assert any(ln.strip().startswith("06FREQ") for ln in tail)

    return {
        "eol": eol,
        "header": header,
        "node_99999": node_99999,
        "zlwl_line": zlwl_line,
        "tail": tail,
    }


def parse_deck1_and_2(lines: List[str]) -> Tuple[Dict[int, Tuple[float, float, float]], Dict[int, str], List[Tuple[int, str, bool, List[int], str]], Optional[str]]:
    """Parse Deck 01 nodes (excluding 99999) and Deck 02 QPPL/TPPL panels."""
    nodes: Dict[int, Tuple[float, float, float]] = {}
    node_lines: Dict[int, str] = {}
    panels: List[Tuple[int, str, bool, List[int], str]] = []
    pmas_line: Optional[str] = None

    in_deck1 = False
    in_deck2 = False
    for idx, ln in enumerate(lines, 1):
        s = ln.strip()
        if re.match(r"^01\s+COOR\b", s):
            in_deck1 = True
            continue
        if s == "END01":
            in_deck1 = False
            continue
        if re.match(r"^02\s+ELM\d*\b", s):
            in_deck2 = True
            continue
        if s == "END02":
            in_deck2 = False
            break

        if in_deck1:
            if not s or s.startswith("*") or re.match(r"^01\s*NOD\d*\b", s):
                continue
            m = NODE_RE.match(ln)
            if not m:
                raise ValueError(f"Unrecognized Deck 01 line {idx}: {ln!r}")
            nid = int(m.group(1))
            if nid == 99999:
                continue
            if nid in nodes:
                raise ValueError(f"Duplicate node ID {nid} at line {idx}")
            nodes[nid] = (float(m.group(2)), float(m.group(3)), float(m.group(4)))
            node_lines[nid] = ln

        elif in_deck2:
            if not s or s.startswith("*") or ZLWL_LINE_RE.match(ln) or DECK2_CTRL_RE.match(ln):
                continue
            if PMAS_LINE_RE.match(ln):
                pmas_line = ln
                continue
            m = PANEL_RE.match(ln)
            if not m:
                raise ValueError(f"Unexpected Deck 02 element at line {idx}: {ln!r}")
            etype = m.group(1)
            is_diff = bool(m.group(2))
            paren_ints = [int(g) for g in re.findall(r"\(\s*(\d+)\s*\)", m.group(3))]
            if len(paren_ints) < 4:
                raise ValueError(f"Malformed panel node list at line {idx}: {ln!r}")
            nids = paren_ints[1:]
            expect_n = 4 if etype == "QPPL" else 3
            if len(nids) != expect_n:
                raise ValueError(f"{etype} expected {expect_n} nodes at line {idx}, got {nids}")
            eid = int(m.group(4))
            panels.append((eid, etype, is_diff, nids, ln))

    if not nodes or not panels:
        raise ValueError("Failed to parse non-empty Deck 01 nodes and Deck 02 panels.")
    return nodes, node_lines, panels, pmas_line


def format_pmas_line(elem_id: int) -> str:
    prefix = "    02PMAS           (1)(99999)(    1)(    1)"
    return f"{prefix}{' ' * 30}{elem_id:6d}"


def check_mesh_geometry(
    nodes: Dict[int, Tuple[float, float, float]],
    panels: List[Tuple[int, str, bool, List[int], str]],
) -> dict:
    """Verify connectivity, exclusion of Z=0 cut / Z=+15 cap, and wet area/volume."""
    max_nid = max(nodes)
    if max_nid >= 99999:
        raise ValueError(f"Mesh node ID {max_nid} >= 99999 collides with CoG node 99999")

    n_diff = 0
    n_nondiff = 0
    z_all_min = float("inf")
    z_all_max = float("-inf")
    z_diff_max = float("-inf")
    z0_flat = 0
    z15_flat = 0
    wet_area = 0.0
    signed_vol = 0.0

    for eid, etype, is_diff, nids, _ in panels:
        for nid in nids:
            if nid not in nodes:
                raise ValueError(f"Panel {eid} references missing node {nid}")
        pts = [nodes[nid] for nid in nids]
        zs = [p[2] for p in pts]
        z_all_min = min(z_all_min, *zs)
        z_all_max = max(z_all_max, *zs)
        if all(abs(z - 0.0) < 1e-3 for z in zs):
            z0_flat += 1
        if all(abs(z - 15.0) < 1e-3 for z in zs):
            z15_flat += 1

        if is_diff:
            n_diff += 1
            z_diff_max = max(z_diff_max, *zs)
            for k in range(1, len(pts) - 1):
                a, b, c = pts[0], pts[k], pts[k + 1]
                ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
                vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
                nx = uy * vz - uz * vy
                ny = uz * vx - ux * vz
                nz = ux * vy - uy * vx
                wet_area += 0.5 * math.sqrt(nx * nx + ny * ny + nz * nz)
                cx = (a[0] + b[0] + c[0]) / 3.0
                cy = (a[1] + b[1] + c[1]) / 3.0
                cz = (a[2] + b[2] + c[2]) / 3.0
                signed_vol += (cx * nx + cy * ny + cz * nz) / 6.0
        else:
            n_nondiff += 1

    # Handle inward vs outward panel normal convention cleanly
    abs_vol = abs(signed_vol)
    area_err_pct = (wet_area - REF_WET_AREA) / REF_WET_AREA * 100.0
    vol_err_pct = (abs_vol - REF_SIGNED_VOL) / REF_SIGNED_VOL * 100.0
    h_eff = math.sqrt(wet_area / n_diff) if n_diff > 0 else float("nan")

    warnings: List[str] = []
    errors: List[str] = []
    if z0_flat > 0:
        errors.append(f"Found {z0_flat} flat panels at Z=0 (forgot ASEL,S,EXT?)")
    if z15_flat > 0:
        errors.append(f"Found {z15_flat} flat panels at Z=+15m (forgot ASEL,U,LOC,Z,15.0?)")
    if z_diff_max > 1e-3:
        errors.append(f"DIFF panels extend above Z=0 (z_diff_max={z_diff_max:.4f} m)")
    if abs(z_all_min - (-20.0)) > 0.05 or abs(z_all_max - 15.0) > 0.05:
        errors.append(f"Unexpected Z bounds [{z_all_min:.3f}, {z_all_max:.3f}] (expect [-20, 15])")
    if abs(area_err_pct) > 2.0:
        errors.append(f"Wet area {wet_area:.2f} m^2 deviates {area_err_pct:+.2f}% from {REF_WET_AREA}")
    elif abs(area_err_pct) > 0.5:
        warnings.append(f"Wet area {wet_area:.2f} m^2 deviates {area_err_pct:+.2f}% from {REF_WET_AREA}")
    if abs(vol_err_pct) > 2.0:
        errors.append(f"Mesh volume {abs_vol:.2f} m^3 deviates {vol_err_pct:+.2f}% from {REF_SIGNED_VOL}")
    elif abs(vol_err_pct) > 0.5:
        warnings.append(f"Mesh volume {abs_vol:.2f} m^3 deviates {vol_err_pct:+.2f}% from {REF_SIGNED_VOL}")

    return {
        "n_nodes_mesh": len(nodes),
        "n_surf_elems": len(panels),
        "n_diff": n_diff,
        "n_nondiff": n_nondiff,
        "z_bounds": [round(z_all_min, 4), round(z_all_max, 4)],
        "z_diff_max": round(z_diff_max, 4),
        "z0_flat": z0_flat,
        "z15_flat": z15_flat,
        "wet_area_m2": round(wet_area, 3),
        "wet_area_diff_pct": round(area_err_pct, 4),
        "mesh_vol_m3": round(abs_vol, 3),
        "mesh_vol_diff_pct": round(vol_err_pct, 4),
        "h_eff_m": round(h_eff, 4),
        "warnings": warnings,
        "errors": errors,
    }


def assemble_dat(raw_path: Path, ref_path: Path, out_path: Path, add_ahd1: bool) -> dict:
    ref = split_reference_dat(ref_path)
    raw_lines = raw_path.read_bytes().decode("latin1").splitlines()
    nodes, node_lines, panels, _ = parse_deck1_and_2(raw_lines)
    stats = check_mesh_geometry(nodes, panels)

    header = list(ref["header"])
    if add_ahd1:
        header = [
            ln.replace("OPTIONS REST GOON END", "OPTIONS AHD1 REST GOON END")
            if "OPTIONS " in ln and "AHD1" not in ln
            else ln
            for ln in header
        ]

    # Preserve original sequential numbering if 1..N, else renumber cleanly
    eids = [p[0] for p in panels]
    need_renum = eids != list(range(1, len(panels) + 1))
    panel_lines: List[str] = []
    for idx, (eid, etype, is_diff, nids, orig_ln) in enumerate(panels, 1):
        if not need_renum:
            panel_lines.append(orig_ln)
        else:
            prefix = re.sub(r"\s+\d+\s*$", "", orig_ln)
            panel_lines.append(f"{prefix:<75}{idx:6d}")

    pmas_id = len(panels) + 1
    out_lines: List[str] = []
    out_lines.extend(header)
    for nid in sorted(nodes):
        out_lines.append(node_lines[nid])
    out_lines.append(ref["node_99999"])
    out_lines.append(" END01")
    out_lines.append("*")
    out_lines.append("    02    ELM1")
    out_lines.append(ref["zlwl_line"])
    out_lines.extend(panel_lines)
    out_lines.append(format_pmas_line(pmas_id))
    out_lines.extend(ref["tail"])

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_text = ref["eol"].join(out_lines) + ref["eol"]
    out_path.write_bytes(out_text.encode("latin1"))

    stats["pmas_elem_id"] = pmas_id
    stats["renumbered_panels"] = need_renum
    stats["ahd1_enabled"] = add_ahd1
    stats["out_path"] = str(out_path)
    stats["out_bytes"] = out_path.stat().st_size
    stats["out_sha256"] = sha256_file(out_path)
    return stats


def check_existing_dat(target_path: Path, ref_path: Path) -> dict:
    ref = split_reference_dat(ref_path)
    tgt_lines = target_path.read_bytes().decode("latin1").splitlines()
    nodes, _, panels, pmas_line = parse_deck1_and_2(tgt_lines)
    stats = check_mesh_geometry(nodes, panels)

    i_end02 = next(i for i, ln in enumerate(tgt_lines) if ln.strip() == "END02")
    tgt_tail = tgt_lines[i_end02:]
    tail_exact = tgt_tail == ref["tail"]

    i_01_nod5 = next(i for i, ln in enumerate(tgt_lines) if ln.strip() == "01NOD5")
    tgt_header = tgt_lines[: i_01_nod5 + 1]
    tgt_header_norm = [ln.replace("AHD1 ", "") for ln in tgt_header]
    header_exact = tgt_header_norm == ref["header"]

    has_99999 = any(
        (m := NODE_RE.match(ln)) and int(m.group(1)) == 99999
        for ln in tgt_lines[:i_end02]
    )
    has_zlwl = any(ZLWL_LINE_RE.match(ln) for ln in tgt_lines[:i_end02])

    if not tail_exact:
        stats["errors"].append("Deck 03..EOF differs from futi_lowfreq.dat")
    if not header_exact:
        stats["errors"].append("Header (excluding optional AHD1) differs from futi_lowfreq.dat")
    if not has_99999:
        stats["errors"].append("Missing node 99999 (CoG) in Deck 01")
    if not has_zlwl:
        stats["errors"].append("Missing 02ZLWL line in Deck 02")
    if not pmas_line:
        stats["errors"].append("Missing 02PMAS element in Deck 02")

    stats["header_match_excl_ahd1"] = header_exact
    stats["deck3_to_eof_exact_match"] = tail_exact
    stats["has_99999"] = has_99999
    stats["has_zlwl"] = has_zlwl
    stats["has_pmas"] = bool(pmas_line)
    stats["target_path"] = str(target_path)
    stats["target_bytes"] = target_path.stat().st_size
    stats["target_sha256"] = sha256_file(target_path)
    return stats


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Assemble and/or check single-body mesh convergence AQWA .dat files."
    )
    ap.add_argument("--raw", type=Path, help="Raw .dat exported from ANSYS anstoaqwa")
    ap.add_argument("--out", type=Path, help="Output spliced .dat path (required with --raw)")
    ap.add_argument("--check", type=Path, help="Verify an assembled .dat against reference")
    ap.add_argument("--ref", type=Path, default=DEFAULT_REF_DAT, help="Reference medium .dat")
    ap.add_argument("--ahd1", action="store_true", help="Enable AHD1 in OPTIONS to output .AH1")
    ap.add_argument("--out-json", type=Path, help="Optional path to save summary JSON")
    args = ap.parse_args()

    if not args.raw and not args.check:
        ap.error("Specify either --raw <raw.dat> --out <out.dat> or --check <target.dat>")
    if args.raw and not args.out:
        ap.error("--out is required when --raw is specified")

    if args.raw:
        res = assemble_dat(args.raw, args.ref, args.out, args.ahd1)
    else:
        res = check_existing_dat(args.check, args.ref)

    print(json.dumps(res, indent=2, ensure_ascii=False))
    if args.out_json:
        args.out_json.parent.mkdir(parents=True, exist_ok=True)
        args.out_json.write_text(json.dumps(res, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    if res["errors"]:
        print("\nFAILED pre-flight checks:", file=sys.stderr)
        for err in res["errors"]:
            print(f"  - {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
