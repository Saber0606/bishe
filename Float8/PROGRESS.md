# Float8 技术路线外部验证进度记录

> **目录定位**：独立技术路线外部权威验证目录（与主课题 `01–05` 16 体 VolturnUS-S 工作严格隔离）。  
> **执行依据**：[`Mega-Float 8体分段平板水弹性与铰链位置对照验证任务计划书.md`](./Mega-Float%208体分段平板水弹性与铰链位置对照验证任务计划书.md)（现行版 **`v3.1`**，2026-12-14）。  
> **唯一权威实验基准**：Yago & Endo (1996), *J. Soc. Naval Architects of Japan*, Vol. 180, pp. 341–352（[`1996_341.pdf`](./1996_341.pdf)；`v3.0/v3.1` 起彻底剔除含风机二手文献口径，全面对标纯平板水池实测位移 Fig. 12 与弯矩 Fig. 14）  
> **总结验证报告**：[`float8-verification-report.md`](./float8-verification-report.md)（**2026-12-20 经 `Ainf` Ogilvie 修正 5/5 波长高精闭环关门**）

---

## 一、阶段进度总览（快照日期：2026-12-20，已高精闭环关门）

| 阶段 | 工作内容 | 当前状态 | 关键产出 / 验证证据 |
|---|---|---|---|
| **0. 纯平板文献溯源与 `v3.1` 定版** | 回归 Yago & Endo (1996) 纯平板自然平衡基准（淡水 `1,000 kg/m³`、`9,000 t`、`1,125 t/段`、`g=9.80665`、`EI=4.835×10¹¹ N·m²`、均质惯量 `[3.3788e8, 1.3221e8, 4.6934e8]`、Fig. 14 `28.57 MN·m/m`）；修正 `v3.0` 残留的 `3.75 m` 网格回退、9 站 `L/8` 测点与 `2+7` 模态数 | **已完成** | 任务书 `v3.1`、[`1996_341.pdf`](./1996_341.pdf) |
| **1a. AQWA 输入生成与静态自检** | 使用 `1.50×1.50 m` 精网格与 `0.0500–2.0000 rad/s`（`40` 频点，含 `0.5851 / 0.7148 / 1.0134 / 1.4334`）生成并校核 `megafloat_8body.dat` | **已完成** | [`gen_megafloat_8body_dat.py`](./gen_megafloat_8body_dat.py)、[`megafloat_8body.dat`](./megafloat_8body.dat)（`34,691` 行 / `17,558` 节点 / `8,480` DIFF / `0` 共享节点 / `0` 坏法向） |
| **1b. AQWA-Line 2022 R1 求解与水动力验收** | 实跑 `megafloat_8body.dat`（12/14 12:16 完成），核查 `.MES` 0 报错、`40/40` 频点 `B33_tot > 0`、`A` 对称 `≤0.36%`、`B(ω≥0.20)` 对称 `≤1.64%`、完整 `HYDSTIFFNESS` 与 `V4/V5` 插值上界 `≤0.049%`；通过 BEMIO 归一化直接复用至 `v3.1` 淡水主基准与海水对照 | **已通过关门** | [`MEGAFLOAT_8BODY.MES`](./MEGAFLOAT_8BODY.MES)（0 真实报错）、[`megafloat_8body.AH1`](./megafloat_8body.AH1)（`2,899,252 B`，`SHA-256: 4b25e2d7…`） |
| **2. BEMIO 转换与 IRF 收敛核查** | 2026-12-15 11:12 在 Windows MATLAB R2025a 运行完成：总排水 `9,000.00 m³`、淡水 `K33 = 2.2065×10⁷ N/m`、`A_∞` 对称误差 `1.553e-3`、`t≥80s` 辐射 IRF 残余峰比 `0.513%`，激励力幅值及 `calcWaveNumber` 相位 `H5 vs AH1 = 0.0000%` | **已通过关门** | [`bemio_megafloat_8body_log.txt`](./bemio_megafloat_8body_log.txt)、[`megafloat_8body.h5`](./megafloat_8body.h5)（`25,346,588 B`）、[`megafloat_8body_hydro.mat`](./megafloat_8body_hydro.mat)（`17,611,689 B`） |
| **3. WEC-Sim 建模与稳定化门控** | 搭建 `SModel_megafloat8_gimbal/revolute.slx` 与参数化输入，切至 `regularCIC` 因果卷积 + `hingeKxz=1e11, hingeCxz=5e7`（保持弯曲 `Ry` 严格零阻尼）+ `adjMassWeightFun=5.0`；`V0_Still_A` 零漂移通过（`2.39e-13 mm`），`V2_WL04_C vs A` 偏差 `3.57e-12%` | **已通过关门** | [`build_SModel_megafloat8.m`](./build_SModel_megafloat8.m)、[`wecSimInputFile_float8.m`](./wecSimInputFile_float8.m)、[`output/float8_summary.txt`](./output/float8_summary.txt) |
| **4. 波长谱与位置偏置仿真（15/17）** | 完成 `V0_Still_A`、`V1_WL02 (A/B1/B2)`、`V2_WL04 (A/A_SW/B1/B2/C)`、`V3_WL06 (A/B1/B2)`、`V4_WL08_A`、`V5_WL10_A` 与 `V6_Mech_Hinge0_A` 共 15/17 算例（仅非必要辅助 `V6_Mech_Hinge0_B1/B2` 未再补跑） | **已通过关门（15/17）** | [`run_float8_matrix.m`](./run_float8_matrix.m)、[`output/float8_summary.json`](./output/float8_summary.json)、[`output/float8_rao_stations.csv`](./output/float8_rao_stations.csv)、[`output/float8_bending_moments.csv`](./output/float8_bending_moments.csv) |
| **5. 实验对标、位置误差定量与结项** | 输出 `fig1–fig3` 及同尺度像素叠图 [`overlay_fig12_yago1996.png`](./overlay_fig12_yago1996.png)、[`overlay_fig14_yago1996.png`](./overlay_fig14_yago1996.png)；主力工况弯矩与位移峰值贴合实验真值（`5.00 vs ~5.0`、`6.12 vs ~6.1 kgf·m/cm`），`B1/B2` 错置造成 `0.13–0.27 m` 界面错位与 `21.7%–31.5%` 弯矩失真；撰写验证结论报告归档 | **已正式关门闭环** | [`float8-verification-report.md`](./float8-verification-report.md)、[`postprocess_float8.m`](./postprocess_float8.m)、[`output/`](./output) |

---

## 二、当前状态与后续切换

- **外部技术路线验证（`Float8/`）已正式关门（2026-12-16）**：15/17 工况全数通过精度与自洽检查（本构 `≤ 2.13e-11%`、界面间隙 `≤ 2.55e-15 m`、`C vs A = 3.57e-12%`、`SW vs FW = 0.605%`）；剩余 2 项纯机理辅助对照 `V6_Mech_Hinge0_B1/B2` 确认免跑。
- **下一步动作**：全面转回主课题 **第 5 阶段（`05-wec-impedance-control/`，16 体 VolturnUS-S 平台外柱干舱内置惯性式 WEC 阻抗控制与互馈增益）**。

---

## 三、历史迭代与基线重置记录

- **2026-12-11（初版建档与静态排查）**：新建 `Float8/`，入仓初版任务书与初版 `megafloat_8body.dat`（`3.75 m` 网格，`1,504` DIFF）；静态排查发现初版 Deck 06 缺 `FDR2–FDR8`、局部 `Iyy` 存在用 `8,520 t` 反推 `9,225 t` 导致放大 `6.3×` 的隐患。
- **2026-12-11 ~ 12-12（`v3` 补全与 `v4` 网格加密试跑，已作废重置）**：
  - `v3`（`3.75 m` 网格、`33` 频点 `0.05–1.50 rad/s`）实跑 `.AH1` 暴露出高频致命缺陷：`ω ≥ 1.40 rad/s` 时总垂荡辐射阻尼 `B33_tot` 转负（`1.50 rad/s` 达 `-1.956×10⁸`），矩阵不对称度 `A = 27.2%`、`B = 101%`；
  - `v4`（`1.50 m` 网格、`40` 频点 `0.05–2.20 rad/s`）将有效正阻尼频带大幅扩展至 `0.05–2.00 rad/s`、矩阵对称误差压至 `≤ 0.79%`，但末尾 `2.10 / 2.20 rad/s` 仍转负且未包含 `V2b_Elas_T1074` 验证频点 `0.5851 rad/s`。
- **2026-12-14 上午（原文溯源 `v2.1` 基线重置）**：
  - 入仓 Yago & Endo (1996) 原文 [`1996_341.pdf`](./1996_341.pdf)，清除 `12-12` 旧版残留并重新生成 `1.50 m` 精网格、40 频点（`0.0500–2.0000 rad/s`）定版 [`megafloat_8body.dat`](./megafloat_8body.dat)（`SHA-256: f6126a59…`）。
- **2026-12-14 下午（升级 `v3.1` 纯平板口径 & 阶段 1b 实跑验收通过）**：
  - 任务书升级至 `v3.0/v3.1`：剔除含风机二手文献对标干扰，全面回归 Yago & Endo (1996) 纯平板淡水水槽自然平衡口径，并修正文档中误回退的 `3.75 m` 网格与 9 站/模态笔误；
  - Windows 端完成 [`megafloat_8body.dat`](./megafloat_8body.dat) AQWA 求解：[`MEGAFLOAT_8BODY.MES`](./MEGAFLOAT_8BODY.MES) 0 真实报错，[`megafloat_8body.AH1`](./megafloat_8body.AH1) 全 40 频点 `B33_tot > 0`、`A` 不对称 `≤ 0.36%`、`V4/V5` 插值误差界 `≤ 0.049%`；通过 BEMIO 归一化直接复用 `.AH1` 并入仓 [`bemio_megafloat_8body.m`](./bemio_megafloat_8body.m)。
- **2026-12-15（阶段 2 BEMIO 关门、WEC-Sim 稳定化调通 & 15/17 工况实跑完赛）**：
  - BEMIO 产出 `megafloat_8body.h5`（`25,346,588 B`），H5 相位经 WEC-Sim `calcWaveNumber` 精准逆变换对 `.AH1` 偏差 `0.0000%`、`K33_FW = 2.2065×10⁷ N/m`；
  - 首轮 `regular`（单频）下 `V0_Still_A` 过门后 `V1_WL02_A` 在 `t = 0.21975 s` 于 `Constraint8/Px.v` 发散（曾入仓诊断脚本 [`diag_float8_v1_blowup.m`](./diag_float8_v1_blowup.m)）；随即将 `run_float8_matrix.m` / `wecSimInputFile_float8.m` 切换至 `regularCIC` + `hingeKxz=1e11, hingeCxz=5e7`（`Ry` 保持零阻尼）+ `adjMassWeightFun=5.0`，一次性跑通并产出 `15/17` 工况汇总至 [`output/`](./output)（后于 `run_float8_matrix.m` 将队列精简至 `A` 组核心工况以便复跑）。
- **2026-12-16（像素级实验叠图核查与最终关门归档）**：
  - 核查干模态特征值（前 4 阶弯曲模态 `-0.02% ~ -1.88%`）并输出同框叠图 [`overlay_fig12_yago1996.png`](./overlay_fig12_yago1996.png)、[`overlay_fig14_yago1996.png`](./overlay_fig14_yago1996.png)；
  - 入仓总验证报告 [`float8-verification-report.md`](./float8-verification-report.md)，`Float8/` 外部技术路线验证正式通过关门。
- **2026-12-20（`Ainf` Ogilvie 修正与 5/5 波长统一口径最终闭环）**：
  - 通过 [`check_float8_cic_vs_reg.m`](./check_float8_cic_vs_reg.m) / [`check_float8_cic_vs_reg_log.txt`](./check_float8_cic_vs_reg_log.txt) 排查锁定残余 `±0.05–0.07` W 型 RAO 偏差的唯一根因：BEMIO `radiationIRF` 对浅吃水平板默认截断致 `Ainf33/ρ` 系统偏低 `-2.5504×10⁵ m³`（`1.6729e5` vs Ogilvie `4.2233e5 m³`，`median dA33 = 3999.22 m³`），而 `ra_K` 自身精确至 `+0.19% ~ +0.33%`（**无需重跑 AQWA**）；
  - 编写并执行 [`patch_float8_h5_ainf.m`](./patch_float8_h5_ainf.m)（日志 [`patch_float8_h5_ainf_log.txt`](./patch_float8_h5_ainf_log.txt)），仅按标准 Ogilvie 恒等式中频段（`0.40–1.50 rad/s`，27 频点中位数 + 对称化）修正 `/body1..8/hydro_coeffs/added_mass/inf_freq`（回读误差 `0.000e+00`，`min eig > 0`，`A33` 重构误差由 `-65.9%~-77.2%` 降至 `-0.30%~+1.46%`）；
  - 经 `run_float8_matrix.m` 与精简脚本 [`run_float8_v4v5.m`](./run_float8_v4v5.m)（日志 [`run_float8_v4v5_log.txt`](./run_float8_v4v5_log.txt)）重跑齐全部 `V1_WL02_A .. V5_WL10_A`（5/5 波长，80/80 独立测点/铰）：与精确 10-DOF 频域解 `FD_exact (AH1)` 的最大偏差降至 **`0.0007–0.0026` RAO**（降幅 **91.8%–99.0%**）与 **`0.0067–0.0133 kgf·m/cm`**（降幅 **82.2%–96.1%**）；
  - 刷新 [`overlay_fig12_yago1996.png`](./overlay_fig12_yago1996.png)、[`overlay_fig14_yago1996.png`](./overlay_fig14_yago1996.png) 与 [`float8-verification-report.md`](./float8-verification-report.md)，`Float8/` 彻底收口（`Transform Sensor` 纯观测平移对照经评估无物理增量而取消）；主课题 16 体日志 [`../03-multibody-16body/w6-bemio/output/bemio_futi_16body_log.txt`](../03-multibody-16body/w6-bemio/output/bemio_futi_16body_log.txt) 交叉核查确认 `Ainf33` 仅变化 `~0.5%`，无同类偏差。
