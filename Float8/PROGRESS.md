# Float8 技术路线外部验证进度记录

> **目录定位**：独立技术路线外部权威验证目录（与主课题 `01–05` 16 体 VolturnUS-S 工作严格隔离）。  
> **执行依据**：[`Mega-Float 8体分段平板水弹性与铰链位置对照验证任务计划书.md`](./Mega-Float%208体分段平板水弹性与铰链位置对照验证任务计划书.md)（现行版 **`v3.1`**，2026-12-14）。  
> **唯一权威实验基准**：Yago & Endo (1996), *J. Soc. Naval Architects of Japan*, Vol. 180, pp. 341–352（[`1996_341.pdf`](./1996_341.pdf)；`v3.0/v3.1` 起彻底剔除含风机二手文献口径，全面对标纯平板水池实测位移 Fig. 12 与弯矩 Fig. 14）

---

## 一、阶段进度总览（快照日期：2026-12-14 下午）

| 阶段 | 工作内容 | 当前状态 | 关键产出 / 验证证据 |
|---|---|---|---|
| **0. 纯平板文献溯源与 `v3.1` 定版** | 回归 Yago & Endo (1996) 纯平板自然平衡基准（淡水 `1,000 kg/m³`、`9,000 t`、`1,125 t/段`、`g=9.80665`、`EI=4.835×10¹¹ N·m²`、均质惯量 `[3.3788e8, 1.3221e8, 4.6934e8]`、Fig. 14 `28.57 MN·m/m`）；修正 `v3.0` 残留的 `3.75 m` 网格回退、9 站 `L/8` 测点与 `2+7` 模态数 | **已完成** | 任务书 `v3.1`、[`1996_341.pdf`](./1996_341.pdf) |
| **1a. AQWA 输入生成与静态自检** | 使用 `1.50×1.50 m` 精网格与 `0.0500–2.0000 rad/s`（`40` 频点，含 `0.5851 / 0.7148 / 1.0134 / 1.4334`）生成并校核 `megafloat_8body.dat` | **已完成** | [`gen_megafloat_8body_dat.py`](./gen_megafloat_8body_dat.py)、[`megafloat_8body.dat`](./megafloat_8body.dat)（`34,691` 行 / `17,558` 节点 / `8,480` DIFF / `0` 共享节点 / `0` 坏法向） |
| **1b. AQWA-Line 2022 R1 求解与水动力验收** | 实跑 `megafloat_8body.dat`（12/14 12:16 完成），核查 `.MES` 0 报错、`40/40` 频点 `B33_tot > 0`、`A` 对称 `≤0.36%`、`B(ω≥0.20)` 对称 `≤1.64%`、完整 `HYDSTIFFNESS` 与 `V4/V5` 插值上界 `≤0.049%`；通过 BEMIO 归一化直接复用至 `v3.1` 淡水主基准与海水对照 | **已通过关门** | [`MEGAFLOAT_8BODY.MES`](./MEGAFLOAT_8BODY.MES)（0 真实报错）、[`megafloat_8body.AH1`](./megafloat_8body.AH1)（`2,899,252 B`，`SHA-256: 4b25e2d7…`） |
| **2. BEMIO 转换与 IRF 收敛核查** | 已编写 `bemio_megafloat_8body.m`，待 Windows MATLAB R2025a（同目录放置 `MEGAFLOAT_8BODY.LIS` + `.AH1`）生成并核查 `megafloat_8body.h5`、`K33 = 2.2065×10⁷ N/m` 与 IRF 尾端收敛性 | **脚本已就绪，待运行** | [`bemio_megafloat_8body.m`](./bemio_megafloat_8body.m) |
| **3. WEC-Sim 建模与位置对照组** | 搭建 8 体 7 铰模型（`A` 真实切面 / `B1` 上游重心 / `B2` 下游重心 / `C` 单轴 Revolute），完成 4 项 `initial position` 红线与零外力 `V0_Still`（`\|Heave\| < 0.1 mm`）验证 | **未开始** | 依赖阶段 2（`.h5` 生成后立即编写） |
| **4. 全工况波长谱仿真** | 跑通 `V0_Still` + `V1_WL02`..`V5_WL10`（`λ∞/L = 0.2..1.0`）+ `V6_Mech_Hinge0` + 海水 `ρ=1025 (9,225 t)` 灵敏度对照 | **未开始** | 依赖阶段 3 |
| **5. 双尺度定量对标与出图** | 输出 `9` 站垂向 RAO（Fig. 12）、全截面纵向弯矩（Fig. 14 双纵轴）及 `A vs B1/B2` 位置敏感性 4 张高清核心对比图 | **未开始** | 依赖阶段 4 |

---

## 二、当前待办清单（按依赖顺序）

1. **[当前第一顺位 / Saber 执行]** 在 Windows MATLAB（R2025a，已加载 WEC-Sim 路径）中，把本轮 AQWA 产出的 `MEGAFLOAT_8BODY.LIS` 与 [`megafloat_8body.AH1`](./megafloat_8body.AH1)、[`bemio_megafloat_8body.m`](./bemio_megafloat_8body.m) 置于同一目录并运行 `bemio_megafloat_8body`（**注意：`readAQWA` 强依赖 `.LIS` 与 `.AH1` 同在**）；跑完后将生成的 `megafloat_8body.h5` 与 `bemio_megafloat_8body_log.txt` 放回 `Float8/`。
2. **[AI 执行]** 收到 `.h5` 与日志后核对阶段 2 IRF 衰减与刚度还原，随即编写 `Float8` 专属 WEC-Sim 建模与批处理脚本（设 `simu.rho = 1000`, `g = 9.80665`, `1,125 t/段` 淡水主基准，兼跑海水对照及 `A/B1/B2/C` 对照组）。
3. **[AI 执行]** 复核全工况时域稳态统计窗，生成 4 张直接用于论文与导师汇报的双尺度对标图。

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
