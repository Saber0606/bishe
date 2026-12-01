#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Single-body spatial mesh convergence extractor, GCI analyzer, and verifier.
Uses Python standard library only (zero third-party dependencies).

Extracts all locked metrics from coarse / medium / fine AQWA `.LIS` files
(and optional `.dat` / `.MES` files), computes:
  - Mesh quality metrics (DIFF count, total surface elems, 1/7 wavelength
    cutoff frequency, Modelling Rule #1 violations, wet area, effective h);
  - Hydrostatic & stiffness metrics (displacement, waterplane area, IYY,
    K33, K55_total, and K55_hydro = K55_total + rho*g*V*zG);
  - Added mass A33/A55 at omega = 0.020, 1.500, 2.100 rad/s;
  - Radiation damping B33(0.300, peak/0.650), B55(0.450, peak/0.800),
    radiation damping ratios zeta_33 / zeta_55, plus diagnostic B33(0.330);
  - Undamped natural frequencies (omega = 0.020 row AND fixed-point crossing);
  - Long-wave combined exciting forces (FK+DIFF exact header match, -180 deg,
    omega = 0.020 rad/s: |Fz|, |My|);
  - Full-spectrum RMS relative differences (0.02-2.00 rad/s and 0.02-2.10 rad/s)
    for A33, A55, |Fz|, |My|, RAO_Z, RAO_RY;
  - Monotonicity and Roache GCI (when 3 meshes are provided);
  - Pass/fail evaluation against pre-registered criteria (<1% hydro/freq, <2% A).

Usage:
  Verify baseline medium mesh alone:
    python3 verify-mesh-convergence.py
  Run full 3-mesh verification and generate Markdown + JSON report:
    python3 verify-mesh-convergence.py \
      --coarse output/FUTI_COARSE.LIS --dat-coarse output/futi_coarse.dat \
      --medium output/FUTI_LOWFREQ.LIS --dat-medium output/futi_lowfreq.dat \
      --fine   output/FUTI_FINE.LIS   --dat-fine   output/futi_fine.dat \
      --out-json mesh-convergence-results.json \
      --out-md   mesh-convergence-summary.md
"""

from __future__ import annotations

import argparse
import cmath
import importlib.util
import json
import math
import re
import statistics
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

sys.dont_write_bytecode = True


HERE = Path(__file__).resolve().parent
DEFAULT_MED_LIS = HERE / "output" / "FUTI_LOWFREQ.LIS"
DEFAULT_MED_DAT = HERE / "output" / "futi_lowfreq.dat"

RHO_DEFAULT = 1025.0
G_DEFAULT = 9.81
MASS_DEFAULT = 1.7854e7
IYY_DEFAULT = 1.251e10
REF_WET_AREA = 8038.282

# Exact table headers in AQWA .LIS (avoid substring collisions!)
HDR_FK_DIFF = "FROUDE KRYLOV + DIFFRACTION FORCES-VARIATION WITH WAVE PERIOD/FREQUENCY"
HDR_RAO = "R.A.O.S-VARIATION WITH WAVE PERIOD/FREQUENCY"
HDR_ADDED_MASS = "ADDED MASS-VARIATION WITH WAVE PERIOD/FREQUENCY"
HDR_DAMPING = "DAMPING-VARIATION WITH WAVE PERIOD/FREQUENCY"
HDR_NAT_FREQ = "UNDAMPED  NATURAL  FREQUENCIES(RADIANS/SECOND)"

ROW_FORCE_RE = re.compile(r"^\s*(\d+\.\d+)\s+(\d+\.\d+)\s+(.*)$")
NAT_ROW_RE = re.compile(
    r"^\s*(\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s+(\d+\.\d+)\s*$"
)
AM_DAMP_ROW_RE = re.compile(
    r"^\s*(\d+\.\d+)\s+(\d+\.\d+)\s+([+-]?\d\.\d+E[+-]\d+(?:\s+[+-]?\d\.\d+E[+-]\d+){11})\s*$"
)


def load_dat_helper():
    spec = importlib.util.spec_from_file_location("build_mesh_dat", HERE / "build-mesh-dat.py")
    mod = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(mod)
    return mod


def parse_mes(mes_path: Path) -> dict:
    lines = mes_path.read_bytes().decode("latin1").splitlines()
    return {
        "warnings": sum(1 for ln in lines if "WARNING ****" in ln),
        "errors": sum(1 for ln in lines if "ERROR ****" in ln),
        "fatals": sum(1 for ln in lines if "FATAL ****" in ln),
    }


def parse_matrix_table(lines: List[str], header_exact: str, n_freqs: int = 47) -> Dict[float, List[float]]:
    """Parse 47-row ADDED MASS or DAMPING table (handles multi-page breaks)."""
    idx = next((i for i, ln in enumerate(lines) if ln.strip() == header_exact), None)
    if idx is None:
        raise ValueError(f"Missing table header: {header_exact!r}")
    rows: Dict[float, List[float]] = {}
    j = idx + 1
    while j < len(lines) and len(rows) < n_freqs:
        ln = lines[j]
        if j > idx + 6 and (
            "DIFFRACTION FORCES" in ln
            or "FROUDE KRYLOV" in ln
            or (header_exact == HDR_ADDED_MASS and ln.strip() == HDR_DAMPING)
        ):
            break
        m = AM_DAMP_ROW_RE.match(ln)
        if m:
            w = round(float(m.group(2)), 6)
            rows[w] = [float(x) for x in m.group(3).split()]
        j += 1
    if len(rows) != n_freqs:
        raise ValueError(f"{header_exact}: expected {n_freqs} rows, got {len(rows)}")
    return rows


def parse_force_or_rao(
    lines: List[str], header_exact: str, n_freqs: int = 47
) -> Dict[int, Tuple[List[float], List[List[complex]]]]:
    """Parse 25 headings x 47 frequencies complex lists via exact line match."""
    blocks: Dict[int, Tuple[List[float], List[List[complex]]]] = {}
    i = 0
    while i < len(lines):
        if lines[i].strip() == header_exact:
            freqs: List[float] = []
            crows: List[List[complex]] = []
            heading: Optional[float] = None
            j = i + 1
            while j < len(lines) and len(crows) < n_freqs:
                mm = ROW_FORCE_RE.match(lines[j])
                if mm:
                    toks = mm.group(3).split()
                    if len(toks) == 13:
                        heading = float(toks[0])
                        vals = toks[1:]
                    elif len(toks) == 12:
                        vals = toks
                    else:
                        vals = None
                    if vals is not None and len(vals) == 12:
                        fvals = [float(v) for v in vals]
                        freqs.append(float(mm.group(2)))
                        crows.append([
                            cmath.rect(fvals[2 * k], math.radians(fvals[2 * k + 1]))
                            for k in range(6)
                        ])
                j += 1
            if len(crows) == n_freqs and heading is not None:
                key = int(round(heading))
                if key in blocks:
                    raise ValueError(f"Duplicate heading {key} in {header_exact}")
                blocks[key] = (freqs, crows)
            i = j
        else:
            i += 1
    if len(blocks) != 25:
        raise ValueError(f"{header_exact}: expected 25 headings, parsed {len(blocks)}")
    return blocks


def parse_nat_freqs(lines: List[str], n_freqs: int = 47) -> List[Tuple[float, float, float, float]]:
    """Parse (omega, heave_wn, roll_wn, pitch_wn) across multi-page nat-freq tables."""
    idx = next((i for i, ln in enumerate(lines) if HDR_NAT_FREQ in ln), None)
    if idx is None:
        raise ValueError(f"Missing {HDR_NAT_FREQ!r}")
    rows: List[Tuple[float, float, float, float]] = []
    seen_idx = set()
    j = idx + 1
    while j < len(lines) and len(rows) < n_freqs:
        ln = lines[j]
        if "APPROXIMATE  PERCENTAGE  CRITICAL DAMPING" in ln or "UNDAMPED  NATURAL  PERIOD" in ln:
            break
        m = NAT_ROW_RE.match(ln)
        if m:
            fnum = int(m.group(1))
            if fnum not in seen_idx:
                seen_idx.add(fnum)
                rows.append((float(m.group(2)), float(m.group(5)), float(m.group(6)), float(m.group(7))))
        j += 1
    if len(rows) != n_freqs:
        raise ValueError(f"Natural frequencies: expected {n_freqs} rows, parsed {len(rows)}")
    return rows


def find_fixed_point(w_vals: List[float], wn_vals: List[float]) -> float:
    for k in range(len(w_vals) - 1):
        d0 = wn_vals[k] - w_vals[k]
        d1 = wn_vals[k + 1] - w_vals[k + 1]
        if d0 >= 0.0 and d1 <= 0.0 and (d0 - d1) > 0:
            return w_vals[k] + d0 * (w_vals[k + 1] - w_vals[k]) / (d0 - d1)
    raise ValueError("Failed to bracket fixed point wn(w) == w")


def lookup_freq(table: Dict[float, List[float]], target_w: float) -> List[float]:
    key = min(table.keys(), key=lambda w: abs(w - target_w))
    if abs(key - target_w) > 0.002:
        raise ValueError(f"Frequency {target_w} not found in LIS table (nearest={key})")
    return table[key]


def parse_lis(
    lis_path: Path,
    dat_path: Optional[Path] = None,
    mes_path: Optional[Path] = None,
    ref_dat: Path = DEFAULT_MED_DAT,
) -> dict:
    lines = lis_path.read_bytes().decode("latin1").splitlines()
    text = "\n".join(lines)

    ver_m = re.search(r"Aqwa-Line\s*-\s*(.+)", text)
    finish_m = re.search(r"FINISH DATE:(\S+)\s+TIME:(\S+)", text)
    elapsed_m = re.search(r"Total elapsed time \(Seconds\):\s*([0-9.]+)", text)
    rule1_m = re.search(r"(\d+)\s+MODELLING RULE #1 VIOLATIONS IGNORED BY GOON OPTION", text)

    max_ratio_m = re.search(r"MAX RATIO OF ELEMENT SIDE TO 1/7 WAVELENGTH\s*\.\s*([0-9.]+)", text)
    max_freq_m = re.search(r"MAX FREQUENCY \(5% PASSING 1/7 WAVELENGTH\)\s*\.\s*\.\s*([0-9.]+)", text)
    n_morison_m = re.search(r"NUMBER OF MORISON POINTS[\s.]*(\d+)", text)
    n_diff_m = re.search(r"NUMBER OF DIFFRACTING ELEMENTS[\s.]*(\d+)", text)
    n_diff_ign_m = re.search(r"NUMBER OF DIFFRACTING ELEMENTS IGNORED[\s.]*(\d+)", text)

    n_diff = int(n_diff_m.group(1))
    n_morison = int(n_morison_m.group(1))
    n_surf_est = n_diff + max(n_morison - 1, 0)

    cog_m = re.search(r"STRUCTURE C\.O\.G\.\s+GX=\s*([+-]?\d+\.\d+)\s+GY=\s*([+-]?\d+\.\d+)\s+GZ=\s*([+-]?\d+\.\d+)", text)
    disp_m = re.search(r"MESH BASED DISPLACEMENT[\s.=]+([+-]?\d+\.\d+E[+-]\d+)", text)
    cob_m = re.search(
        r"POSITION OF THE CENTRE OF BUOYANCY\s+BX\s*=\s*([+-]?\d+\.\d+)\s+"
        r"BY\s*=\s*([+-]?\d+\.\d+)\s+BZ\s*=\s*([+-]?\d+\.\d+)",
        text,
    )
    awp_m = re.search(r"CUT WATER PLANE AREA[\s.=]+([+-]?\d+\.\d+E[+-]\d+)", text)
    iyy_m = re.search(r"PRINCIPAL SECOND MOMENTS OF AREA\s+IXX=\s*([+-]?\d+\.\d+E[+-]\d+)\s+IYY=\s*([+-]?\d+\.\d+E[+-]\d+)", text)
    k33_m = re.search(r"HEAVE\(\s*Z\)\s*=\s*([+-]?\d+\.\d+E[+-]\d+)", text)
    k44_m = re.search(r"ROLL\s*\(RX\)\s*=\s*[+-]?\d+\.\d+E[+-]\d+\s+([+-]?\d+\.\d+E[+-]\d+)", text)
    k55_m = re.search(
        r"PITCH\(RY\)\s*=\s*[+-]?\d+\.\d+E[+-]\d+\s+[+-]?\d+\.\d+E[+-]\d+\s+([+-]?\d+\.\d+E[+-]\d+)",
        text,
    )

    gx, gy, gz = (float(cog_m.group(k)) for k in (1, 2, 3))
    disp_v = float(disp_m.group(1))
    bx, by, bz = (float(cob_m.group(k)) for k in (1, 2, 3))
    awp = float(awp_m.group(1))
    iyy_wp = float(iyy_m.group(2))
    k33 = float(k33_m.group(1))
    k44_total = float(k44_m.group(1))
    k55_total = float(k55_m.group(1))

    rho, g, mass, iyy_body = RHO_DEFAULT, G_DEFAULT, MASS_DEFAULT, IYY_DEFAULT
    dat_info = None
    if dat_path is not None:
        helper = load_dat_helper()
        dat_info = helper.check_existing_dat(dat_path, ref_dat)
        n_surf_est = dat_info["n_surf_elems"]
        if dat_info["n_diff"] != n_diff:
            raise ValueError(f"DIFF mismatch between {dat_path} ({dat_info['n_diff']}) and {lis_path} ({n_diff})")

    k55_hydro = k55_total + rho * g * disp_v * gz

    nat_rows = parse_nat_freqs(lines)
    w_nat = [r[0] for r in nat_rows]
    heave_nat = [r[1] for r in nat_rows]
    pitch_nat = [r[3] for r in nat_rows]

    am_tbl = parse_matrix_table(lines, HDR_ADDED_MASS)
    damp_tbl = parse_matrix_table(lines, HDR_DAMPING)
    w_sorted = sorted(am_tbl.keys())
    a33_arr = [am_tbl[w][2] for w in w_sorted]
    a55_arr = [am_tbl[w][4] for w in w_sorted]
    b33_arr = [damp_tbl[w][2] for w in w_sorted]
    b55_arr = [damp_tbl[w][4] for w in w_sorted]

    b33_030 = lookup_freq(damp_tbl, 0.300)[2]
    b33_033 = lookup_freq(damp_tbl, 0.330)[2]
    b33_065 = lookup_freq(damp_tbl, 0.650)[2]
    b33_peak_idx = max(range(len(b33_arr)), key=lambda idx: b33_arr[idx])

    b55_045 = lookup_freq(damp_tbl, 0.450)[4]
    b55_080 = lookup_freq(damp_tbl, 0.800)[4]
    b55_peak_idx = max(range(len(b55_arr)), key=lambda idx: b55_arr[idx])

    a33_030 = lookup_freq(am_tbl, 0.300)[2]
    a55_045 = lookup_freq(am_tbl, 0.450)[4]
    zeta_33_030 = b33_030 / (2.0 * (mass + a33_030) * 0.300)
    zeta_55_045 = b55_045 / (2.0 * (iyy_body + a55_045) * 0.450)

    fkd = parse_force_or_rao(lines, HDR_FK_DIFF)
    rao = parse_force_or_rao(lines, HDR_RAO)
    f_w, f_m180 = fkd[-180]
    assert abs(f_w[0] - 0.020) < 1e-4

    wet_area = dat_info["wet_area_m2"] if dat_info else REF_WET_AREA
    h_eff = math.sqrt(wet_area / n_diff)

    return {
        "lis_path": str(lis_path),
        "version": ver_m.group(1).strip() if ver_m else "",
        "finish": f"{finish_m.group(1)} {finish_m.group(2)}" if finish_m else "",
        "elapsed_s": float(elapsed_m.group(1)) if elapsed_m else None,
        "lis_errors": sum(1 for ln in lines if "ERROR ****" in ln),
        "lis_fatals": sum(1 for ln in lines if "FATAL ****" in ln),
        "lis_warnings": sum(1 for ln in lines if "WARNING ****" in ln),
        "mes_info": parse_mes(mes_path) if mes_path else None,
        "dat_info": dat_info,
        "n_diff": n_diff,
        "n_diff_ignored": int(n_diff_ign_m.group(1)) if n_diff_ign_m else 0,
        "n_morison_pts": n_morison,
        "n_surf_elems": n_surf_est,
        "rule1_violations": int(rule1_m.group(1)) if rule1_m else 0,
        "max_ratio_1_7_wl": float(max_ratio_m.group(1)) if max_ratio_m else None,
        "max_freq_1_7_wl": float(max_freq_m.group(1)) if max_freq_m else None,
        "wet_area_m2": round(wet_area, 3),
        "h_eff_m": round(h_eff, 4),
        "cog": [gx, gy, gz],
        "cob": [bx, by, bz],
        "displacement_m3": disp_v,
        "waterplane_area_m2": awp,
        "waterplane_iyy_m4": iyy_wp,
        "k33_N_m": k33,
        "k44_total_Nm_rad": k44_total,
        "k55_total_Nm_rad": k55_total,
        "k55_hydro_Nm_rad": k55_hydro,
        "a33_002": lookup_freq(am_tbl, 0.020)[2],
        "a33_150": lookup_freq(am_tbl, 1.500)[2],
        "a33_210": lookup_freq(am_tbl, 2.100)[2],
        "a55_002": lookup_freq(am_tbl, 0.020)[4],
        "a55_150": lookup_freq(am_tbl, 1.500)[4],
        "a55_210": lookup_freq(am_tbl, 2.100)[4],
        "b33_030": b33_030,
        "b33_033_diag": b33_033,
        "b33_065": b33_065,
        "b33_peak_w": w_sorted[b33_peak_idx],
        "b33_peak": b33_arr[b33_peak_idx],
        "zeta_33_030_pct": zeta_33_030 * 100.0,
        "b55_045": b55_045,
        "b55_080": b55_080,
        "b55_peak_w": w_sorted[b55_peak_idx],
        "b55_peak": b55_arr[b55_peak_idx],
        "zeta_55_045_pct": zeta_55_045 * 100.0,
        "heave_wn_002": heave_nat[0],
        "heave_wn_fp": find_fixed_point(w_nat, heave_nat),
        "pitch_wn_002": pitch_nat[0],
        "pitch_wn_fp": find_fixed_point(w_nat, pitch_nat),
        "fz_lw_m180": abs(f_m180[0][2]),
        "my_lw_m180": abs(f_m180[0][4]),
        "_arrays": {
            "freqs": w_sorted,
            "a33": a33_arr,
            "a55": a55_arr,
            "b33": b33_arr,
            "b55": b55_arr,
            "fkd": fkd,
            "rao": rao,
        },
    }


def rel_diff_pct(val: float, ref: float) -> float:
    return (val - ref) / abs(ref) * 100.0 if abs(ref) > 0 else float("nan")


def compute_gci_3mesh(f_coarse: float, f_med: float, f_fine: float, h_coarse: float, h_med: float, h_fine: float) -> dict:
    """Roache / ASME V&V 20 three-mesh convergence check (1=fine, 2=med, 3=coarse)."""
    d32 = f_coarse - f_med
    d21 = f_med - f_fine
    if abs(d21) == 0.0 and abs(d32) == 0.0:
        return {"monotone": True, "status": "identical_print_precision", "p": None, "gci_fine_pct": 0.0, "gci_med_pct": 0.0}
    if abs(d21) == 0.0:
        return {"monotone": True, "status": "fine_eq_med_converged", "p": None, "gci_fine_pct": 0.0, "gci_med_pct": 0.0}

    same_sign = (d32 * d21) > 0.0
    contracting = abs(d21) < abs(d32)
    monotone = same_sign and contracting

    if abs(d32) == 0.0 or not monotone:
        status = "oscillatory" if (d32 * d21) < 0 else "non_contracting"
        return {
            "monotone": False,
            "status": status,
            "p": None,
            "gci_fine_pct": None,
            "gci_med_pct": None,
        }

    r21 = h_med / h_fine
    r32 = h_coarse / h_med
    if r21 <= 1.05 or r32 <= 1.05:
        return {"monotone": monotone, "status": "refinement_ratio_too_small", "p": None, "gci_fine_pct": None, "gci_med_pct": None}

    ratio = abs(d32 / d21)
    p = max(0.2, min(10.0, math.log(ratio) / math.log(r21)))
    for _ in range(50):
        q = math.log((r21 ** p - 1.0) / (r32 ** p - 1.0))
        p_new = abs(math.log(ratio) + q) / math.log(r21)
        p_new = max(0.05, min(12.0, p_new))
        if abs(p_new - p) < 1e-7:
            p = p_new
            break
        p = p_new

    fs = 1.25
    gci_fine = fs * abs((f_fine - f_med) / f_fine) / (r21 ** p - 1.0) * 100.0 if abs(f_fine) > 0 else None
    gci_med = fs * abs((f_fine - f_med) / f_med) * (r21 ** p) / (r21 ** p - 1.0) * 100.0 if abs(f_med) > 0 else None
    return {
        "monotone": monotone,
        "status": "monotone" if monotone else "same_sign_non_contracting",
        "p": round(p, 3),
        "gci_fine_pct": round(gci_fine, 4) if gci_fine is not None else None,
        "gci_med_pct": round(gci_med, 4) if gci_med is not None else None,
    }


def rms_rel_pct(xs: List[float], ys: List[float]) -> float:
    num = math.sqrt(sum((x - y) ** 2 for x, y in zip(xs, ys)) / len(xs))
    den = math.sqrt(sum(y ** 2 for y in ys) / len(ys))
    return num / den * 100.0 if den > 0 else float("nan")


def full_spectrum_rms_pct(a: dict, b: dict, w_max: float) -> dict:
    """Compare array quantities between mesh `a` and reference mesh `b` for w <= w_max."""
    aa, bb = a["_arrays"], b["_arrays"]
    freqs = aa["freqs"]
    assert len(freqs) == len(bb["freqs"]) and all(abs(x - y) < 1e-4 for x, y in zip(freqs, bb["freqs"]))
    idxs = [k for k, w in enumerate(freqs) if w <= w_max + 1e-6]

    _, f_a = aa["fkd"][-180]
    _, f_b = bb["fkd"][-180]
    _, r_a = aa["rao"][-180]
    _, r_b = bb["rao"][-180]

    out = {
        "a33_rms_pct": round(rms_rel_pct([aa["a33"][k] for k in idxs], [bb["a33"][k] for k in idxs]), 4),
        "a55_rms_pct": round(rms_rel_pct([aa["a55"][k] for k in idxs], [bb["a55"][k] for k in idxs]), 4),
        "fz_m180_rms_pct": round(rms_rel_pct([abs(f_a[k][2]) for k in idxs], [abs(f_b[k][2]) for k in idxs]), 4),
        "my_m180_rms_pct": round(rms_rel_pct([abs(f_a[k][4]) for k in idxs], [abs(f_b[k][4]) for k in idxs]), 4),
        "rao_z_m180_rms_pct": round(rms_rel_pct([abs(r_a[k][2]) for k in idxs], [abs(r_b[k][2]) for k in idxs]), 4),
        "rao_ry_m180_rms_pct": round(rms_rel_pct([abs(r_a[k][4]) for k in idxs], [abs(r_b[k][4]) for k in idxs]), 4),
    }

    errs: List[float] = []
    for h in sorted(bb["fkd"].keys()):
        _, ca = aa["fkd"][h]
        _, cb = bb["fkd"][h]
        for dof in range(6):
            pk = max(abs(cb[k][dof]) for k in idxs)
            if pk <= 0:
                continue
            for k in idxs:
                mag_b = abs(cb[k][dof])
                if mag_b > 0.05 * pk:
                    errs.append(abs(ca[k][dof] - cb[k][dof]) / mag_b)
    errs.sort()
    p95_idx = min(len(errs) - 1, int(0.95 * (len(errs) - 1)))
    out["fkd_all25_median_pct"] = round(statistics.median(errs) * 100.0, 4)
    out["fkd_all25_p95_pct"] = round(errs[p95_idx] * 100.0, 4)
    return out


METRICS_SPEC = [
    ("displacement_m3", "排水量 (m³)", "<1%", 1.0, "{:.1f}"),
    ("waterplane_area_m2", "水线面面积 (m²)", "<1%", 1.0, "{:.3f}"),
    ("k33_N_m", "K33 (N/m)", "<1%", 1.0, "{:.5e}"),
    ("k55_hydro_Nm_rad", "K55 水动力分量 (N·m/rad)", "<1%", 1.0, "{:.5e}"),
    ("k55_total_Nm_rad", "K55 总刚度绕重心 (N·m/rad)", "参考", None, "{:.5e}"),
    ("a33_002", "A33 @ ω=0.020 (kg)", "<2%", 2.0, "{:.3e}"),
    ("a33_150", "A33 @ ω=1.500 (kg)", "<2%", 2.0, "{:.3e}"),
    ("a33_210", "A33 @ ω=2.100 (kg)", "<2%", 2.0, "{:.3e}"),
    ("a55_002", "A55 @ ω=0.020 (kg·m²)", "<2%", 2.0, "{:.3e}"),
    ("a55_150", "A55 @ ω=1.500 (kg·m²)", "<2%", 2.0, "{:.3e}"),
    ("a55_210", "A55 @ ω=2.100 (kg·m²)", "<2%", 2.0, "{:.3e}"),
    ("heave_wn_002", "垂荡固有频率 @0.020行 (rad/s)", "<1%", 1.0, "{:.3f}"),
    ("heave_wn_fp", "垂荡固有频率 不动点 (rad/s)", "<1%", 1.0, "{:.5f}"),
    ("pitch_wn_002", "纵摇固有频率 @0.020行 (rad/s)", "<1%", 1.0, "{:.3f}"),
    ("pitch_wn_fp", "纵摇固有频率 不动点 (rad/s)", "<1%", 1.0, "{:.5f}"),
    ("b33_030", "B33 @ ω=0.300 (N·s/m)", "参考", None, "{:.3e}"),
    ("b33_065", "B33 @ ω=0.650 峰值区 (N·s/m)", "参考", None, "{:.3e}"),
    ("b55_045", "B55 @ ω=0.450 (N·m·s/rad)", "参考", None, "{:.3e}"),
    ("b55_080", "B55 @ ω=0.800 峰值区 (N·m·s/rad)", "参考", None, "{:.3e}"),
    ("zeta_33_030_pct", "垂荡辐射阻尼比 ζ33@0.300 (%)", "参考", None, "{:.4f}"),
    ("zeta_55_045_pct", "纵摇辐射阻尼比 ζ55@0.450 (%)", "参考", None, "{:.4f}"),
    ("fz_lw_m180", "长波激励力 |Fz| @0.020,-180° (N/m)", "参考", None, "{:.3e}"),
    ("my_lw_m180", "长波激励矩 |My| @0.020,-180° (N·m/m)", "参考", None, "{:.3e}"),
]


def build_comparison(coarse: Optional[dict], med: dict, fine: Optional[dict]) -> dict:
    comp_rows = []
    all_pass = True

    for key, label, crit_str, thresh, _ in METRICS_SPEC:
        row: dict = {"key": key, "label": label, "criterion": crit_str}
        if coarse is not None:
            row["coarse"] = coarse[key]
        row["medium"] = med[key]
        if fine is not None:
            row["fine"] = fine[key]
            diff = rel_diff_pct(fine[key], med[key])
            row["fine_vs_med_pct"] = round(diff, 4)
            if thresh is not None:
                passed = abs(diff) < thresh
                row["pass"] = passed
                if not passed:
                    all_pass = False
            else:
                row["pass"] = None
            if coarse is not None:
                row["gci"] = compute_gci_3mesh(
                    coarse[key], med[key], fine[key],
                    coarse["h_eff_m"], med["h_eff_m"], fine["h_eff_m"],
                )
        comp_rows.append(row)

    spectra = {}
    if fine is not None:
        spectra["fine_vs_medium_w_le_2.00"] = full_spectrum_rms_pct(fine, med, 2.00)
        spectra["fine_vs_medium_w_le_2.10"] = full_spectrum_rms_pct(fine, med, 2.10)
    if coarse is not None:
        spectra["coarse_vs_medium_w_le_2.00"] = full_spectrum_rms_pct(coarse, med, 2.00)
        spectra["coarse_vs_medium_w_le_2.10"] = full_spectrum_rms_pct(coarse, med, 2.10)

    return {
        "metrics": comp_rows,
        "spectra": spectra,
        "all_criteria_passed": all_pass if fine is not None else None,
    }


def render_markdown(coarse: Optional[dict], med: dict, fine: Optional[dict], comp: dict) -> str:
    lines = ["# 空间网格收敛性复核结果汇总", ""]
    lines.append("## 1. 网格规模与质量门控")
    lines.append("")
    lines.append("| 指标 | 粗档 | 中档（现行基准） | 细档 |")
    lines.append("|---|---|---|---|")

    def val_or_dash(d: Optional[dict], k: str, fmt: str = "{}") -> str:
        if d is None or d.get(k) is None:
            return "—"
        return fmt.format(d[k])

    meta_rows = [
        ("DIFF 面元数", "n_diff", "{:,}"),
        ("总表面单元数", "n_surf_elems", "{:,}"),
        ("等效特征尺寸 h (m)", "h_eff_m", "{:.4f}"),
        ("湿表面积 (m²)", "wet_area_m2", "{:.2f}"),
        ("1/7 波长上限频率 (rad/s)", "max_freq_1_7_wl", "{:.3f}"),
        ("最大单元/1/7波长比", "max_ratio_1_7_wl", "{:.4f}"),
        ("Rule #1 忽略数", "rule1_violations", "{}"),
        ("LIS ERROR / FATAL", "lis_errors", "{}"),
        ("AQWA 耗时 (s)", "elapsed_s", "{:.2f}"),
    ]
    for title, k, fmt in meta_rows:
        if k == "lis_errors":
            c_s = f"{coarse['lis_errors']} / {coarse['lis_fatals']}" if coarse else "—"
            m_s = f"{med['lis_errors']} / {med['lis_fatals']}"
            f_s = f"{fine['lis_errors']} / {fine['lis_fatals']}" if fine else "—"
        else:
            c_s = val_or_dash(coarse, k, fmt)
            m_s = val_or_dash(med, k, fmt)
            f_s = val_or_dash(fine, k, fmt)
        lines.append(f"| {title} | {c_s} | {m_s} | {f_s} |")

    lines.extend(["", "## 2. 关键物理量三档互比与 GCI", ""])
    lines.append("| 量 | 粗档 | 中档（现行） | 细档 | 细 vs 中 | 判据 | 判定 | 单调 / GCI_med |")
    lines.append("|---|---|---|---|---|---|---|---|")

    spec_fmt = {k: fmt for k, _, _, _, fmt in METRICS_SPEC}
    for row in comp["metrics"]:
        fmt = spec_fmt[row["key"]]
        c_s = fmt.format(row["coarse"]) if "coarse" in row else "—"
        m_s = fmt.format(row["medium"])
        f_s = fmt.format(row["fine"]) if "fine" in row else "—"
        d_s = f"{row['fine_vs_med_pct']:+.3f}%" if "fine_vs_med_pct" in row else "—"
        p_s = "✓" if row.get("pass") is True else ("✗" if row.get("pass") is False else "—")
        gci = row.get("gci")
        if gci:
            g_s = f"{'是' if gci['monotone'] else '否'} ({gci['status']})"
            if gci.get("gci_med_pct") is not None:
                g_s += f" / {gci['gci_med_pct']:.3f}%"
        else:
            g_s = "—"
        lines.append(f"| {row['label']} | {c_s} | {m_s} | {f_s} | {d_s} | {row['criterion']} | {p_s} | {g_s} |")

    if comp["spectra"]:
        lines.extend(["", "## 3. 全频带 RMS 与 25 浪向激励力汇总", ""])
        lines.append("| 对比组 | A33 RMS | A55 RMS | |Fz|-180° RMS | |My|-180° RMS | RAO_Z RMS | RAO_RY RMS | 25向FK+DIFF中位 |")
        lines.append("|---|---|---|---|---|---|---|---|")
        for name, sp in comp["spectra"].items():
            lines.append(
                f"| `{name}` | {sp['a33_rms_pct']:.3f}% | {sp['a55_rms_pct']:.3f}% | "
                f"{sp['fz_m180_rms_pct']:.3f}% | {sp['my_m180_rms_pct']:.3f}% | "
                f"{sp['rao_z_m180_rms_pct']:.3f}% | {sp['rao_ry_m180_rms_pct']:.3f}% | "
                f"{sp['fkd_all25_median_pct']:.3f}% |"
            )

    diag_line = f"- 诊断项（抵消零点）`B33(0.330)`: 中档 = `{med['b33_033_diag']:.3e}` N·s/m"
    if coarse:
        diag_line += f"，粗档 = `{coarse['b33_033_diag']:.3e}`"
    if fine:
        diag_line += f"，细档 = `{fine['b33_033_diag']:.3e}`"
    lines.extend(["", diag_line])
    if comp["all_criteria_passed"] is not None:
        verdict = "全部预设判据通过（现行中档网格已收敛）" if comp["all_criteria_passed"] else "存在超标项，须按 §7 逐项分析"
        lines.append(f"- **综合结论**：{verdict}")
    return "\n".join(lines) + "\n"


def strip_arrays(d: Optional[dict]) -> Optional[dict]:
    if d is None:
        return None
    return {k: v for k, v in d.items() if k != "_arrays"}


def main() -> int:
    ap = argparse.ArgumentParser(description="Verify single-body spatial mesh convergence from AQWA .LIS outputs.")
    ap.add_argument("--coarse", type=Path, help="Coarse mesh .LIS file")
    ap.add_argument("--medium", type=Path, default=DEFAULT_MED_LIS, help="Medium (baseline) .LIS file")
    ap.add_argument("--fine", type=Path, help="Fine mesh .LIS file")
    ap.add_argument("--dat-coarse", type=Path, help="Optional coarse .dat file")
    ap.add_argument("--dat-medium", type=Path, default=DEFAULT_MED_DAT if DEFAULT_MED_DAT.exists() else None, help="Optional medium .dat file")
    ap.add_argument("--dat-fine", type=Path, help="Optional fine .dat file")
    ap.add_argument("--mes-coarse", type=Path, help="Optional coarse .MES file")
    ap.add_argument("--mes-fine", type=Path, help="Optional fine .MES file")
    ap.add_argument("--out-json", type=Path, help="Optional output JSON path")
    ap.add_argument("--out-md", type=Path, help="Optional output Markdown report path")
    args = ap.parse_args()

    med = parse_lis(args.medium, dat_path=args.dat_medium, ref_dat=args.dat_medium or DEFAULT_MED_DAT)
    coarse = parse_lis(args.coarse, dat_path=args.dat_coarse, mes_path=args.mes_coarse, ref_dat=args.dat_medium or DEFAULT_MED_DAT) if args.coarse else None
    fine = parse_lis(args.fine, dat_path=args.dat_fine, mes_path=args.mes_fine, ref_dat=args.dat_medium or DEFAULT_MED_DAT) if args.fine else None

    comp = build_comparison(coarse, med, fine)
    md = render_markdown(coarse, med, fine, comp)
    print(md)

    payload = {
        "coarse": strip_arrays(coarse),
        "medium": strip_arrays(med),
        "fine": strip_arrays(fine),
        "comparison": comp,
    }
    if args.out_json:
        args.out_json.parent.mkdir(parents=True, exist_ok=True)
        args.out_json.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    if args.out_md:
        args.out_md.parent.mkdir(parents=True, exist_ok=True)
        args.out_md.write_text(md, encoding="utf-8")

    if comp["all_criteria_passed"] is False:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
