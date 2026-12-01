# 网格收敛性（空间面元）验证任务书（V2 修订版）

> **版本与修订说明（V2，2026-12-01，基于 `futi.db` 实库解析与 `FUTI_LOWFREQ.LIS` 核查修订）**：
> 原 V1（2026-11-28）编写时未见到工作机本地 `.db`，误以为建模脚本完全丢失并按常规假设编写了 `ESIZE` + `ALLSEL` 重划与直接抄回 Deck 03+ 规则。2026-12-01 对实际模型 `futi.db`（5,701,632 B，ANSYS 2022 R1）只读解析后，完整提取出了内嵌的原始 APDL 命令流并修补了以下 **4 处关键陷阱**：
> 1. **必须带选面过滤重划**：`futi.db` 在 `Z=0` 做了 `VSBW,ALL` 切分且保留 `+15 m` 顶盖，原脚本用 `ASEL, S, EXT` + `ASEL, U, LOC, Z, Z_deck` 排除内部水平面和顶盖；直接用 V1 的 `ALLSEL,ALL` + `AMESH,ALL` 会划错模型；
> 2. **尺寸控制确定为 `AESIZE, ALL, 1.3`**：现行中档基础尺寸为 **`1.3 m`**（非 `ESIZE` / `LESIZE`），重划必须用 `AESIZE, ALL, <尺寸>` 覆盖，粗/细两档直接定为 **`1.82 m`（×1.4）** 与 **`0.91 m`（×0.7）**；
> 3. **质量点 `99999` 与 `02PMAS` 不在 `futi.db` 内**：系 `anstoaqwa` 导出后加进 `futi_lowfreq.dat`；改由配套脚本 [`build-mesh-dat.py`](build-mesh-dat.py) 自动注入 `0199999`、`02ZLWL`、`02PMAS` 并做几何防错检查与 Deck 03–08 逐字拼接；
> 4. **指标口径消歧与 GCI/频带增强**：修正 `K55` 水动力分解公式（`K55_total + ρgVz_G`）、明确 `A55` 在 LIS 中已绕重心无需二次换算、避开 `B33(0.330)` 抵消零点（`-1.93E+02`）防假超标、增加粗档 `1/7` 波长上限跟踪及 `ω=1.50 rad/s` 中高频测点与全频带 RMS / Roache GCI，并固化于验收脚本 [`verify-mesh-convergence.py`](verify-mesh-convergence.py)。

状态：**任务已下达（2026-11-28，V2 更新于 2026-12-01）**，待在 Windows 工作机执行。执行者：Saber 指定的本地 AI（在其工作机上操作 ANSYS/AQWA）；验收者：青（Muse）——执行者同步回仓后，青使用 `verify-mesh-convergence.py` 与 `build-mesh-dat.py` 从 `.LIS`/`.dat` 独立复提验收，不以执行者的自报结论为准。
口径：只做整体单体纯浮体，粗/中/细三档；不重建几何，不重做 16 体切分，不跑 BEMIO、不进 WEC-Sim。
背景：现行模型全程只用过一张网格（`DIFF 5,454`、表面总单元 `6,943`、`AESIZE = 1.3 m`），从未做过空间网格收敛性分析。已有的只是：网格适用频率上限检查（`2.378 rad/s > 2.10 rad/s`）、GATE 1A 对 NREL 基准 15 项对照、频率分辨率收敛（`Δω=0.0005`，抽查 `0.00025`）——三者都不是空间面元收敛。本任务补这一项，结论补进阶段 1 / GATE 1A 作为附录，不改变任何现有结论和 16 体口径。
源文件：`01-single-body-validation/output/futi_lowfreq.dat`（927,444 B）与其输出 `FUTI_LOWFREQ.LIS`（5,095,547 B），均在本仓库内。

## 0. 前置条件与 `futi.db` 实库基线（已核实）

- [ ] 原始 APDL 数据库文件 `futi.db`（ANSYS Release 2022 R1, Build 22.1）在工作机本地。2026-12-01 只读解析已证实该库内含：
  - 几何建模型参：`R_cent=5.00`, `R_out=6.25`, `L_rad=51.75`, `W_pont=12.50`, `Z_keel=-20.00`, `Z_ptop=-13.00`, `Z_deck=15.00`（`VADD, ALL` 后 `VSBW, ALL` 在 `Z=0` 切分）；
  - 单元与网格：`ET, 1, SHELL181`（面网格，非体网格）；`ASEL, S, EXT` + `ASEL, U, LOC, Z, Z_deck`；`AESIZE, ALL, 1.3`；`MSHAPE, 0, 2D`；`MSHKEY, 0`；
  - 实库网格计数：`6,982` 节点、`6,943` 表面单元（`5,454` `DIFF` + `1,489` 非 `DIFF`）；库内**不含** `99999` 节点及 `MASS21` 单元（后两者为 `anstoaqwa` 导出后在 `.dat` 层加补）。
- [ ] `.db` 的异地备份由 Saber 另行决定，不阻塞本任务执行；但执行者不得改动原始 `futi.db` 本体，一切操作在副本上进行（见 §1），且 `.db` **不回传公开仓库**。

## 1. 复制三份（在资源管理器里复制，不要在 ANSYS 里另存）

- [ ] `futi_backup.db`——原件备份，之后再也不打开它编辑。
- [ ] `futi_coarse.db`——粗档用。
- [ ] `futi_fine.db`——细档用。

## 2. 复现测试（先确认导出链路与原始基准完全一致）

- [ ] 打开 `futi_coarse.db`，**不改网格**，直接执行原脚本末尾的导出选集并导出：
```apdl
/PREP7
ALLSEL, ALL
ESEL, S, TYPE, , 1
NSLE, S
NUMCMP, NODE
NUMCMP, ELEM
anstoaqwa
! 若弹窗，按原库参数填: _vertaxis='Z', _accg=9.81, _dens=1025, _hwl=0, _diff=1, _symx=0, _symy=0
```
- [ ] 用拼装校验脚本检查导出的原始 `.dat`：
  `python3 01-single-body-validation/build-mesh-dat.py --raw <repro_raw.dat> --out <repro_check.dat>`
- [ ] 核对输出计数：`n_nodes_mesh = 6,982`、`n_surf_elems = 6,943`、`n_diff = 5,454`、`z0_flat = 0`、`z15_flat = 0`。
- [ ] 对上则确认工作机导出环境与基准完全一致，进入 §3；若对不上则停下记录差异并上报。

## 3. 在副本上清网格并按 `AESIZE` 等比例重划

在 `futi_coarse.db`（`SIZE = 1.82`）与 `futi_fine.db`（`SIZE = 0.91`）上分别执行下列 APDL 命令块：

```apdl
/PREP7
ALLSEL, ALL
ACLEAR, ALL                 ! 仅清面网格，严禁 ADELE 删几何
ASEL, S, EXT                ! 关键：仅选最外层表面（自动排除 Z=0 内部水平切面）
ASEL, U, LOC, Z, 15.0       ! 关键：剔除 Z=+15m 立柱顶盖（Z_deck = 15.0）
AESIZE, ALL, <SIZE>         ! 粗档 1.82 ；细档 0.91（必须用 AESIZE 覆盖原 1.3）
MSHAPE, 0, 2D
MSHKEY, 0
AMESH, ALL

ALLSEL, ALL
ESEL, S, TYPE, , 1
NSLE, S
NUMCMP, NODE
NUMCMP, ELEM
SAVE                        ! 仅覆盖当前副本 .db（coarse 或 fine）
anstoaqwa                   ! 参数同 §2: Z / 9.81 / 1025 / hwl=0 / diff=1 / symx=0 / symy=0
```

- [ ] 导出文件名分别为 `futi_coarse_raw.dat` 与 `futi_fine_raw.dat`，不要覆盖 `futi_lowfreq.dat`。
- [ ] 严禁局部加密（只加密立柱或水线），确保三档使用完全一致的几何与自由四边形划分逻辑，仅全局 `AESIZE` 不同。

### 三档目标

| 档 | `AESIZE` (m) | 等效特征尺寸 $h$ 目标 (m) | DIFF 目标 | 表面总单元目标 |
|---|---|---|---|---|
| 粗 | `1.82`（1.3 × 1.4） | ~1.70 | ~2,700–3,000 | ~3,400–3,800 |
| 中（现行，不动） | `1.30` | `1.2140` | `5,454` | `6,943` |
| 细 | `0.91`（1.3 × 0.7） | ~0.85 | ~10,500–11,500 | ~13,500–14,500 |

计数差一两百属自由划分正常波动；若出现异常飙升（如把 `Z=0` 或 `Z=+15 m` 划入），下步脚本会自动拦截报错。

## 4. 用脚本完成 `.dat` 拼装与前置防错检查

- [ ] 运行 [`build-mesh-dat.py`](build-mesh-dat.py) 生成最终上机文件（自动提取新 Deck 01/02、注入 `0199999` + `02ZLWL (0.000)` + `02PMAS (1)(99999)(1)(1)`、并原封不动拼接 `futi_lowfreq.dat` 的 Header 与 Deck 03–08）：
```bash
python3 01-single-body-validation/build-mesh-dat.py \
  --raw futi_coarse_raw.dat --out 01-single-body-validation/output/futi_coarse.dat
python3 01-single-body-validation/build-mesh-dat.py \
  --raw futi_fine_raw.dat --out 01-single-body-validation/output/futi_fine.dat
```
  （如需额外生成 `.AH1` 留档，可附加 `--ahd1` 参数，仅增加 `.AH1` 输出文件，不改变水动力求解；三档横向主对比统一采用 `.LIS` 印刷精度。）
- [ ] 确认脚本退出码为 `0` 且通过全部前置检查：
  - `z0_flat == 0` 且 `z15_flat == 0`（无误划内切面/顶盖）；
  - `z_diff_max <= 0`、`z_bounds = [-20.0, 15.0]`；
  - 湿表面积（基准 `8,038.28 m²`）与网格排水体积（基准 `20,157.83 m³`）偏差均在 `< 2%`（通常 `< 0.5%`）；
  - 节点编号不与 `99999` 冲突；Deck 03–08（质量 `17,854 t`、惯量、47 频点 `0.02–2.10 rad/s`、25 浪向、`GOON`）与 `futi_lowfreq.dat` 逐字节一致。

## 5. 跑 AQWA（两个新 dat 各跑一次）

- [ ] 工况与阶段 1 完全一致：AQWA-Line 2022 R1，吃水 `20 m`，水深 `200 m`，`0.02–2.10 rad/s`（47 频），`-180°~180°`（25 向）。
- [ ] 保存运行输出的 `.LIS` 与 `.MES`（若开了 `--ahd1`，一并保留 `.AH1`）。
- [ ] 不需要做的：不切 16 体、不跑 BEMIO、不进 WEC-Sim。

## 6. 对比指标与明确提取口径（避免人工/跨脚本二义性）

全部指标由 [`verify-mesh-convergence.py`](verify-mesh-convergence.py) 按下述统一口径从 `.LIS` 提取并计算：

1. **网格质量门控**：`DIFF` 数、表面总单元数、等效特征尺寸 $h = \sqrt{A_{\text{wet}}/N_{\text{DIFF}}}$、`MODELLING RULE #1 VIOLATIONS`、`MAX FREQUENCY (5% PASSING 1/7 WAVELENGTH)`。
   - **物理提示**：中档 `1/7` 波长上限为 `2.378 rad/s`。按波长公式 $\lambda = 2\pi g/\omega^2$（$\omega_{\max} \propto L_{\max}^{-1/2}$），粗档尺寸 `×1.4` 后上限预计降至约 `2.01 rad/s < 2.10 rad/s`——即粗档在 `ω = 2.10` 处可能已超出 `1/7` 波长建议准则，因此必须同看 `ω = 1.50 rad/s`（三档均安全）与 `ω = 2.10 rad/s` 两点。
2. **静水与积分量（< 1%）**：排水量 $V$、水线面面积 $A_{\text{wp}}$、`K33`、以及与 GATE 1A 同口径分解的 **`K55` 水动力分量**：
   $$K_{55,\text{hydro}} = K_{55,\text{total}} + \rho g V z_G$$
   （`.LIS` 输出的 `K55_total` 系绕重心且含 `-ρgVz_G` 项；质量项恒定，不分解会人为稀释误差约 2.4 倍）。
3. **附加质量（< 2%）**：`.LIS` 的 `ADDED MASS` 表已直接按 `(WITH RESPECT TO STRUCTURE COG)` 输出，无需平移换算；提取 **`A33` / `A55` 在 `ω = 0.020`、`1.500`、`2.100 rad/s`** 三点及全频带 RMS（分 `ω ≤ 2.00` 与 `ω ≤ 2.10` 两段）。
4. **固有频率（< 1%）**：同时输出两种统一口径——① `UNDAMPED NATURAL FREQUENCIES` 首行 **`ω = 0.020 rad/s`**（现行 `0.315` / `0.466 rad/s`）；② 沿 47 频线性插值求不动点 $\omega_n(\omega)=\omega$（现行 `0.31452` / `0.46346 rad/s`）。
5. **辐射阻尼（共振区避坑口径）**：实测显示中档在 `ω = 0.330 rad/s` 存在半潜平台垂荡抵消零点（`B33 = -1.930×10²`，做相对百分比会除零放大）。故改为：**`B33(0.300)` + `B33` 峰值区 `0.650`**、**`B55(0.450)` + `B55` 峰值区 `0.800`**，并计算共振处辐射阻尼比 $\zeta_{33}(0.300)$、$\zeta_{55}(0.450)$；`B33(0.330)` 仅作单调归零诊断项单列，不作百分比判据。
6. **长波激励力与全谱曲线**：整行精确匹配表头 `FROUDE KRYLOV + DIFFRACTION FORCES-VARIATION WITH WAVE PERIOD/FREQUENCY`（严禁子串匹配），提取 `ω = 0.020 rad/s`、`-180.00°` 浪向的 `|Fz|` 与 `|My|`，以及全 25 浪向（5% 峰值掩膜）复激励力和 `-180°` RAO 曲线 RMS。

## 7. 判据与 GCI（跑之前定死）

- **细 vs 中（现行）核心判据**：
  - 静水 / 积分量（排水量、水线面、`K33`、`K55_hydro`）：偏差 **< 1%**；
  - 附加质量（`A33` / `A55` 在 `0.020`、`1.500`、`2.100`）：偏差 **< 2%**；
  - 固有频率（垂荡 / 纵摇）：偏差 **< 1%**。
  满足以上全部条目且粗 → 中 → 细总体呈现趋近收敛（辅以 ASME V&V 20 / Roache GCI 估算中档数值离散不确定度），即判现行网格已收敛，后续全部 16 体及阶段 4/5 结果沿用现行网格。
- 若某高频点（如 `ω = 2.10`）超标或粗档非单调：先核查是否由粗档超 `1/7` 波长上限或自由非结构三角形局部翻折引起，再单独评估对状态 A 有效波浪频段（`T_p ≥ 6 s`, `ω ≤ 1.5 rad/s`）及阶段 4 截面力的影响，不直接全盘推翻现行模型。
- 若最终决定不执行本任务：论文局限性一节必须明写“未做空间网格收敛性分析，网格可信度依据为频率上限判据与 NREL 基准对照”。

## 8. 交付物与回传位置（全部同步回 `01-single-body-validation/`）

| 交付物 | 仓内路径 |
|---|---|
| 拼装与防错脚本（V2 已入仓） | `01-single-body-validation/build-mesh-dat.py` |
| 提取、GCI 与验收脚本（V2 已入仓） | `01-single-body-validation/verify-mesh-convergence.py` |
| 验证记录（基于 §10 模板 + 脚本输出填完） | `01-single-body-validation/mesh-convergence-record.md` |
| 结果数据 JSON（由 `verify-mesh-convergence.py --out-json` 生成） | `01-single-body-validation/mesh-convergence-results.json` |
| 粗/细两档新 dat | `01-single-body-validation/output/futi_coarse.dat`、`01-single-body-validation/output/futi_fine.dat` |
| 粗/细两档 AQWA 输出原件 | `01-single-body-validation/output/FUTI_COARSE.LIS`、`01-single-body-validation/output/FUTI_FINE.LIS`（有 `.MES`/`.AH1` 一并同名回传；单文件 > 25 MB 走 Release 附件并登记） |

回传时同步更新 `FILES.md` 与 `PROGRESS.md`。**`futi.db` 及其副本不回传公开仓**，除非 Saber 另行明确决定。

## 9. 备用路线（仅当 `futi.db` 复现测试失败时再议）

- 细档可直接在 `futi_lowfreq.dat` 层面做面元劈分生成（四边形一分为四、三角形一分为四，参考 `03-multibody-16body/w3-dat-assembly/assemble-16body-dat-v2.py`，构成严格嵌套网格，但单元数增至 4 倍即 `21,816` DIFF）；
- 粗档无法用劈分逆操作凑，须用上文 §0 复原的 APDL 建模脚本从头建模按 `AESIZE = 1.82` 重划。
- 切换备用路线前先报 Saber 转青确认。

## 10. 记录模板（中档基准已由脚本实测锁定，跑完粗/细后由脚本自动填表）

现行中档基准已由 `verify-mesh-convergence.py` 从 `FUTI_LOWFREQ.LIS` 与 `futi_lowfreq.dat` 实测锁定：

| 量 | 粗档 (`AESIZE=1.82`) | 中档（现行 `AESIZE=1.30`） | 细档 (`AESIZE=0.91`) | 细 vs 中 | 判据 | 过/不过 | 单调 / GCI_med |
|---|---|---|---|---|---|---|---|
| DIFF 面元数 | | 5,454 | | — | — | — | — |
| 总表面单元数 | | 6,943 | | — | — | — | — |
| 等效尺寸 $h$ (m) | | 1.2140 | | — | — | — | — |
| 1/7 波长上限频率 (rad/s) | | 2.378 | | — | — | — | — |
| Rule #1 忽略数 | | 177 | | — | — | — | — |
| 排水量 (m³) | | 20,157.8 | | | <1% | | |
| 水线面面积 (m²) | | 443.576 | | | <1% | | |
| K33 (N/m) | | 4.46027×10⁶ | | | <1% | | |
| K55 水动力分量 (N·m/rad) | | 2.20104×10⁹ | | | <1% | | |
| A33 @ ω=0.020 (kg) | | 2.710×10⁷ | | | <2% | | |
| A33 @ ω=1.500 (kg) | | 2.360×10⁷ | | | <2% | | |
| A33 @ ω=2.100 (kg) | | 2.430×10⁷ | | | <2% | | |
| A55 @ ω=0.020 (kg·m²) | | 1.150×10¹⁰ | | | <2% | | |
| A55 @ ω=1.500 (kg·m²) | | 1.010×10¹⁰ | | | <2% | | |
| A55 @ ω=2.100 (kg·m²) | | 1.030×10¹⁰ | | | <2% | | |
| 垂荡固有频率 @0.020行 / 不动点 (rad/s) | | 0.315 / 0.31452 | | | <1% | | |
| 纵摇固有频率 @0.020行 / 不动点 (rad/s) | | 0.466 / 0.46346 | | | <1% | | |
| B33 @ 0.300 / 峰值0.650 (N·s/m) | | 6.520×10³ / 3.490×10⁶ | | | 参考 | — | |
| B55 @ 0.450 / 峰值0.800 (N·m·s/rad) | | 2.250×10⁷ / 2.480×10⁹ | | | 参考 | — | |
| 长波激励力 \|Fz\| / \|My\| @0.020,-180° | | 4.440×10⁶ / 2.670×10⁶ | | | 参考 | — | |
| 全频带 RMS（A33/A55/Fz/My/RAO，ω≤2.00） | — | — | — | | 参考 | — | — |

记录中另须写明：复现测试计数（目标 `6,982` 节点 / `6,943` 表面单元 / `5,454` DIFF）、实际 `AESIZE` 参数、AQWA 软件版本、起止与耗时、`.MES`/`.LIS` 中 ERROR/FATAL 条数，以及 `B33(0.330)` 抵消零点诊断值。

## 11. 验收口径（青验收时逐项查，执行者自查同此表）

1. 对 `futi_coarse.dat` 与 `futi_fine.dat` 运行 `python3 01-single-body-validation/build-mesh-dat.py --check <dat>` 均返回退出码 `0`（Deck 03–EOF 逐字节一致、`z0_flat=0`、`z15_flat=0`、`99999`/`02ZLWL`/`02PMAS` 齐备）。
2. 逐档 DIFF / 总单元计数与记录一致，且落在 §3 目标区间。
3. 使用 `verify-mesh-convergence.py` 从回传的 `.LIS`/`.dat`/`.MES` 独立复提全部指标、GCI 与全频带 RMS，与 `mesh-convergence-record.md` 填值逐项核对一致。
4. 按 §7 预设判据判收敛与否，并查粗 → 中 → 细单调性；若粗档 `ω=2.10` 受 `1/7` 波长上限影响，须在记录中明确对照 `ω=1.50` 结果分析，不直接推翻现行网格口径。
5. 交付物路径、命名与 §8 一致，`FILES.md` / `PROGRESS.md` 登记齐全。

## 12. 本任务书的数字来源

- 三档目标与判据：2026-11-23 网格收敛性对话（最小版口径），2026-11-28 Saber 决定执行并指定本地 AI 完成、青验收；2026-12-01 V2 修订。
- `futi.db` 实库逆向核实：2026-12-01 对工作机实际 `futi.db`（5,701,632 B，ANSYS 2022 R1）只读提取内嵌 APDL 命令流（`AESIZE, ALL, 1.3`、`ASEL, S, EXT`、`ASEL, U, LOC, Z, Z_deck`、`6,982` 节点、`6,943` 单元、`5,454` DIFF）。
- 中档基准与解析核验：`01-single-body-validation/output/futi_lowfreq.dat` 与 `FUTI_LOWFREQ.LIS`，经 `build-mesh-dat.py` 与 `verify-mesh-convergence.py` 实跑输出核验（与 GATE 1A 报告 `gate1a-verification-report-brief.md` 一致）。
- LIS 解析表头精确匹配教训：2026-11-13 GATE-A 符号裁决记录（`03-multibody-19body/gate-a-verification/sign-adjudication-record.md`）。
