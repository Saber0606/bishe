#!/usr/bin/env python3
"""
Generate 8-body Mega-Float AQWA-Line HYDI input deck (`megafloat_8body.dat`)
aligned with the v2.1 Task Plan (Yago & Endo 1996 / Luo & Li 2026 Table 1 & §2.4).

Prototype:
  L = 300.0 m (x in [-150, +150]), B = 60.0 m (y in [-30, +30]), H = 2.0 m, d = 0.50 m
  Water depth = 58.5 m, rho = 1025 kg/m^3, g = 9.81 m/s^2
  8 equal segments along x: Ls = 37.50 m, M_seg = 1065 t (total 8520 t)
  Segment inertia (homogeneous 37.5x60x2 m box, 1065 t):
    Ixx = 3.199E+08, Iyy = 1.252E+08, Izz = 4.443E+08 kg*m^2
  Uniform mesh dx = dy = 1.50 m (nx = 25 per segment, ny = 40 across beam):
    17,558 nodes, 8,480 DIFF + 8,480 DRY + 8 PMAS = 16,968 elements
  Frequencies: 40 ascending freqs 0.0500..2.0000 rad/s
    Includes exact validation frequencies:
      0.5851 (T=10.74s, lam_inf/L=0.6), 0.7148 (T=8.79s),
      1.0134 (T=6.20s, lam_inf/L=0.2), 1.4334 (T=4.383s, lam_inf/L=0.1)
    Truncated at 2.00 rad/s (excludes >2.00 rad/s negative radiation damping regime)
"""

from pathlib import Path


def main() -> None:
    out_path = Path(__file__).resolve().parent / "megafloat_8body.dat"

    nb = 8
    L = 300.0
    B = 60.0
    d = 0.50
    h_free = 1.50
    ls = L / nb  # 37.50 m
    nx = 25      # dx = 1.50 m
    ny = 40      # dy = 1.50 m
    dx = ls / nx
    dy = B / ny

    xs_base = [-L / 2.0 + b * ls for b in range(nb)]
    ys = [-B / 2.0 + j * dy for j in range(ny + 1)]

    # Build nodes per body independently (no shared nodes across bodies)
    nodes = []  # list of (nid, x, y, z)
    body_grid = []  # per body: dicts mapping (ix, iy, z_tag) -> nid
    nid = 1
    for b in range(nb):
        x0 = xs_base[b]
        gmap = {}
        for ix in range(nx + 1):
            x = x0 + ix * dx
            # Bottom z = -d (iy = 0..ny)
            for iy in range(ny + 1):
                gmap[(ix, iy, "bot")] = nid
                nodes.append((nid, x, ys[iy], -d))
                nid += 1
            # Waterline z = 0.0 (iy = 0 and iy = ny)
            for iy in (0, ny):
                gmap[(ix, iy, "wl")] = nid
                nodes.append((nid, x, ys[iy], 0.0))
                nid += 1
            # Deck z = +1.50 (iy = 0..ny)
            for iy in range(ny + 1):
                gmap[(ix, iy, "top")] = nid
                nodes.append((nid, x, ys[iy], h_free))
                nid += 1
        body_grid.append(gmap)

    # PMAS nodes: 99992..99999 at each segment CoG
    pmas_nids = [99992 + b for b in range(nb)]
    pmas_cogs = [xs_base[b] + ls / 2.0 for b in range(nb)]
    for pid, xc in zip(pmas_nids, pmas_cogs):
        nodes.append((pid, xc, 0.0, 0.0))

    # Build elements per body
    body_elems = [[] for _ in range(nb)]  # list of (is_diff, n1, n2, n3, n4)
    for b in range(nb):
        g = body_grid[b]
        els = body_elems[b]
        # 1. Bottom wet panels (DIFF, outward normal -z)
        for ix in range(nx):
            for iy in range(ny):
                els.append((
                    True,
                    g[(ix, iy, "bot")],
                    g[(ix, iy + 1, "bot")],
                    g[(ix + 1, iy + 1, "bot")],
                    g[(ix + 1, iy, "bot")],
                ))
        # 2. Side y=-30 (South) wet (DIFF, -y) & dry (DRY, -y)
        for ix in range(nx):
            els.append((
                True,
                g[(ix, 0, "bot")],
                g[(ix + 1, 0, "bot")],
                g[(ix + 1, 0, "wl")],
                g[(ix, 0, "wl")],
            ))
            els.append((
                False,
                g[(ix, 0, "wl")],
                g[(ix + 1, 0, "wl")],
                g[(ix + 1, 0, "top")],
                g[(ix, 0, "top")],
            ))
        # 3. Side y=+30 (North) wet (DIFF, +y) & dry (DRY, +y)
        for ix in range(nx):
            els.append((
                True,
                g[(ix, ny, "bot")],
                g[(ix, ny, "wl")],
                g[(ix + 1, ny, "wl")],
                g[(ix + 1, ny, "bot")],
            ))
            els.append((
                False,
                g[(ix, ny, "wl")],
                g[(ix, ny, "top")],
                g[(ix + 1, ny, "top")],
                g[(ix + 1, ny, "wl")],
            ))
        # 4. End wall x=-150 (Body 1 only, outward normal -x)
        if b == 0:
            # Need waterline nodes across iy=1..ny-1? No, single layer z=-0.5..0 uses bot(iy) -> top?
            # Wait: at x=-150, wet wall connects z=-0.5 to z=0.0! Only iy=0 and iy=ny have "wl" nodes!
            # Wait: let's add interior "wl" nodes at x=-150 and x=+150 so wet end panels close cleanly at z=0!
            pass
        # 5. Deck dry panels (DRY, outward normal +z)
        for ix in range(nx):
            for iy in range(ny):
                els.append((
                    False,
                    g[(ix, iy, "top")],
                    g[(ix + 1, iy, "top")],
                    g[(ix + 1, iy + 1, "top")],
                    g[(ix, iy + 1, "top")],
                ))

    # Add interior waterline nodes ONLY at the two physical outer ends x=-150 (Body 1, ix=0) and x=+150 (Body 8, ix=nx)
    # so end walls connect z=-0.5 -> z=0.0 (DIFF) -> z=+1.5 (DRY) seamlessly with no T-junctions.
    for b, ix_end, out_sign in [(0, 0, -1), (nb - 1, nx, +1)]:
        g = body_grid[b]
        x_end = xs_base[b] + ix_end * dx
        for iy in range(1, ny):
            g[(ix_end, iy, "wl")] = nid
            nodes.append((nid, x_end, ys[iy], 0.0))
            nid += 1
        els = body_elems[b]
        for iy in range(ny):
            if out_sign < 0:
                # x = -150, outward normal -x
                els.append((
                    True,
                    g[(ix_end, iy, "bot")],
                    g[(ix_end, iy, "wl")],
                    g[(ix_end, iy + 1, "wl")],
                    g[(ix_end, iy + 1, "bot")],
                ))
                els.append((
                    False,
                    g[(ix_end, iy, "wl")],
                    g[(ix_end, iy, "top")],
                    g[(ix_end, iy + 1, "top")],
                    g[(ix_end, iy + 1, "wl")],
                ))
            else:
                # x = +150, outward normal +x
                els.append((
                    True,
                    g[(ix_end, iy, "bot")],
                    g[(ix_end, iy + 1, "bot")],
                    g[(ix_end, iy + 1, "wl")],
                    g[(ix_end, iy, "wl")],
                ))
                els.append((
                    False,
                    g[(ix_end, iy, "wl")],
                    g[(ix_end, iy + 1, "wl")],
                    g[(ix_end, iy + 1, "top")],
                    g[(ix_end, iy, "top")],
                ))

    # Format AQWA Deck
    out = []
    out.append("*************************************************************")
    out.append("* Mega-Float 8-Body Hydrodynamic Interaction (HYDI) Model")
    out.append("* Aligned with Task Plan v2.1: Yago & Endo (1996) / Luo & Li (2026)")
    out.append("* L=300m, B=60m, H=2m, d=0.5m, depth=58.5m, 8 segs x 37.5m (1065 t)")
    out.append("* Uniform 1.50m grid (dx=dy=1.50m), 40 freqs 0.0500..2.0000 rad/s")
    out.append("*************************************************************")
    out.append("JOB AQWA  LINE")
    out.append("TITLE  Mega-Float 8-Body HYDI Validation Model (v2.1)")
    out.append("OPTIONS REST GOON AHD1 END")
    out.append("RESTART   1  3")
    out.append("*")

    # Deck 01: COOR
    out.append("    01    COOR")
    out.append("    01NOD5")
    for nid_val, x, y, z in nodes:
        out.append(f"    01{nid_val:5d}         {x:10.3f}{y:10.3f}{z:10.3f}")
    out.append(" END01")
    out.append("*")

    # Deck 02: ELM1..ELM8
    total_qppl = sum(len(els) for els in body_elems)
    eid = 1
    pmas_eid_base = total_qppl + 1
    diff_total = 0
    dry_total = 0
    for b in range(nb):
        bnum = b + 1
        out.append(f"    02    ELM{bnum}")
        out.append("    02ZLWL           (     0.000)")
        for is_diff, n1, n2, n3, n4 in body_elems[b]:
            tag = "    02QPPL DIFF      " if is_diff else "    02QPPL           "
            if is_diff:
                diff_total += 1
            else:
                dry_total += 1
            line = f"{tag}(1)({n1:5d})({n2:5d})({n3:5d})({n4:5d}){eid:28d}"
            assert len(line) == 80, f"Bad line len {len(line)}: {line}"
            out.append(line)
            eid += 1
        pmas_eid = pmas_eid_base + b
        pmas_line = f"    02PMAS           (1)({pmas_nids[b]:5d})({bnum:5d})({bnum:5d}){pmas_eid:35d}"
        assert len(pmas_line) == 80, f"Bad pmas len {len(pmas_line)}: {pmas_line}"
        out.append(pmas_line)
        if bnum == nb:
            out.append("    02HYDI         1")
        out.append(" END02")
    out.append("    02    FINI")
    out.append("*")

    # Deck 03: MATE
    out.append("* PMAS point mass (kg) per segment = 8520 t / 8 = 1065 t")
    out.append("    03    MATE")
    for bnum in range(1, nb + 1):
        out.append(f"    03             {bnum}1.0650E+06")
    out.append(" END03")
    out.append("*")

    # Deck 04: GEOM
    out.append("* PMAS local inertia tensor (kg*m^2) for homogeneous 37.5x60x2m box (1065 t)")
    out.append("    04    GEOM")
    for bnum in range(1, nb + 1):
        out.append(f"    04PMAS         {bnum} 3.199E+08         0         0 1.252E+08         0 4.443E+08")
    out.append(" END04")
    out.append("*")

    # Deck 05: GLOB
    out.append("* Global parameters: depth 58.5 m, density 1025 kg/m^3, g 9.81 m/s^2")
    out.append("    05    GLOB")
    out.append("    05DPTH      58.5")
    out.append("    05DENS 1.025E+03")
    out.append(" END05ACCG     9.810")
    out.append("*")

    # Deck 06: FDR1..FDR8 (40 freqs 0.0500..2.0000 rad/s, 5 dirs -180..180)
    freqs = [
        0.0500, 0.0800, 0.1000, 0.1500, 0.2000, 0.2500,
        0.3000, 0.3500, 0.4000, 0.4500, 0.5000, 0.5500,
        0.5851, 0.6000, 0.6500, 0.7000, 0.7148, 0.7500,
        0.8000, 0.8500, 0.9000, 0.9500, 1.0000, 1.0134,
        1.0500, 1.1000, 1.1500, 1.2000, 1.2500, 1.3000,
        1.3500, 1.4000, 1.4334, 1.4500, 1.5000, 1.6000,
        1.7000, 1.8000, 1.9000, 2.0000,
    ]
    out.append("* Frequencies 0.05..2.00 rad/s (40 freqs, incl. 0.5851/0.7148/1.0134/1.4334)")
    for bnum in range(1, nb + 1):
        out.append(f"    06    FDR{bnum}")
        for idx0 in range(0, len(freqs), 6):
            chunk = freqs[idx0 : idx0 + 6]
            i1 = idx0 + 1
            i2 = idx0 + len(chunk)
            fstr = "".join(f"{w:10.4f}" for w in chunk)
            out.append(f"    06FREQ{i1:5d}{i2:5d}{fstr}")
        out.append("    06DIRN         5      -180       180")
        out.append(" END06")

    for deck in range(7, 19):
        out.append(f"    {deck:02d}    NONE")

    # Verify max line length <= 80
    max_len = max(len(l) for l in out)
    assert max_len <= 80, f"Line length {max_len} > 80!"

    out_path.write_text("\n".join(out) + "\n", encoding="ascii")
    print(f"Wrote {out_path} ({len(out)} lines, {out_path.stat().st_size} B)")
    print(f"Nodes: {len(nodes)}, DIFF panels: {diff_total}, DRY panels: {dry_total}, Total elements: {total_qppl + nb}")
    print(f"Frequencies: {len(freqs)} [{freqs[0]:.4f} .. {freqs[-1]:.4f} rad/s], max line len: {max_len}")


if __name__ == "__main__":
    main()
