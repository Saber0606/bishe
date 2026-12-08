# 接手说明（接入本仓库的 AI / 协作者先读本文件）

本文件是本仓库的入口说明：项目内容、当前进度（带证据出处）、文件分类、下一步工作、口径红线、工作规则都在这里。读完本文件，再按第 0 节的顺序读其余文件，不要跳过口径部分直接引用数字。

进度快照日期：2026-12-08。本文件与仓库内容冲突时，以被引用的原始记录文件为准，并把冲突报给仓库所有者 Saber，不要自行改口径。

## 0. 阅读顺序

1. 本文件（全貌 + 红线）
2. `README.md`（总览与结构图）
3. `PROGRESS.md`（进度与待办的持续更新文件；本文件的进度快照来源于它和各验证记录）
4. `FILES.md`（每个文件的来源与存放位置登记；含 Release 附件与重复副本的说明）
5. `00-route/technical-route-v2.5.md`（全程执行依据，引用数字时优先回查它和原始验证记录）
6. 按当前工作包读对应阶段文件夹（见第 3 节）

## 1. 项目是什么

- **正式题目**：《基于阻抗控制的风浪融合机组互馈增益研究》（本科毕业设计，中国海洋大学毕业论文规范体系）
- **工作 / 建模标题**：基于 AQWA-WEC-Sim 的 IEA 15 MW VolturnUS-S 浮式风机横撑多体水动力与截面载荷分析
- **研究对象**：UMaine VolturnUS-S 半潜式平台（中心柱 1 + 外柱 3，柱径 12.5 m，柱心距中心 51.75 m，吃水 20 m）+ IEA 15 MW 参考风机（转子 240 m，轮毂 150 m）
- **工具链**：ANSYS AQWA-Line 2022 R1（多体水动力）→ BEMIO（.h5）→ WEC-Sim（刚接装配与约束反力）→ 横撑截面内力 → WEC 阻抗控制与风浪互馈增益分析
- **参考基准（PDF 原件存于 `references/`）**：
  1. Allen et al., *Definition of the UMaine VolturnUS-S Reference Platform*, NREL/TP-5000-76773, 2020（平台参数、静水刚度表 3、无穷频率附加质量表 4、粘性阻尼表 5、全系统固有频率表 11）
  2. Gaertner et al., *Definition of the IEA Wind 15-MW Offshore Reference Wind Turbine*, NREL/TP-5000-75698, 2020（风机本体）

阶段地图（全程 14 周计划，技术路线 V2.7，文件仍为 `00-route/technical-route-v2.5.md`）：

| 阶段 | 内容 | 状态（2026-12-08） |
|---|---|---|
| 0 | 准备与基准确立 | 已完成 |
| 1（1A） | AQWA 整体纯浮体建模与验证（GATE 1A） | 已通过 |
| 2 | 180° 浮筒二体切分，一级验收 | 已通过一级 |
| 3 | 多体链路：AQWA 多体 → BEMIO → WEC-Sim（W1–W7，GATE-A/B + 全系统总验收） | **已全部关门（2026-11-27；2026-12-08 补齐全 16 体闭盖静水替换工具）**：16 体 W1–W6（GATE-A/B）与 **W7 / GATE 1B 全系统总验收**均已通过，正式锁定 `quadDragK1`（1.0 版）为主版；2026-12-03 首查 `Body 2/3/6` 切口补盖单算证实残差仅占整平台万分之一，**2026-12-08 补齐跑完全部 16 体闭合单体 `.AH1`**（聚合 `Σ DISP +0.0001%`、`Σ K33 -0.0031%`、`K44/K55 -0.0038%/-0.0023%`，12 浮筒段 `|K33| ≤ 0.59 N/m`、`≤ 2.20×10⁴ N·m/rad`）并新增 `patch_h5_capped_hydrostatics.m` 供零静水残差版重跑，见 `03-multibody-16body/hydrostatic-cap-check/hydrostatic-cap-check-record.md` |
| 4 | 下浮筒截面内力提取与校核（`Baseline 0`） | **首轮已关门（2026-12-04）；待以 16 体补盖静水 `.h5` 刷新重跑柔性铰全工况（2026-12-08）**：首轮（16 体开口静水 `.h5`）Phase B 全部 10/10 工况与 PSD 均已收官（控制截面 `B0_LC5_rated_JS` `300° I-0` `VM37.6 = 134.32 MPa` / `SFy = 2.64`、`VM30.0 = 167.81 MPa` / `SFy = 2.12`，详见 `04-pontoon-sectional-loads/s4-baseline0-verification-record.md`）。为消除全浸浮筒段静水负残差观感，`run_s4_baseline0_parallel.m` 已将 `B0_S_hingeZeta0` 锁定 `dt = 0.0002 s`，待工作机运行 `patch_h5_capped_hydrostatics` 后重跑全部 10 个柔性铰工况（不重跑刚接 `Fixed_LC2`）并对前后结果作对比 |
| 5 | 外柱干舱内置惯性式 WEC 阻抗控制与互馈增益（**正式题目的核心章**） | 未开始（V2.7 定型为 `nonHydro=1` 压载切分内置振子，免重跑 AQWA） |

## 2. 当前进度快照（每条附证据出处）

### 阶段 1 / GATE 1A —— 已通过
- 15 项可比指标全过：几何/静水类最大偏差 0.51%，固有频率最大偏差 1.8%。证据：`01-single-body-validation/gate1a-verification-report-brief.md`

### 阶段 2 —— 一级已通过
- 2026-11-09 一级验收通过，合成偏差 ≤0.6%（多数 ≤0.002%）；二体 `.AH1` 已用 AHD1 补跑并通过 BEMIO 数据块核对。证据：`00-route/technical-route-v2.5.md`、`PROGRESS.md`
- 切分口径：180° 浮筒在 x = −25.1 m 处切分；Body 2 = 180° 外柱 + 外浮筒段，1,507 面元、约 3,870 t、CoG (−42.8, 0, −14.1)；Body 1 为其余部分 13,984 t。界面节点 32 个（x ≈ −25.145，新编号 20001–20032）。证据：`02-two-body-segmentation/` 三个文件

### 阶段 3 —— 19 体链路 GATE-A/GATE-B 已关门；2026-11-16 起更正为 16 体，W1/W2 设计完成
工作包链（计划书定，严格串行过门）：W1 分段设计 / W2 质量分账 → W3 dat 组装 → W4 AQWA 求解 → W5 一级验收（GATE-A）→ W6 BEMIO 生成 .h5（GATE-B）→ W7 WEC-Sim 装配（GATE-C）。

| 工作包 | 状态 | 依据 |
|---|---|---|
| W1 分段设计 | 已执行，方案文件已复原入仓 | 编号/段界/界面已落入实跑模型；原件遗失，2026-11-13 据实跑 AH1 复原（3 浮筒各均分 5 段、段长 7.6014 m + 4 立柱各一体、18 道界面）：`03-multibody-19body/design-basis-w1-w2/w1-segmentation-scheme-19body.md` |
| W2 质量分账 | 已执行，分账文件已复原入仓 | 三笔账对上（总质量 +0.0003%、重心 z = −14.940、惯量 −0.35%/−1.42%）；原件遗失，2026-11-13 复原：质量要求结合 NREL 浮体参数（钢 3,914 + 固定压载 2,540 + 流体压载 11,300 + 接口 100 = 17,854 t），实跑分账取自 AH1 全精度：`design-basis-w1-w2/w2-mass-accounting-19body.md` |
| W3 dat 组装 | **已完成（Deck 级核查通过，2026-11-16）** | `.dat` 原件已由 Saber 补交入仓（`gate-a-verification/output/futi_19body.dat`，976,953 B，SHA-256 `a1f87ca0…`）；逐 Deck 核查通过：节点集与整体 dat 对照一致（新增 602 个界面复制节点 + 18 个 PMAS 节点、99999 复用）、逐块面元数与 LIS 逐结构计数逐个相等、Deck 03 质量 / Deck 04 惯量与 AH1 实跑分账在 dat 精度内逐个相等、仅用 dat 重算三笔账与 AH1 口径一致。附更正：W1 复原表中体 17 的 DIFF 面元 196 为转录笔误，正确值 198（dat 与 LIS 一致；合成验证记录本就是 198；不影响计算结论）。证据：`03-multibody-19body/gate-a-verification/dat-deck-check-record.md` |
| W4 AQWA 求解 | 已完成 | 2026-11-11 20:32–20:49 跑完，正常结束；`.MES` 1,265 条消息已清点：全部 WARNING，0 ERROR/FATAL，去重 6 类，均已判定为预期警告（验证记录附节） |
| W5 / GATE-A | **已正式关门（2026-11-13）** | 合成指标全过（下表）；相位修正符号已由外部基准裁决：整体单体 LIS（2026-11-13 补交入仓）全谱比对，corr+ 中位复数误差 0.102%、corr− 96.6%——**corr+（计划书公式）正确，corr− 排除**，激励力全谱复核以 corr+ 通过。附遗留观察项：ω ≤ 0.15 低频力矩残差带（≤峰值约 5%，变体无关），W6 同频段复查、论文局限性注明。证据：`03-multibody-19body/gate-a-verification/sign-adjudication-record.md` |
| W6 / GATE-B | **已通过（2026-11-15）** | REV 1 于 2026-11-15 14:27 跑通（readAQWA 255.6 s、radiationIRF 96.9 s、excitationIRF 32.5 s、writeBEMIOH5 13.5 s），产出 `futi_19body.h5`（155,612,740 B）与完整 hydro.mat，两者打包为 `futi_19body.zip` 存于 Release `W6-output`（SHA-256 登记见 FILES.md 末节）。复核结论：合成激励力对 corr+ 锚幅值最大偏差 0.357%、相位最大 0.168°（判据 <1% / <1°）；A/B 矩阵与 AH1 逐元素一致；Ainf 由 radiationIRF 重算确认、对 NREL 表 4 偏差 ≤2.24%；body 顺序与 cg 逐位一致；GATE-A 低频残差带在 .h5 侧不复现（源于分体口径）。注意 `.h5` 激励力是 BEMIO 约定（共轭 + 相位参考点换算），与 FORCERAO 直接比对前须逆变换。证据：`03-multibody-19body/gate-b-verification/gate-b-verification-record.md` |
| W7 / 全系统总验收 | **已正式关门（2026-11-27）** | 单跑 `quadDragK1` 完成 GATE 1B 全套 5 工况实跑（`gate1b_summary.json`）：① `liveDragErr = 1.51e-16~1.99e-16`、`Constraint16 = 0`；② 全系统停机静风自由衰减对表 11（垂荡 `0.04905 Hz` / `+0.10%`、纵摇 `0.03581 Hz` / `-0.54%`、纵荡 `0.00727 Hz` / `+3.82%`、艏摇 `0.01116 Hz` / `+1.50%`），4 自由度全呈正斜率二次阻尼衰减（`+1.777 %/m`、`+0.201 %/deg`、`+0.779 %/m`、`+0.532 %/deg`）；③ `10.59 m/s` 规则波 `SurgeRAO = 0.358 m/m` / `HeaveRAO = 0.377 m/m` / `PitchRAO = 0.251 deg/m`，因转子气动反扭矩致稳态 `Roll = +0.448°` / `Yaw = +0.302°` 而打破 60°/300° 对称（实证须三臂分别统计）。正式锁定 `quadDragK1` 为阶段 4/5 主版，详见 `03-multibody-16body/w7-wecsim-assembly/w7-gate1b-verification-record-16body.md` |
| 更正 W1/W2（16 体） | **设计完成（2026-11-16，同日晚按 Saber 指示换依据重做）** | 更正动因：19 体每筒 5 段时浮筒 1/2 截面（径向 26.4125 m）落在段内、无界面不可验证，Saber 与导师商定改每筒 4 段（段长 9.50175 m，中点恰为段界），16 体 / 15 道界面 / 96 自由度。**现行推导依据（取代同日早版的 19 体重叠重组，早版未入仓）**：W1/W2 以整体单体 dat `futi_lowfreq.dat` 独立推导、不参照 19 体实跑结果——W1 几何量由整体网格实测（浮筒逐片精确裁切：12 段体积同为 831.40 m³，总量对该 dat 的 LIS 吻合）；W2 锚定 dat 的 Deck 03/04 与 NREL 表 2 构成，按构件规则分配 + 三笔账最小修正闭合，独立核查 Ixx/Iyy +0.68%/+0.72%。逐体设计值：段 962.3 t、外柱 1,730.5 t、中央柱 1,115.3 t，设计值待实跑。证据：`03-multibody-16body/design-basis-w1-w2/`（W1/W2 方案 + 两支推导脚本与结果）。同日晚 **W1/W2 出 v2 修订**（面积改精确裁切、W2 重解：段 961.5 t / 外柱 1,731.9 t / 中央柱 1,120.1 t、Ixx/Iyy +0.70%）；**W3 v2 已组装并核查通过（2026-11-16 晚）**：整体单体 dat 切分 + I-1/I-3 六平面面元劈分，逐体体积对 W1 精确值 ≤0.69%（v1 整元版 ±8.3%），同日晚 **W3 关闭、W4 完成**：v2/v3 两版试运行均死于 Deck 8 读入 EOF，Argon 修复版于 2026-11-16 20:33 实跑成功并经 as-run Deck 核查与 MES/LIS 核查（Σ 排水 20,157.83 m³ 对单体基准 20,157.80、逐体 DIFF 计数 16/16 一致、0 ERROR/FATAL），实跑 dat 入仓 `w3-dat-assembly/output/futi_16body.dat`；**W5/GATE-A 已关门（2026-11-16 晚）**：AH1 三笔账通过（合成 Ixx/Iyy 独立核查 +0.698%）、corr+ 全谱合成对整体单体基准中位复数误差 0.104% / 相位中位 0.004°（corr−/naive 排除）、LIS 印刷版核查 0.172%、低频残差带同量级复现（≤6.04×10⁶ N·m/m、约峰值 5.4%，随 GATE-B 复查）；**W6/GATE-B 已关门（2026-11-16 深夜）**：BEMIO 运行完成（.h5 + hydro.mat 打包存 Release `16-output`，下载验哈希一致）；合成对 corr+ 锚幅值 max 0.386% / 相位 max 0.187°，低频带幅值 max 0.0018%（GATE-A 残差带不复现、判读闭环），Ainf 对表 4 ±2.24% 内，cg 逐位一致。16 体仅剩 W7（表 5 阻尼口径已于 2026-11-21 定案，装配待启动）。证据：`03-multibody-16body/w3-dat-assembly/`（记录 §6 附记）、`03-multibody-16body/w4-aqwa-run/`、`03-multibody-16body/gate-a-verification/`、`03-multibody-16body/gate-b-verification/` |

19 体合成验证核心结果（证据：`03-multibody-19body/gate-a-verification/19body-synthesis-verification.md`，脚本与结果同目录）：

| 量 | 19 体合成值 | 基准 | 偏差 |
|---|---|---|---|
| 总质量 | 17,854.1 t | 17,854 t | ≈0 |
| 排水量 | 20,157.9 m³ | 20,158 m³ | −0.001% |
| DIFF 面元合计 | 5,454 | 5,454（整体模型） | 一致 |
| K33 | 4.4603×10⁶ N/m | 4.460×10⁶ | +0.01% |
| K44 / K55 合成总刚度 | 5.196 / 5.195×10⁹ N·m/rad | 5.229×10⁹ | −0.64% |
| A33（ω=2.10） | 2.426×10⁷ kg | 2.43×10⁷ | −0.2% |
| 垂荡固有频率 | 0.3143 rad/s | 0.315 | −0.2% |
| 纵摇 / 横摇固有频率 | 0.4622 rad/s | 0.466 | −0.8% |

## 3. 文件分类（每个文件夹装什么、哪份算数）

```
.
├── AGENTS.md（本文件）/ README.md / PROGRESS.md / FILES.md / .gitignore
├── 00-route/                        # 全程执行路线：technical-route-v2.5.md = 执行依据（现行版）
├── 01-single-body-validation/       # 阶段 1 证据：GATE 1A 验证报告简明版 + .docx 原件 + output/（整体单体实跑 .LIS / .dat，符号裁决基准）
├── 02-two-body-segmentation/        # 阶段 2 方案与数据：切分方案 V2（定稿版）、跨 AI 复核包、界面节点 CSV
├── 03-multibody-19body/             # 阶段 3
│   ├── plan-22body-superseded/      # 22 体计划书 V1.2：未执行的历史计划，仅 W1–W7/GATE 框架沿用，勿按其体数执行
│   ├── design-basis-w1-w2/          # W1 分段方案 + W2 质量分账（原件遗失，2026-11-13 据实跑数据复原）
│   ├── gate-a-verification/         # 19 体实跑的验证证据（历史口径，2026-11-16 起 16 体接棒）：验证记录 + 脚本 + 日志 + 结果 JSON + 激励力全谱合成一套（.md/.py/.csv/.json/.npz）+ 符号裁决记录与脚本 + dat Deck 级核查记录与脚本（2026-11-16）
│   │   └── output/                  # 原始求解器输出（.MES / .AH1）、输入 Deck 原件（futi_19body.dat）与原始打包 zip；原始文件不改字，分析结论看验证记录
│   ├── w6-bemio/                    # W6 BEMIO 脚本（REV 1）与运行产出说明/日志（output/）；大产出（.h5 / hydro.mat）在 Release W6-output 的 ZIP 内
│   ├── gate-b-verification/         # GATE-B 复核证据：复核记录 + 脚本 + 结果 JSON（2026-11-15，GATE-B 已通过）
│   └── w7-wecsim-assembly/          # W7 前置决策备案：表 5 粘性阻尼拆分三选项（2026-11-15 入仓，待 Saber 拍板，W7 未启动）
├── 03-multibody-16body/             # 阶段 3 更正（2026-11-16）：每筒 4 段的 16 体方案，W1/W2 设计完成（v2）、W3 已关闭、W4 已求解，待 W5–W6 重走；19 体目录保留为历史执行记录
│   ├── design-basis-w1-w2/          # 更正 W1 分段方案 + W2 设计分账 + 推导脚本/结果（设计值，非实跑；2026-11-16 晚 v2 修订）
│   ├── w3-dat-assembly/             # 更正 W3 组装核查记录（§6 附记：实跑定版与关门）+ 组装/核查脚本与清单 + output/（实跑定版 dat）
│   ├── w4-aqwa-run/                 # 更正 W4 求解与产物核查记录 + LIS 核查脚本 + output/（.MES；.AH1 待网页上传、.LIS 存 Release）
│   ├── gate-a-verification/         # 更正 W5/GATE-A 关门证据（2026-11-16）：关门记录 + 三笔账脚本/结果 + 激励力全谱合成与裁决（脚本/JSON/CSV/NPZ，NPZ 为 GATE-B 对照锚）+ LIS 印刷版交叉核查
│   ├── w6-bemio/                    # 更正 W6：BEMIO 脚本 bemio_futi_16body.m（2026-11-16 已运行成功）+ output/（产出说明 + 运行日志；.h5/hydro.mat 打包存 Release 16-output）
│   ├── gate-b-verification/         # 更正 W6/GATE-B 关门证据（2026-11-16）：复核记录 + 脚本 + 结果 JSON + 合成 NPZ（待网页上传）
│   ├── hydrostatic-cap-check/       # 补齐切口封盖单体静水刚度校核（2026-12-03 初核，2026-12-08 补齐 16 体）：生成/比对/补丁脚本（含 `patch_h5_capped_hydrostatics.m`）+ 16 体补盖 .dat + 全 16 体实跑 .AH1 + 校核记录
│   └── w7-wecsim-assembly/          # 更正 W7 装配与全系统验收（2026-11-27 关门）：阻尼定案（quadDragK1）、W7 装配脚本与 GATE 1B 总验收记录
├── 04-pontoon-sectional-loads/      # 阶段 4（已关门）：外柱分拆系泊 + 三轴柔性铰建模/批处理/后处理（含 PSD）脚本、刚接 vs 柔性铰对比记录、Baseline 0 10 工况与 PSD 关门记录（s4-baseline0-verification-record.md）及原始汇总/转角/日志/PSD 谱图（output/）
└── references/                      # 参考文献与规范原件：NREL 两份报告 PDF、学校撰写规范 .doc、SOURCES.md 索引
```

文件性质速辨：
- **执行依据**：技术路线 V2.5（路线与判据）、计划书的 W/GATE 框架（仅框架）
- **历史存档**：22 体计划书的体数与分段内容（已被 19 体取代，见第 5 节）
- **证据记录**：各验证报告/记录、脚本运行的日志与 JSON（数字以这些为准，不要引用 README/PROGRESS 的转述）
- **原始输出**：`output/` 内文件，只读引用，不做编辑

仓库里**没有**的文件（不要假设存在）：阶段 2《GATE2 一级验收记录》原件——需要时向 Saber / Nicholas 索取。（W1 分段方案与 W2 质量分账的**原件**已遗失，复原版已入仓 `design-basis-w1-w2/`；整体单体模型的实跑输出已于 2026-11-13 补交入仓 `01-single-body-validation/output/`；19 体运行的 `.dat` 已于 2026-11-15 补交、2026-11-16 通过 Deck 级核查入仓 `03-multibody-19body/gate-a-verification/output/`。）注意存放位置易错点：`.AH1` 原件在 `output/`；`.LIS`（约 90 MB）超过网页上传上限，不在文件树里，存于 Release `stage3-19body-aqwa-output` 的附件（链接与 SHA-256 见 `FILES.md` 末节）；两份 NREL 报告 PDF 与撰写规范 `.doc` 在 `references/`。

## 4. 下一步要干什么（按依赖顺序）

1. ~~**裁决相位修正符号（GATE-A 关门条件）**~~ **已完成（2026-11-13）**：整体单体 LIS 补交后全谱比对裁定 corr+ 正确、corr− 排除，GATE-A 已关门。依据：`sign-adjudication-record.md`。
2. ~~**回传 MATLAB 版本信息（W6 前置）**~~ **已完成（2026-11-15）**：MATLAB/Simscape/Simscape Multibody 均为 R2025a（Update 1）；BEMIO 函数可解析，readAQWA 已实跑通过（见第 2 节 W6 行）。
3. ~~**W6：BEMIO 生成 .h5 + GATE-B 复核**~~ **已完成（2026-11-15）：GATE-B 通过，W6 关闭**。产出 `.h5` 与 hydro.mat 打包存于 Release `W6-output`；复核证据见 `03-multibody-19body/gate-b-verification/`（含 BEMIO 激励力约定说明：与 FORCERAO 比对前须做共轭 + 相位参考点逆变换）。
4. **16 体更正链（当前第一顺位）**：W3 已关闭、W4 已完成（实跑定版为 Argon 修复版：v2/v3 两版死于 Deck 8 读入 EOF，修复版 2026-11-16 实跑成功、MES/LIS 核查通过，见 `03-multibody-16body/w4-aqwa-run/`）→ **W5/GATE-A 已关门（2026-11-16）**（AH1 三笔账 + corr+ 全谱合成 0.104%，见 `03-multibody-16body/gate-a-verification/`）→ **W6/GATE-B 已关门（2026-11-16）**（合成 0.386%/0.187°、低频带不复现，见 `03-multibody-16body/gate-b-verification/`）→ W7/GATE-C（阻尼口径已定案 2026-11-21，装配待启动）。另有 `.AH1` 与两个 `.npz` 网页上传、`.LIS` Release 上传三项存放动作待执行（校验值已登记 `FILES.md`）。**按本节原定规则，16 体 GATE-B 已通过，16 体方案自此取代 19 体成为阶段 3 执行口径；19 体全部记录保留为历史证据，不删除、不回改。**
5. **拍板表 5 粘性阻尼拆分口径（W7 前置决策）**：论文表 5 是整体口径，拆到 **16 体**的方式须先定并记录（计划书建议按各体迎流投影面积与运动方向拆分、总量守恒，拆后整体等效须与表 5 对上）。此项由 Saber 拍板，不要自行选定后直接执行。依据：计划书 W7、决策点清单。**三选项已于 2026-11-15 整理备案入仓**（`03-multibody-19body/w7-wecsim-assembly/w7-damping-split-options-pending.md`：A 面积拆分 / B 整体等效 / C Morison 标定，含逐体定量表——逐体份额为 19 体口径，采用时须按 16 体重算），Saber 决定暂缓拍板；拍板时点顺延至 16 体 GATE-B 通过后。**2026-11-17 补充**：导师新增「置零」建议（选项 D），决策支持附件已入仓 `03-multibody-16body/w7-wecsim-assembly/`（含前提核查、共振阻尼比量级实算、选项 A 的 16 体逐体份额）；现为 D/A/B/C 四选项待 Saber 拍板，仍不得自行选定。**2026-11-21 定案（本项关闭）**：Saber 采纳助理推荐方案——主版 S1 = Cd 加权面积分配（水平 Cd 先验 DNV-RP-C205 立柱 1.2 / 浮筒段 2.0；垂向面积分配 × 径向标定权重，β*=16.77，使装配纵摇涌现二次阻尼对齐表 5），置零（选项 D）降为 GATE-C 对照版；方案与逐体表入仓 `03-multibody-16body/w7-wecsim-assembly/w7-damping-scheme-16body.md`、`cd-weighted-damping-16body.py/.json`。W7 入口条件自此全部满足。
6. ~~**W7：WEC-Sim 刚接装配与直连全系统总验收（16 体链路，V2.7 口径）**~~ **已关门（2026-11-27）**：`SModel_16body.slx`（16 体 + `MOST` 风机 + `MooringNLStatic`）已完成 `quadDragK1` 全套自由衰减与规则波总验收（`w7-gate1b-verification-record-16body.md`），正式锁定 `quadDragK1` 为阶段 4/5 主版。
7. ~~**阶段 4：下浮筒截面内力提取与 `Baseline 0` 校核**~~ **已正式关门（2026-12-04）**：Phase B 全部 10/10 工况闭合且全部通过 S355 强度校核（主工况最恶劣 `B0_LC5_rated_JS` 控制截面 `300° I-0` `VM37.6 = 134.32 MPa` / `SFy = 2.64`、`VM30.0 = 167.81 MPa` / `SFy = 2.12`，`B0_S_hingeZeta0` 补跑与 `postprocess_s4_psd.m` 频谱分解实证 1% 结构阻尼均值/RMS 扰动 `< 1%` 且消除 `1.00 Hz` 非物理振铃），详见 `04-pontoon-sectional-loads/s4-baseline0-verification-record.md`。**当前第一顺位转入阶段 5**：外柱干舱内置 `nonHydro=1` 惯性式 WEC/馈能 TMD 阻抗控制与四档剥离三维互馈增益对比（详见 `00-route/technical-route-v2.5.md` §七）。
8. 远期备忘（非当前阻塞项）：频段仍为 0.02–2.10 rad/s，网格可用上限约 2.158 rad/s，扩频到 3.00 前须先细化网格；“相互作用结构上限 20/组”已于 2026-11-16 查到手册出处（见第 5 节第 1 条），仅剩 2022 R1 版本原文待 Saber 在本地帮助文档中对齐引用。

## 5. 口径红线（引用数字前逐条核对）

1. **体数口径（2026-11-16 深夜更新：16 体已接棒）**：① **现行执行口径 = 16 体**（每筒 4 段，2026-11-16 与导师商定：5 段时浮筒 1/2 截面无界面不可验证；W1–W6 全部完成、GATE-A/GATE-B 双关门，见 `03-multibody-16body/`）——引用"阶段 3 结果"自此指 16 体；② **19 体 = 历史执行记录**（中心柱 1 + 每筒 5 段 ×3 + 外柱 3，GATE-A/GATE-B 曾关门）：全部记录保留为历史证据，不删除、不回改，其方法学结论（corr+ 口径、BEMIO 约定等）仍是 16 体链路的依据，但数值结果不再作为阶段 3 现行结果引用。22 体只是未执行的历史计划。**相互作用上限（2026-11-16 证据升级，取代本条旧表述）**：AQWA 每组水动力相互作用结构最多 20 个、结构总数最多 50 个，已查到出处——Aqwa User Manual R14.5/R15.0、Aqwa Reference Manual R15.0 的 HYDI 记录（"Up to 20 hydrodynamically interacting structures can be modeled"）、Ansys 官方论坛工作人员答复、一篇使用 AQWA 2025 R1 的 2026 年论文，四方一致；本模型各体属同一相互作用组（19 体 dat 的 ELM19 带 `02HYDI 1`、AH1 含 361 个耦合块为实证），故适用 20 而非产品页的 50——50 是非相互作用的结构总数口径，不得对本模型引用。22 体作为一个相互作用组超限、排除成立；16/19 体均满足。唯一保留项：2022 R1 手册原文尚未直接查到，论文正式引用前须由 Saber 在本地 2022 R1 帮助文档中定位同句作版本对齐，在此之前引用时注明出处版本为 R14.5/R15.0 手册。
2. **质量口径**：平台在站质量 17,854 t（AQWA Deck 03 定列格式读数 1.7854E+07 kg）。论文 Table 1 的 17,839 t 是另一口径；1.17854E+08 是误读，均不得混用。
3. **状态 A/B 不可混用**：纯浮体固有频率（垂荡 0.316、纵摇 0.474 rad/s，本路线推导口径）与全系统口径（论文 Table 11，纵摇 0.036 Hz，含系泊/风机）是两种状态，RAO 与 GATE 判据同理分开。
4. **排水量**：AQWA 20,158 m³ vs 论文 20,206 m³（−0.24%），引用时注明是哪一侧。
5. **横撑未建模**：Ø0.9 m 斜撑不在 AQWA 网格内；截面内力是阶段 4 由约束反力换算，不是 AQWA 直接输出。
6. **切面处理**：多体切分是干截面，**绝不能给切面补 DIFF 面元**（会造假湿表面）；`.MES` 中 1,204 条 "underwater side not connected" 是其必然结果。切口附近界面单元的压力云图不可信，论文不得使用。
7. **对称性映射限制**：120° 旋转映射只对纯浮体或风浪共转成立；固定风向 × 多浪向、或非对称 WEC 控制时不成立（路线决策 D1）。
8. **数据溯源**：填卡与引用只认机器可读数据表/原始记录的全精度值，禁止从文档正文誊抄约数；body 顺序逐级引用 W1 编号表，不另起编号（计划书数据管理约定）。

## 6. 工作规则（Saber 定，适用于一切毕设相关工作）

1. **纯理性、证据优先**：结论必须能溯源到文件、数据或文献；推测必须明确标注为推测；不用安抚性措辞掩盖不确定性。
2. **错误直说**：Saber 或任何 AI（含本仓库历史文档）的说法与数据/文献冲突时，直接指出错在哪、依据是什么；旧结论被新证据推翻时同样纠正并留记录。
3. **产出前复核**：任何新文件（文档、脚本、数据表、入仓内容）在发出/同步前，先过复核矫正——数字回源、内部自洽、口径一致、与已有记录冲突检查——通过后才发布。
4. **自动同步授权（Saber 2026-11-13 定）**：毕设文件在对话中产出或由 Saber 上传后，经复核矫正（规则 3）即自动同步入本仓库，不逐个文件另行确认；另有每日定时巡检补推待同步区遗漏。大文件/二进制排除、远端删除不自动执行等边界见下一条同步纪律。
5. **同步纪律**（在本仓库新增/修改文件时）：
   - 新文件放对应阶段文件夹；原始求解器输出放该阶段的 `output/` 子目录；不要在根目录堆文件。
   - 命名沿用「阶段编号目录 + 小写 kebab-case 文件名」；原始输出保留原文件名（如 `FUTI_19BODY.MES`）。
   - 同步更新三处登记：`FILES.md`（新文件来源）、`PROGRESS.md`（进度变化）、本文件第 2 节进度快照（仅当阶段状态变化时）。
   - 入仓通道按类型分流（2026-11-13 Saber 定：毕设文件一律入仓）：文本文件走连接器快照推送；二进制 ≤25 MB 走 GitHub 网页上传进对应目录；超过 25 MB 的走 Release 附件，并在 `FILES.md` 登记链接与校验值。字节级重复的副本不重复入仓，只登记其一并注明。
   - 不改写历史证据文件的正文；口径变更用文首说明或新文件记录，并在 `PROGRESS.md` 留痕。
   - 远端文件的删除 / 改名不自动执行，须经 Saber 在对话中确认后才做。
