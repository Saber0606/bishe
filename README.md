# 毕业设计：基于阻抗控制的风浪融合机组互馈增益研究

> 公开仓库，用于毕业设计进度与成果的同步存档（2026-11-22 起由私有改为公开）。
>
> **接入本仓库的 AI / 协作者请先读 [`AGENTS.md`](AGENTS.md)**：项目说明、当前进度快照、文件分类说明、下一步工作与口径红线都在该文件里，读完再看其他文件。

- **正式题目**：《基于阻抗控制的风浪融合机组互馈增益研究》
- **工作 / 建模标题**：基于 AQWA-WEC-Sim 的 IEA 15 MW VolturnUS-S 浮式风机横撑多体水动力与截面载荷分析

## 技术主线

AQWA 整体纯浮体 → 多体切分 → BEMIO → WEC-Sim 约束建模 → 横撑截面内力 → 外柱 WEC 阻抗控制与风浪互馈增益（阶段 5，核心章）

详细执行路线见 [`00-route/technical-route-v2.5.md`](00-route/technical-route-v2.5.md)（现行版本 V2.7）。

## 仓库结构

按工作阶段编号归档，阶段内再按「计划 / 验证 / 原始输出」分开。根目录只放总览文件。

```
.
├── AGENTS.md                            # 接手说明（先读）：项目、进度、分类、下一步、口径红线
├── README.md / PROGRESS.md / FILES.md   # 总览、进度、文件清单（未上仓文件也在 FILES.md 登记）
├── 00-route/                            # 全程执行路线
│   └── technical-route-v2.5.md
├── 01-single-body-validation/           # 阶段 1：整体纯浮体验证（GATE 1A）
│   ├── gate1a-verification-report-brief.md / .docx
│   └── output/                          # 整体单体实跑输出：FUTI_LOWFREQ.LIS / futi_lowfreq.dat（符号裁决基准）
├── 02-two-body-segmentation/            # 阶段 2：180° 浮筒二体切分
│   ├── pontoon-splitting-plan-v2.md     # 切分方案 V2（含操作手册）
│   ├── cross-ai-review-package.md       # 跨 AI 复核包
│   └── interface-nodes.csv              # 界面节点清单
├── 03-multibody-19body/                 # 阶段 3：19 体多体链路（历史口径，2026-11-16 起由 16 体接棒）
│   ├── plan-22body-superseded/          # 22 体计划书（未执行，历史存档；文件头有变更说明）
│   │   └── segmentation-plan-v1.2.md
│   ├── design-basis-w1-w2/              # W1 分段方案 + W2 质量分账（原件遗失，2026-11-13 复原）
│   ├── w6-bemio/                        # W6 BEMIO 生成脚本（REV 1，已跑通）+ 运行日志（大产出在 Release W6-output）
│   ├── gate-b-verification/             # GATE-B 复核记录 + 脚本 + 结果（2026-11-15 通过）
│   └── gate-a-verification/             # 19 体合成验证（GATE-A 口径）+ 符号裁决记录
│       ├── 19body-synthesis-verification.md
│       ├── verify_19body.py             # 验证脚本（与被验 .AH1 同目录运行时使用）
│       ├── synthesis_log.txt / synthesis_results.json
│       ├── excitation-full-spectrum-note.md / .py / .csv / .json / .npz   # 激励力全谱合成（W5 最后一项）
│       └── output/                      # AQWA 原始输出：.MES / .AH1 / 原始打包 zip（.LIS 在 Release，见 FILES.md）
├── 03-multibody-16body/                 # 阶段 3 更正：16 体链路（2026-11-16，每筒 4 段；现行执行口径，W1–W6 完成、双 GATE 关门）
│   ├── design-basis-w1-w2/              # 更正 W1 分段方案 + W2 设计分账 + 推导脚本/结果（以整体单体 dat 独立推导）
│   ├── w3-dat-assembly/                 # 更正 W3 组装核查记录（§6 附记：实跑定版与关门）+ 脚本 + output/（实跑定版 dat）
│   ├── w4-aqwa-run/                     # 更正 W4 求解与产物核查记录 + LIS 核查脚本 + output/（.MES；.AH1 待网页上传、.LIS 在 Release）
│   ├── gate-a-verification/             # 更正 W5/GATE-A 关门证据：三笔账 + corr+ 全谱合成（0.104%）+ LIS 印刷版交叉核查
│   ├── w6-bemio/                        # 更正 W6 BEMIO 脚本（已运行）+ output/（产出说明 + 日志；大产出在 Release 16-output）
│   ├── gate-b-verification/             # 更正 W6/GATE-B 复核记录 + 脚本 + 结果（2026-11-16 通过）
│   ├── hydrostatic-cap-check/           # 补齐切口封盖单体静水刚度校核（2026-12-03 通过）
│   └── w7-wecsim-assembly/              # 更正 W7 装配与全系统 GATE 1B 总验收（2026-11-27 关门，锁定 quadDragK1）
├── 04-pontoon-sectional-loads/          # 阶段 4（已关门）：外柱分拆系泊 + 三轴柔性铰建模/批处理脚本、LC2 对比记录与 Baseline 0 10 工况关门记录（output/）
├── 05-wec-impedance-control/            # 阶段 5：柱内惯性式 WEC 阻抗控制与互馈增益（s5-load-case-matrix.md，2026-12-10 定型）
├── Float8/                              # 独立技术路线外部验证目录（不与主课题 01–05 混放，2026-12-20 经 Ainf Ogilvie 修正 5/5 波长高精闭环通过）：8 体 Mega-Float 水弹性与铰链位置对照验证（对标 Yago & Endo 1996 纯平板实验，详见 Float8/float8-verification-report.md）
└── references/                          # 参考文献与规范原件：NREL 两份报告 PDF + 学校撰写规范 .doc + SOURCES.md 索引
```

2026-11-13 之前的旧路径与新路径的对照表见 `FILES.md` 的「结构整理」一节。

## 当前进度（截至 2026-12-10）

- 阶段 0：已完成
- 阶段 1A：已通过（GATE 1A）
- 阶段 2：一级验收已通过（2026-11-09，合成偏差 ≤0.6%，多数 ≤0.002%）；多体 `.AH1` 已用 AHD1 补跑并通过 BEMIO 数据块核对
- 阶段 3：**16 体主线已全部关门（2026-11-27；2026-12-08 补齐全部 16 体闭合单体静水 `.AH1` 与 `.h5` 替换工具）**
  - 19 体口径（W1–W6、GATE-A/GATE-B）保留为历史执行证据（见 `03-multibody-19body/`）；
  - **16 体现行主线（W1–W7）全部完成**：W1–W6（AQWA + BEMIO，GATE-A 0.104% / GATE-B ≤0.386%）已关门；**W7 / GATE 1B**（16 体 + `MOST` IEA 15 MW + `MooringNLStatic`）已于 2026-11-27 完成 `quadDragK1` 全套自由衰减与规则波基准验收并锁定 `quadDragK1`；2026-12-08 补齐跑完全部 16 体闭合单体 `.AH1`（`Σ DISP +0.0001%`、`Σ K33 -0.0031%`、`K44/K55 -0.0038%/-0.0023%`）并新增 `patch_h5_capped_hydrostatics.m` 完成 `.h5` 零残差静水替换。
- 阶段 4：**模型验证已全部闭环（2026-12-08 补盖静水定版；2026-12-10 补跑 `k×0.1` 降刚度验证）**
  - 采用补盖闭合静水版 `futi_16body.h5` 在 4 核 `matlab -batch` 下一次性 **10/10** 零失败完成全部 Phase B 工况（壁钟 `66.1 min`、`B0_S_hingeZeta0` `dt=0.0002 s`、`C16max = 0.0`、$M_y=k_y\theta_y$ 最大误差 `0.00094%`）；彻底消除 `180°` 臂虚假静水扭矩（`LC0` `180° I-0` `0.575 → 0.015 MN·m`、`-97.44%`，`60°/300°` 对称差 `0.24%`），主载荷与初版偏差 `≤ 0.024%`；最恶劣主工况 `B0_LC5_rated_JS` 控制截面 `300° I-0` `VM37.6 = 134.34 MPa`（`SFy = 2.64`）、`VM30.0 = 167.84 MPa`（`SFy = 2.12`），全 10 工况均通过 S355 校核（详见 `04-pontoon-sectional-loads/s4-baseline0-verification-record.md`）；另 2026-12-10 `k×0.1` 将 `300° I-0` 转角放大至 `0.9345°`（日志待补归档），正式工程对比基准并入阶段 5 新 10 工况矩阵。
- **下一步（阶段 5，核心章）**：**规划与 10 工况矩阵已于 2026-12-10 定型**（[s5-load-case-matrix.md](05-wec-impedance-control/s5-load-case-matrix.md)）；即将在状态 A 10 工况同源基准上开展外柱干舱内置惯性式 WEC（`nonHydro=1`）建模、`0.036 Hz` 基准 / 因果阻抗控制与四档剥离三维互馈增益实跑研究（详见 `00-route/technical-route-v2.5.md` §七）。

全程进度与待办见 [`PROGRESS.md`](PROGRESS.md)。

## 参考基准

1. Allen et al., *Definition of the UMaine VolturnUS-S Reference Platform for IEA Wind 15-MW Offshore Reference Wind Turbine*, NREL/TP-5000-76773, July 2020.
2. Gaertner et al., *Definition of the IEA Wind 15-MW Offshore Reference Wind Turbine*, NREL/TP-5000-75698, March 2020.

注：以上为公开的 NREL 技术报告；其 PDF 原件已存入本仓库 `references/` 目录（仓内查阅用），《中国海洋大学本科毕业论文（设计）撰写规范》原件同在该目录。

## 文件说明

本仓库的完整文件清单（含以 Release 附件存放的大文件说明），见 [`FILES.md`](FILES.md)。
