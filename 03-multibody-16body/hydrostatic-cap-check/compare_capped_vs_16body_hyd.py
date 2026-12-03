#!/usr/bin/env python3
"""对比“单独补齐切口封盖的单体 AQWA 结果 (.AH1)”与“16 体整体求解结果 (futi_16body.AH1)”中各体的静水回复刚度。

用法 (在工作机或放有 futi_16body.AH1 与 cap_body*.AH1 的目录运行):
  python3 compare_capped_vs_16body_hyd.py --ah16 futi_16body.AH1 --capdir dat
"""

import argparse
import glob
import json
import os
import re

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


def parse_ah1_hyd(path):
    lines = open(path, encoding="latin1", errors="replace").read().splitlines()

    def find_sec(name):
        for i, l in enumerate(lines):
            if l.strip() == name:
                return i
        raise ValueError(f"{path} 缺少节 {name}")

    # 从 COG 到下一节之间的行数直接确定结构体总数 nb
    i_cog = find_sec("COG") + 1
    nb = 0
    while i_cog + nb < len(lines):
        toks = lines[i_cog + nb].split()
        if not toks or not re.match(r"^\d+$", toks[0]):
            break
        nb += 1
    assert nb >= 1, f"未能在 {path} 的 COG 节解析出结构体数量"

    def parse_vec_sec(name, width):
        i0 = find_sec(name) + 1
        out = {}
        for b in range(1, nb + 1):
            toks = lines[i0 + b - 1].split()
            bid = int(toks[0])
            out[bid] = [float(x) for x in toks[1 : 1 + width]]
        return out

    def parse_mat_sec(name):
        i0 = find_sec(name) + 1
        out = {}
        for b in range(1, nb + 1):
            base = i0 + (b - 1) * 6
            mat = []
            bid = None
            for r in range(6):
                toks = lines[base + r].split()
                if r == 0:
                    bid = int(toks[0])
                    vals = [float(x) for x in toks[1:7]]
                else:
                    vals = [float(x) for x in toks[0:6]]
                mat.append(vals)
            out[bid] = mat
        return out

    cog = parse_vec_sec("COG", 3)
    cob = parse_vec_sec("COB", 3)
    disp = {k: v[0] for k, v in parse_vec_sec("DISPLACEMENT", 1).items()}
    hyd = parse_mat_sec("HYDSTIFFNESS")
    return {"nb": nb, "cog": cog, "cob": cob, "disp": disp, "hyd": hyd}


def mat_diff_summary(m16, mcap):
    max_abs = 0.0
    max_ij = (0, 0)
    for r in range(6):
        for c in range(6):
            d = abs(m16[r][c] - mcap[r][c])
            if d > max_abs:
                max_abs = d
                max_ij = (r + 1, c + 1)
    return max_abs, max_ij


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ah16", default="futi_16body.AH1", help="16 体 AH1 文件路径")
    ap.add_argument("--capdir", default=".", help="包含 cap_body*.AH1 的目录")
    ap.add_argument(
        "--out",
        default="cap_vs_16body_hyd_report.json",
        help="输出 JSON 对比报告路径",
    )
    args = ap.parse_args()

    assert os.path.isfile(args.ah16), f"找不到 16 体 AH1 文件: {args.ah16}"
    d16 = parse_ah1_hyd(args.ah16)
    assert d16["nb"] == 16, f"期望 16 体，实际 {d16['nb']}"

    cap_files = sorted(glob.glob(os.path.join(args.capdir, "cap_body*.AH1")))
    if not cap_files:
        cap_files = sorted(glob.glob(os.path.join(args.capdir, "cap_body*.ah1")))
    assert cap_files, f"在 {args.capdir} 未找到任何 cap_body*.AH1 文件"

    print(
        f"=== 16 体开口 ({args.ah16}) vs 补盖封闭单体 ({len(cap_files)} 个) 静水特性对比 ==="
    )
    print(
        f"{'Body':>4s} {'Name':<8s} | {'V_16':>8s} {'V_cap':>8s} {'dV%':>7s} | "
        f"{'K33_16':>10s} {'K33_cap':>10s} | {'K44_16':>11s} {'K44_cap':>11s} | "
        f"{'K55_16':>11s} {'K55_cap':>11s} | {'MaxMatDiff(ij)':>18s}"
    )

    report = {"ah16": args.ah16, "bodies": {}}
    closed_all = {}

    for fp in cap_files:
        m = re.search(r"cap_body(\d+)", os.path.basename(fp), re.IGNORECASE)
        if not m:
            continue
        bid = int(m.group(1))
        dc = parse_ah1_hyd(fp)
        assert dc["nb"] == 1, f"{fp} 不是单体 AH1"

        v16, vcap = d16["disp"][bid], dc["disp"][1]
        dv_pct = (v16 - vcap) / vcap * 100.0
        h16, hcap = d16["hyd"][bid], dc["hyd"][1]
        max_abs, max_ij = mat_diff_summary(h16, hcap)

        print(
            f"{bid:4d} {BODY_NAMES[bid]:<8s} | {v16:8.2f} {vcap:8.2f} {dv_pct:+6.2f}% | "
            f"{h16[2][2]:10.3e} {hcap[2][2]:10.3e} | {h16[3][3]:11.3e} {hcap[3][3]:11.3e} | "
            f"{h16[4][4]:11.3e} {hcap[4][4]:11.3e} | {max_abs:10.3e} ({max_ij[0]},{max_ij[1]})"
        )

        report["bodies"][str(bid)] = {
            "name": BODY_NAMES[bid],
            "disp_16body": v16,
            "disp_capped": vcap,
            "disp_diff_pct": dv_pct,
            "cob_16body": d16["cob"][bid],
            "cob_capped": dc["cob"][1],
            "hyd_16body": h16,
            "hyd_capped": hcap,
            "max_mat_abs_diff": max_abs,
            "max_mat_diff_ij": list(max_ij),
        }
        closed_all[bid] = dc

    # 若 16 个体全部跑完，额外校核封闭单体的总体刚度聚合 vs 单体基准
    if len(closed_all) == 16:
        rho_g = 1025.0 * 9.81
        v_sum = sum(closed_all[b]["disp"][1] for b in range(1, 17))
        k33_sum = sum(closed_all[b]["hyd"][1][2][2] for b in range(1, 17))
        z_tot = -14.940
        k44_agg = k55_agg = 0.0
        for b in range(1, 17):
            h = closed_all[b]["hyd"][1]
            v = closed_all[b]["disp"][1]
            zb = closed_all[b]["cob"][1][2]
            zg = d16["cog"][b][2]
            xg, yg = d16["cog"][b][0], d16["cog"][b][1]
            awp = h[2][2] / rho_g
            iwx = h[3][3] / rho_g - v * (zb - zg)
            iwy = h[4][4] / rho_g - v * (zb - zg)
            k44_agg += rho_g * (iwx + awp * yg * yg + v * (zb - z_tot))
            k55_agg += rho_g * (iwy + awp * xg * xg + v * (zb - z_tot))
        print("\n=== 16 个封闭单体重新聚合对整体单体基准 ===")
        print(f"  SUM DISP = {v_sum:.2f} m3 (基准 20157.80, {(v_sum/20157.80-1)*100:+.3f}%)")
        print(f"  SUM K33  = {k33_sum:.5e} (基准 4.46027e6, {(k33_sum/4.46027e6-1)*100:+.3f}%)")
        print(f"  AGG K44  = {k44_agg:.5e} (基准 5.22930e9, {(k44_agg/5.22930e9-1)*100:+.3f}%)")
        print(f"  AGG K55  = {k55_agg:.5e} (基准 5.22925e9, {(k55_agg/5.22925e9-1)*100:+.3f}%)")
        report["closed_16_aggregate"] = {
            "disp_sum": v_sum,
            "K33_sum": k33_sum,
            "K44_agg": k44_agg,
            "K55_agg": k55_agg,
        }

    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2, ensure_ascii=False)
    print(f"\n[DONE] 对比结果已保存: {args.out}")


if __name__ == "__main__":
    main()
