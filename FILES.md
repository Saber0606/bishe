# 文件清单

仓库按阶段编号组织（结构图见 `README.md` 的「仓库结构」一节）。本表按当前路径登记仓库文件树内的全部 184 个条目（含 3 个待网页上传的 16 体二进制文件；对应实际 214 个受跟踪文件，含同组 `.docx/.pdf` 及补盖 `.dat/.AH1` 合并登记行），另有 3 组大文件以 Release 附件存放（见文末）。

入仓通道说明（2026-11-13 起，Saber 定：毕设相关文件一律入仓）：文本文件走连接器快照推送；二进制文件 ≤25 MB 走 GitHub 网页上传；超过 25 MB 的走 Release 附件。原先因文本通道限制未入仓的二进制文件已于 2026-11-13 全部补齐。

## 根目录（总览）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `AGENTS.md` | 接手说明（2026-11-13 新增）：供接入本仓库的 AI / 协作者先读——项目内容、进度快照（带证据出处）、文件分类、下一步工作队列、口径红线与同步纪律 |
| `README.md` | 仓库总览（题目、技术主线、仓库结构、当前进度、参考基准） |
| `PROGRESS.md` | 进度记录（阶段进度、19 体验证结论、后续待办、易混口径备忘） |
| `FILES.md` | 本文件 |
| `thesis-roadmap.html` | 交互式科研技术路线进度看板（2026-11-27 新增，浅色极简风，浏览器本地自动保存节点完成/进行中状态，支持筛选与 JSON 导入导出） |
| `.gitignore` | 仅忽略系统垃圾与本地同步元数据（二进制成果文件自 2026-11-13 起正常入仓，不再排除） |

## 00-route（全程执行路线）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `00-route/technical-route-v2.5.md` | 技术路线（现行版 **V2.7**，2026-11-25 覆盖更新，**2026-12-03 增补验证体系与执行对齐**：对齐 W7 关门与阶段 4 `Gimbal Joint` 主跑，并参照罗扬好、李良 2026《海洋工程》完善 §6.4 空间/刚柔/PSD 验证、§7.6 三级基准映射/双目标扫描/反相耗能/PSD 占比/极端防过载校核与 §9.4 实跑定型说明；沿用原路径防断链） |

## 01-single-body-validation（阶段 1：整体纯浮体验证）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `01-single-body-validation/gate1a-verification-report-brief.md` | 《浮体模型验证报告（简明版）》（2026-11-08，GATE 1A 验证报告）的文本转存版：15 项可比指标全过，几何/静水最大偏差 0.51%、固有频率最大 1.8% |
| `01-single-body-validation/gate1a-verification-report-brief.docx` | 上条报告的 `.docx` 原件（132,150 B，2026-11-13 经网页上传补入，与 `.md` 转存版同目录并存） |
| `01-single-body-validation/output/FUTI_LOWFREQ.LIS` | 整体单体模型（阶段 1A）AQWA 实跑输出原件（5,095,547 B，AQWA-Line 2022 R1，2026-11-08 运行；2026-11-13 由 Saber 补交）：5,454 面元、排水量 20,157.8 m³、K33 4.46027×10⁶，与 GATE 1A 基准逐项吻合；含 FK / 绕射 / 合并三套激励力表，是 GATE-A 相位修正符号裁决的外部基准（见 `03-multibody-19body/gate-a-verification/sign-adjudication-record.md`） |
| `01-single-body-validation/output/futi_lowfreq.dat` | 上条运行的 AQWA 输入 Deck 原件（927,444 B，2026-11-13 由 Saber 补交） |
| `01-single-body-validation/mesh-convergence-task.md` | 网格收敛性（空间面元）验证任务书（2026-11-28 下达，**2026-12-01 按 `futi.db` 实库解析升级 V2**，待执行）：由实库内嵌 APDL 脚本核实几何建模型参、现行中档 `AESIZE, ALL, 1.3`（`6,982` 节点/`6,943` 单元/`5,454` DIFF）及 `ASEL, S, EXT` + `ASEL, U, LOC, Z, Z_deck` 选面规则（库内不含 `99999`/`MASS21`）；补粗（`1.82 m`）/细（`0.91 m`）两档与中档互比，不切 16 体、不进 WEC-Sim；含精化指标口径（`K55_hydro`、避开 `B33(0.330)` 抵消零点、`ω=1.50` 与 `1/7` 波长上限跟踪、全频带 RMS 与 Roache GCI）、预设判据与交付验收口径；`futi.db` 不回传公开仓 |
| `01-single-body-validation/build-mesh-dat.py` | 网格收敛性 `.dat` 拼装与前置防错脚本（2026-12-01 新增，纯标准库）：从 `anstoaqwa` 导出提取 Deck 01/02，自动注入 `0199999`、`02ZLWL (0.000)` 与 `02PMAS`，原封不动拼接 `futi_lowfreq.dat` Header 与 Deck 03–08，并校核 `z0_flat=0` / `z15_flat=0` / 湿表面积 / 排水体积；已用 `futi_lowfreq.dat` 自测字节级 SHA-256 一致（可重复运行） |
| `01-single-body-validation/verify-mesh-convergence.py` | 网格收敛性 `.LIS` 提取、GCI 与验收一体脚本（2026-12-01 新增，纯标准库）：按统一口径从粗/中/细 `.LIS`（及可选 `.dat`/`.MES`）提取全部静水、刚度、附加质量、阻尼、固有频率、长波激励力、`1/7` 波长上限、全频带 RMS 与 Roache GCI 并判定是否过关；已用 `FUTI_LOWFREQ.LIS` 自测通过（可重复运行） |

## 02-two-body-segmentation（阶段 2：二体切分）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `02-two-body-segmentation/pontoon-splitting-plan-v2.md` | 《阶段2_浮筒切分划分方案_V2》（2026-11-08）：180° 浮筒盒选规则、Body 2 = 1,507 面元、m₂ = 3,870 t、CoG₂ (−42.8, 0, −14.1)，含 dat 改法操作手册与 GATE 2 一级验收表 |
| `02-two-body-segmentation/cross-ai-review-package.md` | 《阶段2_分段方案_跨AI复核包》（2026-11-08）：供独立复核的背景、参数出处与 10 个复核问题 |
| `02-two-body-segmentation/interface-nodes.csv` | 阶段 2 界面节点清单：32 个界面节点坐标与 Body 2 侧新编号 20001–20032 映射 |

## 03-multibody-19body（阶段 3：19 体多体链路）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `03-multibody-19body/plan-22body-superseded/segmentation-plan-v1.2.md` | 《阶段3_22体分段与多体链路计划书》V1.2（2026-11-11）：W1–W7 工作包与 GATE-A/B/C 验收门。**口径已确认（2026-11-13，Saber）**：计划原为 22 体（3 浮筒 × 6 段 + 中心柱 + 3 外柱、21 截面），实际改为 **19 体**执行（每筒 5 段 + 外柱）；Saber 所述理由是 AQWA 多体数量上限约 20 个结构、22 体超限（此上限数值尚未独立核实）。计划书文件头已加变更说明，按历史计划存档；执行口径以 19 体为准，其 W1–W7 / GATE-A·B·C 框架沿用 |
| `03-multibody-19body/design-basis-w1-w2/w1-segmentation-scheme-19body.md` | W1 分段方案（复原版，2026-11-13）：W1 原件遗失后据实跑 AH1/LIS 复原——三浮筒各均分 5 段（段长 7.6014 m，段界径向 7.409–45.416 m）+ 四立柱各一体 = 19 体编号表、18 道界面清单（W7 约束对应表） |
| `03-multibody-19body/design-basis-w1-w2/w2-mass-accounting-19body.md` | W2 质量分账（复原版，2026-11-13）：W2 原件遗失后复原——质量要求结合 NREL/TP-5000-76773 浮体参数（总 17,854 t = 钢 3,914 + 固定压载 2,540 三等分置外柱柱底 + 流体压载 11,300 灌浮筒 + 接口 100 t）与浮体验证报告；实跑分账取自 AH1 全精度（每体质量/重心/惯量），三笔账核对通过（总质量 +0.0003%、惯量 −0.35%/−1.42%） |
| `03-multibody-19body/design-basis-w1-w2/19body-property-allocation.md` | 19 体各物理性质分配说明（2026-11-16，AQWA 复盘产出）：性质分三类——人工分配（质量/重心/惯量：论文表 2 总量 + 构件布置规则 → 逐体点质量，三笔账验证）、求解器按几何算出（静水刚度/附加质量/激励力，只做合成验证，含 corr+ 相位修正与 A∞ 对论文表 4 比对）、尚未分配（表 5 粘性阻尼，待 W7 拍板）；含计算过程与论文比对总表，配图 4 张在同目录 `figs/` |
| `03-multibody-19body/design-basis-w1-w2/19body-property-allocation.docx` / `.pdf` | 上条说明文档的 Word / PDF 版（图片内嵌于文件本体，便于离线阅读与论文摘录；内容与 .md 版一致） |
| `03-multibody-19body/design-basis-w1-w2/figs/fig1-layout.png` | 配图 1：19 体切分布局俯视图（编号与 W1 编号表一致） |
| `03-multibody-19body/design-basis-w1-w2/figs/fig2-composition.png` | 配图 2：质量构成双图（按成分=论文表 2 / 按部位=19 体实跑汇总） |
| `03-multibody-19body/design-basis-w1-w2/figs/fig3-mass-by-body.png` | 配图 3：逐体质量分布柱状图（总计 17,854.06 t） |
| `03-multibody-19body/design-basis-w1-w2/figs/fig4-paper-deviation.png` | 配图 4：与论文数据比对偏差汇总图 |
| `03-multibody-19body/gate-a-verification/19body-synthesis-verification.md` | 19 体合成验证记录（原文文件名为 `19BODY_合成验证记录.md`，2026-11-13 验证通过一级合成验收口径） |
| `03-multibody-19body/gate-a-verification/sign-adjudication-record.md` | GATE-A 相位修正符号裁决记录（2026-11-13）：以整体单体 LIS 为外部基准全谱比对，裁定 corr+（计划书公式）正确、corr− 排除（中位复数误差 0.102% 对 96.6%）；`verify_19body.py` 的 corr− 抽查列作废；附低频（ω≤0.15）力矩残差带观察项（≤峰值约 5%，W6 同频段复查） |
| `03-multibody-19body/gate-a-verification/adjudicate_sign.py` | 符号裁决脚本（解析 LIS 合并激励力表与 `.npz` 三变体全谱比对） |
| `03-multibody-19body/gate-a-verification/verify_19body.py` | 19 体合成验证脚本（运行时需与被验 `futi_19body.AH1` 同目录） |
| `03-multibody-19body/gate-a-verification/synthesis_log.txt` | 合成验证运行日志 |
| `03-multibody-19body/gate-a-verification/synthesis_results.json` | 合成验证结果数据 |
| `03-multibody-19body/gate-a-verification/excitation-full-spectrum-note.md` | 激励力全谱合成参考记录（2026-11-13，W5 / GATE-A 最后一项）：25 浪向 × 47 频点 × 6 自由度全谱合成，长波极限通过；计划书（corr+）与验收脚本（corr−）的符号矛盾已由 `sign-adjudication-record.md` 裁决为 corr+（裁决前状态：最不利点 My 相差约 13 倍）；AQWA“约 20 体上限”经核查无官方出处（公开资料称上限 50 结构）；含复核记录与 W6 预飞检查单 |
| `03-multibody-19body/gate-a-verification/excitation-full-spectrum.py` | 全谱合成脚本（可重复运行；与 `verify_19body.py` 抽查点逐位一致） |
| `03-multibody-19body/gate-a-verification/excitation-full-spectrum.csv` | 全谱合成参考数据表（1,175 行：逐浪向/频点的 corr+ / corr− 幅值与相位 + naive 幅值） |
| `03-multibody-19body/gate-a-verification/excitation-full-spectrum.json` | 全谱合成汇总指标（RMS、最不利点、长波极限、120° 对称性检验） |
| `03-multibody-19body/gate-a-verification/excitation_full_spectrum.npz` | 全谱合成的复数数据存档（340,528 B：naive / corr+ / corr− 三变体复数合成力，形状 25×47×6；与上表 `.csv` 为同一数据的二进制版，2026-11-13 按“毕设文件一律入仓”的新政策经网页上传补入） |
| `03-multibody-19body/gate-a-verification/dat-deck-check-record.md` | 19 体 dat Deck 级核查记录（2026-11-16，W3 关闭件）：Saber 补交 `futi_19body.dat` 后逐 Deck 核查——Deck 01 节点集与整体 dat 对照（新增 602 个界面复制节点 + 18 个 PMAS 节点、99999 复用）、Deck 02 逐块面元数与 LIS 逐结构计数逐个相等、Deck 03 质量与 Deck 04 惯量与 AH1 实跑分账在 dat 精度内逐个相等、仅用 dat 重算三笔账与 AH1 口径一致；**Deck 级核查通过**。附更正：W1 复原表中体 17 的 DIFF 面元 196 为转录笔误，正确值 198（dat 与 LIS 两处一致；W1 表逐体相加 5,452≠其自述总数 5,454 的矛盾由此消除；合成验证记录的组行列示本就是 198，无此误；不影响任何计算结论）。附实证结论：dat 全文无单体内钢/压载成分分拆，W2 原始分配过程仍不可复原 |
| `03-multibody-19body/gate-a-verification/dat-deck-check.py` | 上条核查的解析脚本（解析 Deck 01–06 并与 W2 分账 / W1 分段表 / 整体 dat / LIS 计数对照，可重复运行） |
| `03-multibody-19body/gate-a-verification/dat-deck-check-results.json` | 上条核查的结果数据（逐体对照、逐块面元、三笔账重算值） |
| `03-multibody-19body/gate-a-verification/output/futi_19body.dat` | 19 体运行的 AQWA 输入 Deck 原件（976,953 B，2026-11-15 由 Saber 补交；ANSYS 2022 R1 于 2026-11-03 导出底稿 + W3 组装，SHA-256 `a1f87ca0…`；Deck 级核查见 `../dat-deck-check-record.md`） |
| `03-multibody-19body/gate-a-verification/output/FUTI_19BODY.MES` | AQWA 原始消息文件（1,265 条全部为 WARNING，0 ERROR / FATAL） |
| `03-multibody-19body/gate-a-verification/output/futi_19body.AH1` | AQWA 水动力数据库原件（21,146,564 B，2026-11-13 经网页上传补入；BEMIO 的输入） |
| `03-multibody-19body/gate-a-verification/output/futi-19body-run-bundle.zip` | 本次运行的原始打包件（21,638,174 B，内含 `FUTI_19BODY.LIS` + `futi_19body.AH1`，2026-11-13 经网页上传补入） |
| `03-multibody-19body/gate-b-verification/gate-b-verification-record.md` | GATE-B 复核记录（2026-11-15）：W6 产出 `.h5` / hydro.mat 经 SHA-256 校验链下载复核——合成激励力对 corr+ 锚幅值最大偏差 0.357%、相位最大 0.168°（判据 <1% / <1°），A/B 矩阵与 AH1 逐元素一致，Ainf 由 radiationIRF 重算确认、与 NREL 表 4 偏差 ≤2.24%，body 顺序/重心逐位一致；**GATE-B 通过**。含 BEMIO 激励力相位约定（共轭 + 参考点换算）的识别与逆变换说明、GATE-A 低频残差带复查结论（不复现，源于分体口径而非 BEMIO） |
| `03-multibody-19body/gate-b-verification/gate-b-check.py` | GATE-B 复核脚本（计算部分与实跑脚本逐字相同，输入来源对应关系见脚本头注） |
| `03-multibody-19body/gate-b-verification/gate-b-results.json` | GATE-B 复核结果数据（激励力两级比对、A/B 矩阵、Ainf、结构项汇总指标） |
| `03-multibody-19body/w6-bemio/bemio_futi_19body.m` | W6 BEMIO 生成脚本（REV 1，2026-11-15）：readAQWA → radiationIRF → excitationIRF → writeBEMIOH5，产出 `futi_19body.h5`；体序以 W1 编号表为准（19 体、361 耦合块、47 频点 0.02–2.10 rad/s、25 浪向）；含 hydro.Nb 体数/频点检查、hydro.file 基名断言（writeBEMIOH5 写出 `[hydro.file '.h5']`，已据 WEC-Sim 源码核实）、读入后检查点保存与 Ainf 记录点。2026-11-15 首次运行：readAQWA 成功（252.8 s，R2025a Update 1），IRF/写出未跑；REV 1 于当日 14:27 重跑完成并产出 `futi_19body.h5`，GATE-B 复核已通过（2026-11-15，见 `../gate-b-verification/`）。文件名用下划线是 MATLAB 可运行名的例外（见脚本头注释） |
| `03-multibody-19body/w6-bemio/output/README.md` | W6 运行产出存放说明（2026-11-15 建）：登记各产出文件的存放位置与状态；大文件（.h5 / 完整 hydro.mat）以 ZIP 形式存于 Release（实际标签 `W6-output`），SHA-256 已登记在本文件末节；GATE-B 复核记录在 `../../gate-b-verification/` |
| `03-multibody-19body/w7-wecsim-assembly/w7-damping-split-options-pending.md` | W7 前置决策备案（2026-11-15 入仓，**待 Saber 拍板、未定口径**）：表 5 二次粘性阻尼拆到 19 体的三选项——A 按迎流投影面积拆分（草稿推荐：平动对角逐体值已算清、全精度加总与表 5 精确一致，转动/交叉项由刚体输运产生）/ B 表 5 整体等效不拆（退路）/ C 逐体 Morison Cd 标定；含表 5 原值回源（NREL 76773 p. 12）、参考点在 SWL 塔轴与四工况出处的核实、GATE-C 验证集与入仓复核记录。源稿为 2026-11-13 本地决策草稿，入仓版已按 GATE-B 通过后的状态更新 |
| `03-multibody-19body/w6-bemio/output/bemio_futi_19body_log.txt` | W6 BEMIO 运行日志（2026-11-15，Saber 网页上传，5,023 B）：含初版脚本失败运行（文件名断言）与 REV 1 成功运行两段记录；REV 1 段为运行证据——readAQWA 255.6 s、Nb = 19、DOF = 114、radiationIRF 96.9 s、excitationIRF 32.5 s、writeBEMIOH5 13.5 s、产出 `futi_19body.h5` 155,612,740 B；含 Ainf 在 readAQWA 后与 radiationIRF 后的两组打印值（GATE-B 核查材料） |
| `03-multibody-19body/gate-a-verification/lis-waveforce-sum-check.md` | GATE-A 补充核查记录（2026-11-16）：Saber 提问"19 体 LIS 逐体波浪力复数相加应等于整体同频率值"——解析 19 体 LIS 全部 475 个 FK+绕射合并力表块与整体单体 LIS 25 个块、两端都用印刷值独立复现：字面直接相加全谱复数误差中位 99.99%（不成立），补每体相位修正 exp(+ik·r) 与力矩平移到总重心后（corr+ 口径）中位 0.168%，印刷精度内成立；含术语指认（力表可叠加、运动 RAO 表不可逐体求和）与小量相消通道的判读说明；与符号裁决记录（AH1 口径 0.102%）互为交叉验证 |
| `03-multibody-19body/gate-a-verification/check-lis-waveforce-sum.py` | 上条核查的解析脚本（解析两份 LIS 的合并力表、三种求和口径全谱比对；输入路径为执行时本机路径，对应关系见记录文件） |
| `03-multibody-19body/gate-a-verification/check-lis-waveforce-sum-results.json` | 上条核查的结果数据（抽查点逐通道复数误差 + 全谱掩膜统计） |

## 03-multibody-16body（阶段 3 更正：16 体多体链路，2026-11-16 新建）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `03-multibody-16body/design-basis-w1-w2/w1-segmentation-scheme-16body.md` | 更正 W1 分段方案（设计版，2026-11-16；**v2 修订 2026-11-16 晚**：面积改逐片精确裁切、计数改 W3 劈分片数、补端截面站位定义、合计面积订正、文件尾部截断污染修复，详见文件内 v2 修订注）：Saber 与导师商定浮筒由均分 5 段改均分 **4 段**——5 段时浮筒 1/2 处（径向 26.4125 m）落在段内、无界面不可验证；4 段段长 9.50175 m、中点恰为段界（已核精确相等）。16 体编号表（中央柱 1、每链 4 段 + 外柱）、15 道界面清单；含相互作用组上限 20 的出处核查（16 ≤ 20 满足、22 体方案排除成立，2022 R1 原文待版本对齐）。**推导依据（同日晚修订版）**：逐体几何量（面元/DIFF/表面积/排水体积/浮心）全部由整体单体 dat `futi_lowfreq.dat` 的网格独立实测——浮筒面元按切平面逐片精确裁切积分，12 段体积同为 831.40 m³（等截面自证），总量对该 dat 的 LIS 核对：排水体积 20,157.85 vs 20,157.8 m³、总浮心 z −13.6394 vs −13.6393 m；不参照 19 体实跑结果 |
| `03-multibody-16body/design-basis-w1-w2/w2-mass-accounting-16body.md` | 更正 W2 质量分账（设计版，2026-11-16；**v2 修订 2026-11-16 晚**：按 W1 v2 精确面积重解——段 961.5 t、外柱 1,731.9 t、中央柱 1,120.1 t，Ixx/Iyy 独立核查 +0.70%，详见文件内 v2 修订注）：总账锚点 = 整体单体 dat 的 Deck 03/04（17,854 t、重心 −14.940、惯量 1.251×10¹⁰ / 2.367×10¹⁰），构成 = NREL 表 2（钢 3,914 + 固定压载 2,540 + 流体压载 11,300 + 接口 100）；按构件放置规则（固定压载柱底成块、流体灌满浮筒 φ=1 余量入柱底、钢按表面积比例为基准）分配，再以三笔账（质量/重心 z/Izz）做最小修正闭合；独立核查 Ixx/Iyy +0.70%/+0.70%（判据 <2%）。逐体（v2）：段 961.5 t、外柱 1,731.9 t、中央柱 1,120.1 t；明示设计值待实跑、钢份额闭合不唯一的边界。不参照 19 体实跑分账（同日早先的重叠重组版未入仓、已被本版取代，见 PROGRESS 留痕） |
| `03-multibody-16body/design-basis-w1-w2/design-16body-from-singlebody-geometry.py` | W1 几何推导脚本（v2：表面积/面积形心改逐片精确裁切）：解析整体单体 dat 的 Deck 01/02，逐面元归属构件、浮筒面元按切平面精确裁切后散度积分（可重复运行；输入路径为执行时本地路径，仓库对应文件见 W1 §2） |
| `03-multibody-16body/design-basis-w1-w2/design-16body-from-singlebody-geometry-results.json` | W1 几何推导结果 v2（逐体面元/DIFF/精确面积/体积/浮心与总量核对；含 v1 质心口径面积备查） |
| `03-multibody-16body/design-basis-w1-w2/design-16body-w2-allocation.py` | W2 分账脚本（v2：输入 W1 v2 几何）：构件放置规则 + 三笔账最小修正闭合求解、三笔账合成核对（输入为上条几何结果 JSON，可重复运行） |
| `03-multibody-16body/design-basis-w1-w2/design-16body-w2-allocation-results.json` | W2 分账结果数据 v2（逐体质量/重心/惯量、构件份额与合成总量） |
| `03-multibody-16body/w3-dat-assembly/w3-assembly-check-record-16body.md` | 更正 W3 组装与核查记录（v2 劈分版，2026-11-16 晚）：组装方法（整体单体 dat 切分 + I-1/I-3 六平面劈分 195 元 + EL10 式表头）、组装统计（面元 7,140、DIFF 碎片 5,651、复制节点 506）、独立核查 29/29、逐体体积残差归因、今晚试运行核对点。**2026-11-16 晚附记 §6（实跑与关门）**：v2/v3 两版试运行均死于 Deck 8 读入 EOF，Argon 修复版实跑成功并经 as-run 核查，**W3 关闭**；实跑 dat 已入仓 `w3-dat-assembly/output/`（见下行） |
| `03-multibody-16body/w3-dat-assembly/assemble-16body-dat-v2.py` | W3 v2 组装脚本：在整体单体 dat 上切分 16 体、劈分跨 I-1/I-3 面元、按 W2 v2 填 Deck 03/04（可重复运行；内部路径为执行时本地路径） |
| `03-multibody-16body/w3-dat-assembly/check-16body-dat-v2.py` | W3 v2 独立核查脚本：重解析写出的 dat，核对结构/计数/Deck 03-04/三笔账/逐体体积面积/劈分节点位置（29 项） |
| `03-multibody-16body/w3-dat-assembly/assemble-16body-dat-v2-manifest.json` | W3 v2 组装清单（dat MD5、逐体片数、劈分统计） |
| `03-multibody-16body/w3-dat-assembly/output/futi_16body.dat` | 更正 W3 **实跑定版** dat（2026-11-16 20:33 AQWA 实跑成功）：Muse v2 组装 → Argon 修复（Deck 05/06 表头尾注释去除、末尾补 Deck 09–18 NONE、全部单元行改 80 字符式等，血统与 as-run 核查见 W3 记录 §6）；987,594 B，MD5 `5cbc0e8475fb84f2acc553fca0b63bdd`，SHA-256 `128d27b111c33ebb6cdf2c05c530e619568e6ab0059e94026d650429aeafb8b8`；按 Saber 2026-11-16 指示统一命名（上传原名 `futi_16body_fixed.dat`）。v2/v3 两版（MD5 `8c77dcf0…` / `01dcdd8e…`）试运行死于 Deck 8 EOF、未入仓，本地保留 |
| `03-multibody-16body/w4-aqwa-run/w4-run-check-record-16body.md` | 更正 W4 求解与运行产物核查记录（2026-11-16）：`.MES` 清点 1,064 条 WARNING 分 7 类、0 ERROR/FATAL；`.LIS` 逐结构核查——DIFF 计数 16/16 与 W3 清单一致（Σ 5,651）、逐体质量/重心对 W2 v2 设计、装配总量 Σ 排水 20,157.83 m³ / Σ K33 4.46024×10⁶ / 体积加权浮心 z −13.6393 与整体单体基准一致；含逐体网格排水体积的开口归属口径说明（−0.83%…+2.08%，总量精确，非网格错误） |
| `03-multibody-16body/w4-aqwa-run/check-lis-w4.py` | W4 LIS 核查脚本：解析 16 个静水块与绕射建模检查块，逐体对 W1/W2 v2 设计表与 W3 清单、合成总量对整体单体 LIS 基准（可重复运行） |
| `03-multibody-16body/w4-aqwa-run/output/futi_16body.MES` | 16 体实跑求解器消息原件（321,555 B，5,257 行，MD5 `eed20cbb0ec6c4d772e3757d5e7a9e35`，SHA-256 `5925f40171446275353d4e822f3ce71cdc1edabbf48f8200dd7dbbe745304776`）：0 ERROR/FATAL；按 Saber 指示统一命名（上传原名 `FUTI_16BODY_2.MES`） |
| `03-multibody-16body/w4-aqwa-run/output/futi_16body.AH1` | 16 体实跑水动力数据原件（15,506,571 B，MD5 `cb2d1c4477df8bdfdb3c55804bb54206`，SHA-256 `a997f35c146f7919850bf84f2dc12db8490e019db19ed4f6b6f084a136b86616`）：**二进制 ≤25 MB，待网页上传入仓本目录**（本地原件已核验登记；上传原名 `futi_16body_3_i6na.AH1`）；W5/GATE-A 与 W6/BEMIO 的输入 |
| `03-multibody-16body/gate-a-verification/gate-a-verification-record-16body.md` | 更正 W5 / **GATE-A 关门记录**（2026-11-16）：AH1 三笔账（逐体对 W2 v2 在印刷精度内一致；合成总量——质量 +0.0009%、重心 z +0.00003 m、Izz +0.001%、独立核查 Ixx/Iyy +0.698% <2%）；激励力 corr+ 全谱合成对整体单体基准（5,745 掩膜点）中位复数误差 **0.104%**、相位中位 0.004°，corr− 95.7% / naive 102.9% 排除；LIS 印刷版独立核查 0.172%；低频残差带复测（≤6.04×10⁶ N·m/m、约峰值 5.4%，与 19 体同量级，处置沿 19 体）；含 K44/K55 输运方法学更正（同余输运 −3.84% 为方法受限、直接水线面聚合 −0.165%/−0.055% 为准） |
| `03-multibody-16body/gate-a-verification/verify-16body-ah1.py` | W5 三笔账脚本：解析 16 体 AH1 的 COG/COB/DISPLACEMENT/MASS/HYD，逐体对 W2 v2 分账 JSON、合成总量对单体 Deck 03/04 锚点，附静水刚度（两法）、附加质量抽查与固有频率（可重复运行；内部路径为执行时本地路径） |
| `03-multibody-16body/gate-a-verification/ah1-three-accounts-results.json` | 三笔账结果数据（逐体质量/重心/惯量偏差、合成总量、K33/K44/K55 两法、附加质量抽查频点、固有频率） |
| `03-multibody-16body/gate-a-verification/excitation-full-spectrum-16body.py` | W5 激励力全谱脚本：AH1 FORCERAO 三变体（naive/corr+/corr−）合成至总重心 + 与整体单体 LIS 合并表全谱裁决（5% 掩膜、逐自由度/分频段/低频带统计，可重复运行） |
| `03-multibody-16body/gate-a-verification/gate-a-adjudication-results.json` | 激励力裁决结果数据（三变体统计、corr+ 逐自由度与分频段、最不利点、抽查点、低频带逐通道） |
| `03-multibody-16body/gate-a-verification/excitation-full-spectrum-16body.npz` | 16 体激励力合成参考数据（25 浪向 × 47 频 × 6 自由度，三变体复数阵 + 合成重心）：**GATE-B 的 corr+ 对照锚**；二进制走网页上传 |
| `03-multibody-16body/gate-a-verification/excitation-full-spectrum-16body.csv` | 同上数据的表格版（逐浪向/频点的 corr+/corr− 幅值相位与 naive 幅值） |
| `03-multibody-16body/gate-a-verification/check-lis-waveforce-sum-16body.py` | LIS 印刷精度独立交叉核查脚本：16 体 LIS 逐结构 FK+绕射合并表（400 块）三法（plain/transfer/corr+）合成对整体单体 LIS（可重复运行） |
| `03-multibody-16body/gate-a-verification/check-lis-waveforce-sum-16body-results.json` | LIS 交叉核查结果（corr+ 中位 0.172%、plain 99.99%、transfer 102.97%） |
| `03-multibody-16body/w6-bemio/bemio_futi_16body.m` | 更正 W6 BEMIO 脚本（2026-11-16 备妥，**已于同日 23:11 由 Saber 在本地 MATLAB 运行成功**）：由已实跑通过的 19 体 REV 1 脚本机械适配（Nb=16、DOF=96、256 耦合块；hydro.file 基名 / hydro.Nb / 读后检查点等 REV 1 经验全数沿袭）；输入 = 本地 `futi_16body.AH1` + `futi_16body.LIS`，输出 `futi_16body.h5` + hydro.mat + 日志（产出存放见同目录 `output/README.md`） |
| `03-multibody-16body/w6-bemio/output/README.md` | 更正 W6 运行产出存放说明（2026-11-16 建）：登记各产出文件的存放位置与校验值；大文件（.h5 / hydro.mat）以 ZIP 形式存于 Release `16-output`，SHA-256 已登记在本文件末节；GATE-B 复核记录在 `../../gate-b-verification/` |
| `03-multibody-16body/w6-bemio/output/bemio_futi_16body_log.txt` | 更正 W6 BEMIO 运行日志（2026-11-16 23:11，Saber 回传，2,043 B，MD5 `0442effbbd6f992a6b070febeef24928`）：readAQWA 162.7 s、Nb = 16、DOF = 96、radiationIRF 66.9 s、excitationIRF 28.3 s、writeBEMIOH5 11.9 s、产出 `futi_16body.h5` 115,902,180 B；含 Ainf 在 readAQWA 后与 radiationIRF 后的两组打印值（GATE-B 核查材料） |
| `03-multibody-16body/gate-b-verification/gate-b-verification-record-16body.md` | 更正 W6 / **GATE-B 关门记录**（2026-11-16）：被验文件校验链（zip 与 GitHub digest 一致、解压实测）；BEMIO 激励约定在 16 体再证；逐体激励逆变换后对 AH1 中位 2.0×10⁻¹⁶；合成对 GATE-A corr+ 锚**幅值 max 0.386%、相位 max 0.187°**（最不利点全在 Mz 相消通道）；**低频带（ω ≤ 0.15）幅值 max 0.0018%——GATE-A 残差带不复现**；A/B 对 AH1（B 最差 4.8×10⁻⁸）；Ainf 对 NREL 表 4（+1.30/−0.80/−0.99/−0.99/+2.24/+0.34%）、对称残差 1.00×10⁻³；结构项（cg 逐位一致、ΣK33 与 GATE-A 一致到印刷精度、Σ 排水 +0.0002%） |
| `03-multibody-16body/gate-b-verification/gate-b-check-16body.py` | GATE-B 复核脚本：结构项 + 逐体激励逆约定比对 + corr+ 合成对锚（全谱与低频带）+ A/B 对 AH1 + Ainf 三项（可重复运行；内部路径为执行时本地路径） |
| `03-multibody-16body/gate-b-verification/gate-b-results-16body.json` | GATE-B 复核结果数据（结构项、逐体/合成激励统计、A/B 最差值、Ainf 对表 4 逐项偏差） |
| `03-multibody-16body/gate-b-verification/gate-b-synthesis-16body.npz` | GATE-B 合成数据（h5 口径合成阵 Fsyn_h5 + 逆变换逐体阵 Frec，25 浪向 × 47 频 × 6 自由度）：二进制，**待网页上传入仓本目录** |
| `03-multibody-16body/hydrostatic-cap-check/hydrostatic-cap-check-record.md` | **单体补盖静水回复刚度校核记录（2026-12-03 新增；2026-12-08 补齐全 16 体闭环验证）**：先对比 `Body 2/3/6` 补齐切口端盖单算与 16 体开口版（`.h5`），2026-12-08 补齐跑完其余 13 体后全量聚合验证 `Σ DISP +0.0001%`、`Σ K33 -0.0031%`、`K44/K55 -0.0038%/-0.0023%`，12 全浸浮筒段刚度均归零至 `< 0.59 N/m` / `≤ 2.20×10⁴ N·m/rad`，并附 `.h5` 静水补丁工具说明 |
| `03-multibody-16body/hydrostatic-cap-check/gen_capped_single_body_dat.py` | **单体补盖静水刚度校核生成器（2026-12-03 新增）**：从 `futi_16body.dat` 抽出 `Body 1..16`、保留原形状/坐标/质量/惯量并将水下切口闭环补齐 `TPPL DIFF` 外法向端盖（12 个全浸段水下散度 `|ΣA·n| ≤ 1.5×10⁻¹³`、0 开口边），输出 `dat/cap_body01_CEN.dat` .. `dat/cap_body16_300_COL.dat`（`06DIRN 25 -180 180` + 单频点 `0.1000`，秒级输出 `.LIS/.AH1`） |
| `03-multibody-16body/hydrostatic-cap-check/compare_capped_vs_16body_hyd.py` | **单体补盖 vs 16 体静水刚度比对脚本（2026-12-03 新增）**：解析 `futi_16body.AH1` 与工作机跑出的 `cap_body*.AH1`，逐体对比排水量、CoB、`K33/K44/K55` 及 6×6 `HYDSTIFFNESS` 最大绝对差，跑全 16 体时额外校验封闭单体聚合总刚度，结果存 `cap_vs_16body_hyd_report.json` |
| `03-multibody-16body/hydrostatic-cap-check/dat/cap_body01_CEN.dat` .. `cap_body16_300_COL.dat` | 同上脚本生成的 16 个水下闭合单体 AQWA 输入文件（共 16 个 `.dat`） |
| `03-multibody-16body/hydrostatic-cap-check/AH1/cap_body01_CEN.AH1` .. `cap_body16_300_COL.AH1` | 工作机 AQWA-Line 2022 R1 实跑产出的全套 16 个补盖封闭单体 `.AH1` 原件（2026-12-03 首传 `Body 2/3/6`，2026-12-08 补齐全部 16 个） |
| `03-multibody-16body/hydrostatic-cap-check/patch_h5_capped_hydrostatics.m` | **`.h5` 静水属性无损补丁脚本（2026-12-08 新增，纯 MATLAB）**：自动备份 `futi_16body_open16_backup.h5`，校验 `cg` 对齐与矩阵存储方向，将 `AH1/` 下 16 个补盖单体的 `disp_vol`、`cb` 与 `linear_restoring_stiffness` 写入 `futi_16body.h5`（不动 $A, B, F_{\text{exc}}$），写后回读校验并提醒备份 `s4_results` / `Gimbal_LC2` 防缓存误跳 |
| `03-multibody-16body/w7-wecsim-assembly/w7-damping-decision-annex-16body.md` | W7 前置决策附件（16 体，2026-11-17，决策过程记录；**口径已于 2026-11-21 定案**，见阻尼方案三行）：导师置零建议（选项 D，Saber 转述）与前提核查（分布不可核验成立 / 整体可核验不成立，附 GATE-A 与 GATE-C 证据）；共振量级实算（ζ_rad 垂荡 0.012% / 纵摇 0.087% vs 表 5 ζ_visc 2.16% / 1.02%，置零峰值高估约 ×186 / ×12.7）；选项 A 的 16 体投影面积份额与逐体 Bq（方法经 19 体备案复现验证）；四选项对照与待定事项 |
| `03-multibody-16body/w7-wecsim-assembly/area-shares-16body.py` | 选项 A 的 16 体逐体投影面积份额计算脚本：与 19 体备案同一方法，先以 5 段几何复现备案全部公布值验证，再算 4 段 16 体（可重复运行） |
| `03-multibody-16body/w7-wecsim-assembly/area-shares-16body.json` | 同上结果数据：三向总账（2,160.81 / 2,138.32 / 1,916.13 m²）、浮筒占比（53.72% / 53.23% / 74.38%）、16 体逐体 Bq（三向加总与表 5 精确一致） |
| `03-multibody-16body/w7-wecsim-assembly/zeta-rad-visc-16body.py` | 共振阻尼比量级计算脚本：实跑 AH1 的 DAMPING/ADDEDMASS 全耦合块刚体合成至整体重心，在垂荡/纵摇固有频率处插值算 ζ_rad，并与表 5 等效线性 ζ_visc 对比（可重复运行；内部路径为执行时本地路径） |
| `03-multibody-16body/w7-wecsim-assembly/zeta-rad-visc-16body.json` | 同上结果数据（ζ_rad、临界阻尼、逐幅值 ζ_visc 与置零峰值高估倍数） |
| `03-multibody-16body/w7-wecsim-assembly/w7-damping-ab-test-note.md` | W7 决策支持 #2（2026-11-17，**非已定口径**）：粘性阻尼加/不加的整体刚体频域 A/B 对比——细化网格共振峰比 ×43（垂荡）/×36（纵摇）/×42（横摇）；JONSWAP（Hs=3）RMS 比：Tp ≤ 8 s 时 ≤×1.1、Tp ≥ 10 s 纵摇 ×4.5–7.0、Tp=20 s 垂荡 ×4.0；结论「置零影响不大」仅短周期海况成立；含粗网格分辨率伪影警告（粗网格峰值比 ×1.1–1.2 不得引用）与垂荡激励相消凹陷的单体 LIS 回查证据 |
| `03-multibody-16body/w7-wecsim-assembly/rao-damping-ab-refined.py` | A/B 对比细化网格脚本：A/B/F 样条插值至 Δω=0.0005 求峰、复合网格谱积分、等效线性化自洽迭代（可重复运行；内部路径为执行时本地路径） |
| `03-multibody-16body/w7-wecsim-assembly/rao-damping-ab-refined-results.json` | 同上结果数据（细化峰值与逐 Tp 的 RMS 对比） |
| `03-multibody-16body/w7-wecsim-assembly/rao-damping-ab-test.py` | A/B 对比粗网格版脚本（AQWA 原网格）：其峰值/RMS 因共振带宽不可分辨而系统性低估，**仅留存备查、数字不得引用**（见试验说明 §1/§5） |
| `03-multibody-16body/w7-wecsim-assembly/rao-damping-ab-results.json` | 粗网格版结果数据（留存备查，不得引用） |
| `03-multibody-16body/w7-wecsim-assembly/rao-damping-ab.csv` | 粗网格版 RAO 表（0°/90° 浪向，垂荡/纵摇/横摇，两工况；留存备查） |
| `03-multibody-16body/w7-wecsim-assembly/w7-viscous-damping-brief-report.md` | 粘性阻尼简要报告（2026-11-18，按 Saber 要求汇编，简明排版）：粘性阻尼的重要性（表 5 出处与共振阻尼比量级）、加/不加粘性阻尼的初步验算对比（细化网格 A/B 试验：共振峰比值与逐 Tp 的 RMS 比值）、四种备选处理方式（置零/整体施加/投影面积拆分/Morison 标定）；数据均引自本节决策附件与 A/B 试验说明（阻尼口径已于 2026-11-21 定案，见阻尼方案） |
| `03-multibody-16body/w7-wecsim-assembly/w7-damping-scheme-16body.md` | **W7 阻尼方案（16 体，2026-11-21 定案，W7 装配执行口径）**：主版 S1 = Cd 加权面积分配（水平 Cd 先验 DNV-RP-C205 立柱 1.2 / 浮筒段 2.0；垂向面积分配 × 径向标定权重，β*=16.77，使装配纵摇涌现二次阻尼对齐表 5——未标定时涌现为表 5 的 2.88 倍）+ 置零版 Z 作 GATE-C 对照（同装配并行衰减/RAO，预期被证伪留档）；装配对账预测（平动总量精确、横摇涌现 +3.1%、艏摇 −14.6%、交叉项 +48%～+53% 为模型形式局限并附下限论证）；敏感性版 S2/S3 与阶段 4 不确定性带安排；两版对比的步骤与基准（衰减对论文、RAO 对 AQWA、截面力只互比） |
| `03-multibody-16body/w7-wecsim-assembly/cd-weighted-damping-16body.py` | 阻尼方案计算脚本：Cd 加权分配（含 S2/S3 变体）+ 装配涌现对账（转动/交叉项公式见脚本头注）+ β 二分求解；自检 = 比例 1、β=0 时复现 `area-shares-16body.json` 逐体值（最大相对偏差 5.5×10⁻¹⁶）（可重复运行） |
| `03-multibody-16body/w7-wecsim-assembly/cd-weighted-damping-16body.json` | 同上结果数据：S1/S2/S3 三版逐体 Bq 全表、三向总量（与表 5 精确一致）与涌现对账值、β* |
| `03-multibody-16body/w7-wecsim-assembly/custom-coefficient-damping-16body.py` | 自定义系数面积分配脚本（2026-11-22 草案，2026-11-25 随三版并行修订入仓）：按导师意见改自定义系数法（权重 = 投影面积 × 自定义系数 k，不用 Cd、不引 DNV 先验）；K1 主版数据（系数比 1.0 + 垂向径向标定 β=15.9886）；自检含复现旧 S1（r_k=5/3）与旧 S0（r_k=1、β=0）两项（可重复运行） |
| `03-multibody-16body/w7-wecsim-assembly/custom-coefficient-damping-16body.json` | 同上结果数据：K1 及 K_sens1667/K_sens250/K_nocal 四组逐体 Bq 全表、三向总量（与表 5 精确一致）与涌现对账值、β*；K1 数组已进装配数据文件 `w7-assembly-data-16body.m`（`quadDragK1`） |
| `03-multibody-16body/w7-wecsim-assembly/w7-assembly-checklist-16body.md` | **W7 装配清单（16 体，2026-11-22，执行用核对表）**：输入清单（.h5 校验值、AH1 实跑值出处）、16 体逐体质量/重心/惯量赋值表（AH1 值，总质量自检 17,854.16 t）、15 个刚性约束体对与界面径向位置、S1 逐体阻尼赋值表与 Z/S2/S3/S0 安排、装配后单位运动试验复测表（涌现预测值）、GATE-C 执行顺序（衰减对论文、RAO 对 AQWA、约束反力检查）与阶段 4 交接；阻尼挂法为未定项，建模时按软件功能定；数字逐项回源，衰减周期判据处注明 0.315/0.466 与 0.316/0.474 两种口径的来源；2026-11-22 晚 §1 补记惯量积 Ixy 更正说明 |
| `03-multibody-16body/w7-wecsim-assembly/w7-assembly-data-16body.m` | **W7 装配数据脚本（16 体，2026-11-22，机器可读数据）**：16 体质量（kg）/质心/主惯量对角（AH1 实跑值）、逐体二次阻尼矩阵 quadDragS1/S2/S3/S0 与 quadDragZ（6 列，转动列恒 0）、15 个约束体对与全局位置（W1 段界半径 × 链方向，z=−16.5）；文件头注明阻尼挂法为 WEC-Sim 原生 `body(i).quadDrag.drag`（2026-11-22 查官方文档确认：逐体二次拖曳、按体自身速度计、静水口径；待装配单位运动试验实证后正式补记方案 §六）；由生成脚本从已核 JSON 自动生成，勿手改数值；**2026-11-22 晚更正**：补 `bodyInertiaProducts` 惯量积数组（60° 链 4 段 +2.289×10⁶、300° 链 4 段 −2.289×10⁶ kg·m²，AH1 实跑值），文件头阻尼挂法改注为 diag() 展开 6×6（WEC-Sim v7.1.0 bodyClass 断言 drag 须为 6×6）；修正版 7,225 B、SHA-256 0a75d5f4…；**当晚 21:15 巡检所推为更正前版本（commit 8ddb83c），作废，以修正版为准** |
| `03-multibody-16body/w7-wecsim-assembly/gen-w7-assembly-data.py` | 上一行的生成脚本：读 GATE-A 三笔账与 Cd 加权分配结果 JSON 生成 .m 数据文件，内嵌自检（总质量 17,854.16 t、四版阻尼三向总量与表 5 一致、段质心半径与 W1 段界中点吻合 <0.01 m）（可重复运行；2026-11-22 晚已按惯量积更正修订） |
| `03-multibody-16body/w7-wecsim-assembly/wecSimInputFile_16body.m` | **16 体 WEC-Sim 输入文件（2026-11-22 初版；2026-11-25 修订）**：按 MOST 模板口径改写——删 wind/windTurbine/mooring 三段（纯浮体状态 B）；16 个 body 引 `futi_16body.h5` 与装配数据脚本；`simu.b2b=1`、gravity=9.81、rho=1025、`explorer='off'`、逐体二次阻尼 `diag(quadDragS1(i,:))`；**2026-11-25 补齐根体 `Floating (6DOF)` 接地对象 `Constraint16`（`location=[0 0 0]`）及 15 道界面局部 `orientation.z/y`**，同日 Saber 实机跑通输入变量核对 |
| `03-multibody-16body/w7-wecsim-assembly/build_SModel_16body.m` | **16 体 Simulink 自动建模脚本（2026-11-25 新增）**：依据 Saber 上传的官方模板 `SModel_16body.slx` 解析出本机库路径与端口结构后编写；支持备份原模板并清空旧风机/系泊块（保留官方 Simscape Multibody 配置），一键自动生成 `Global Reference Frame` + `Constraint16`（`Floating 6DOF`）+ 16 个 `Rigid Body` + 15 个 `Fixed` 约束的完整无闭环树形拓扑 |
| `03-multibody-16body/w7-wecsim-assembly/build_SModel_16body_full.m` | **16 体 + MOST 全系统自动建模脚本（2026-11-26 新增，V2.7 主线）**：在 `build_SModel_16body.m` 基础上保留纯浮体备份 `SModel_16body_pure_backup.slx`，自动接入 `MOST_Lib/Wind turbine`（`IEA15MW`）与 `WECSim_Lib_Moorings/MooringNLStatic` 并连线至 `Body1`（共 35 个模块） |
| `03-multibody-16body/w7-wecsim-assembly/wecSimInputFile_16body_full.m` | **16 体 + MOST 全系统输入文件（2026-11-26 新增，V2.7 主线）**：16 体 `.h5` + `quadDragK1`（1.0 版）+ `MOST` `wind`/`windTurbine`（8 m/s `WIND_8mps.mat`）+ `MooringNLStatic`（3 根 850 m 悬链线）；保留 `b2b=1`、`gravity=9.81`、`rho=1025`、`inertiaProducts`；已在 R2025a/v7.1.0 跑通 30 s `noWave` 静水+风首跑（工作机运行时改名为 `wecSimInputFile.m`） |
| `03-multibody-16body/w7-wecsim-assembly/output/simulation_16body_full_30s.log` | **全系统 30 s 首跑控制台日志（2026-11-26 归档，6,077 B）**：16 体质量/CG/惯量积 + 16 约束全数正确读入，`noWave` + `8 m/s` 风 61.87 s 零报错跑完；实测 `body(1)` CG 垂向坐标均值 `−4.1920 m`（相对初值 `−3.7310 m` 净下沉 `Δz = −0.4610 m`）、系泊垂向力 `−6.021 MN`、塔基垂向力 `−23.83 MN` |
| `03-multibody-16body/w7-wecsim-assembly/wecSimInputFile_16body_case.m` | **全系统参数化工况输入驱动（2026-11-26 新增，V2.7 W7/GATE 1B）**：读取 `w7_case_cfg.mat` 动态切换 `noWaveCIC`（自由衰减）/ `regular` / `noWave`、风况（`still` 0 m/s LUT 停机 / `constant` / `turbulent`）、阻尼三版（`K1`/`S1`/`Z`）与 `deduct100t` 开关；保留全部 V2.7 红线设置 |
| `03-multibody-16body/w7-wecsim-assembly/run_w7_gate1b_suite.m` | **W7 / GATE 1B 总验收批处理脚本（2026-11-26 新增；2026-11-27 修订定版）**：在工作机上顺序执行单位运动 `quadDrag` 代数自检、静风 4 自由度自由衰减（`noWaveCIC`、`cicDt=0.1`、停桨去气动 `Aeroloads_IEA15MW_parked.mat`、借 `SModel_16body_decay.slx` 中 `Constraint16` `Bushing Joint` 施加初位移并实机复核 `forceMorisonAndViscous`）、以及 `0°` 规则波+额定风基准（谐波回归 RAO + 60°/300° 截面比较），输出至 `gate1b_results/`，现已仅用 `K1` 完成实跑关门 |
| `03-multibody-16body/w7-wecsim-assembly/w7-gate1b-verification-record-16body.md` | **W7 / GATE 1B 总验收与关门记录（2026-11-27 新增）**：记录 `K1` 全套 5 工况实跑结果——`liveDragErr ≤ 1.99e-16`、`Constraint16 = 0`、表 11 频率（垂荡 `+0.10%`、纵摇 `-0.54%`、纵荡 `+3.82%`、艏摇 `+1.50%`）、4 自由度正斜率二次阻尼衰减、及 `10.59 m/s` 规则波下转子反扭矩导致 `+0.448°` 横倾并打破 60°/300° 对称的实证；正式锁定 `quadDragK1` 并关门阶段 3 |
| `03-multibody-16body/w7-wecsim-assembly/output/gate1b_verification_summary.txt` | **W7 / GATE 1B 实跑文本汇总原件（2026-11-27 归档，15 行）**：MATLAB R2025a / WEC-Sim v7.1.0 全套 `K1` 验收控制台汇总（SHA-256 `b8c4eea8…`） |
| `03-multibody-16body/w7-wecsim-assembly/output/gate1b_summary.json` | **W7 / GATE 1B 实跑结构化数据原件（2026-11-27 归档）**：含 `unitAlgebraic`、4 自由度衰减全部峰值/周期/阻尼比/瞬时力误差与 `regularWave` RAO/均值/对称度（SHA-256 `ecac5af3…`） |

## 04-pontoon-sectional-loads（阶段 4：下浮筒截面内力提取与校核，2026-11-30 新建）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `04-pontoon-sectional-loads/build_SModel_16body_s4.m` | **阶段 4 Simulink 自动建模脚本（2026-11-30 新增）**：基于 W7 模板配置生成 `SModel_16body_s4_fixed_ref.slx`（3 线 `MooringNLStatic` 分拆为 `nLines=1` 挂回外柱 `Body6/11/16` + 15 道 `Fixed`）与 `SModel_16body_s4.slx`（外柱分拆系泊 + 15 道 `Fixed` 内部 `Weld Joint` 原位替换为 `sm_lib/Joints/Gimbal Joint`，保留内部位置/方位 `Rigid Transform`，显式锁定 `CompositeWrenchDir='BaseOnFollower'`、`N*m/rad` 与 `N*m/(rad/s)` 单位并增导出 `flexAngle<N>_out`） |
| `04-pontoon-sectional-loads/wecSimInputFile_16body_s4.m` | **阶段 4 参数化输入驱动（2026-11-30 新增；2026-12-01 标定修订；2026-12-03 增并行参数字段）**：保留 V2.7 红线（`Body1=1,120.10 t`、`b2b=1`、`quadDragK1`、`cicDt=0.1`）；设 3 个单线 `mooring(1:3)`（`r=58 m, z=-14 m`，`180°/60°/300°`）；设 `hingeK=[3.04e11, 3.54e11, 8.53e11]` 与 1.0% 结构阻尼比 `hingeC`（参考频率由单铰估算 `221` 标定为实测一阶弯曲模态 `6.28 rad/s`，默认 `dt=0.0005 s`、`endTime=120 s`），支持 `simuMode`（`normal`/`accelerator`）、`h5File`/`mostDataDir` 隔离传参及 `K1`/`Z`/`S3`/`K1_noEndcap` 敏感性与规则/JONSWAP 不规则波 |
| `04-pontoon-sectional-loads/run_s4_verification_and_baseline0.m` | **阶段 4 校验与 `Baseline 0` 批处理脚本（2026-11-30 新增；2026-12-01 修订）**：顶层 `base` 直接调用 `wecSim` 并支持 `s4_skip_existing` 缓存续跑；Phase A 含 `V2 k×1000` 刚接回归（`ode4 @ dt=2e-5 s`，含 1.00 s 低通波频比对）、`V3/V4`（`omegaRef=6.28`，`dt=0.0005 vs 0.00025 s` 收敛、$M=-k\theta-c\dot{\theta}$ 与 `1.00 Hz` 衰减检查）、`V0` 静水与 `V1` 参考；Phase B 执行 `Baseline 0` 6 主工况 + 4 敏感性对照，结果存 `s4_results/` |
| `04-pontoon-sectional-loads/run_s4_baseline0_parallel.m` | **阶段 4 Phase B 多核并行主控脚本（2026-12-03 新增，2026-12-04 改用独立 `matlab -batch` 多进程并默认 `normal`，2026-12-08 将 `B0_S_hingeZeta0` 锁定 `dt=0.0002 s` 防重跑发散）**：无需 Parallel Computing Toolbox，基于独立 `matlab -wait -batch` 子进程池异构调度（优先启动 400 s `LC5`、其余 9 个 60–120 s 工况并行塞满多核，每 15 s 输出实时日志心跳），每个子进程在沙盒 `s4_par_work/` 顶层 `base` 工作区直接调用 `wecSim`（彻底规避 `SrcWorkspace='parent'` 冲突与控制台句柄卡死）并只读共享 `futi_16body.h5` 与 `mostData/`，默认跳过中文路径易卡死的 `accelerator` 编译探针（纯英文路径可显式传 `tryAccel=true` 开启），自动复用 `s4_cmp_results/Gimbal_LC2.mat`；结束后自动运行 `postprocess_s4_sectional_loads` 并导出 15 截面三轴相对转角汇总 `s4_flex_angles_summary.csv/.txt` |
| `04-pontoon-sectional-loads/run_s4_hinge_vs_fixed_cmp.m` | **阶段 4 单工况“刚接 vs 三轴柔性铰”快速对比脚本（2026-12-02 新增）**：先对已有旧版 `V1/V4` 做 `[30, 40] s` 频谱与 `0.10 Hz` 最小二乘诊断；再在同套外柱分拆系泊下跑 `LC2`（`10.59 m/s`、`H=3 m, T=10 s`）`Fixed_LC2`（`dt=0.01 s`）vs `Gimbal_LC2`（`wRef=6.28`, `dt=0.0005 s`），在 `[80, 120] s` 对比平台运动、功率、15 截面弯曲/扭转/侧弯及 Von Mises 应力并输出报告至 `s4_cmp_results/` |
| `04-pontoon-sectional-loads/output/s4_hinge_vs_fixed_cmp_report.txt` | **阶段 4 刚接 vs 柔性铰 `LC2` 实跑对比报告原件（2026-12-02 工作机实跑产出，37 行）**：含旧版 `V1 vs V4` `1.001 Hz` 诊断及 `[80, 120] s` 全指标对比表 |
| `04-pontoon-sectional-loads/s4-hinge-vs-fixed-cmp-record.md` | **阶段 4 刚接 vs 三轴柔性铰实跑对比与参考坐标/策略记录（2026-12-03 新增）**：汇总 `LC2` 实跑结果（最大转角 `0.0663°`、控制截面 `300° I-0` 应力差 `0.80%`、全平台 `T ≤ 3.14%` / `Mz ≤ 3.60%`）、体心 vs 接触面坐标系 DMB 文献依据及后续保留柔性铰提取相对转角策略 |
| `04-pontoon-sectional-loads/postprocess_s4_sectional_loads.m` | **阶段 4 截面内力与 Von Mises 应力后处理脚本（2026-11-30 新增；2026-12-01 修订）**：按路线 V2.7 §6.2–§6.3 提取 15 截面 `[N, Vy, Vz, T, My, Mz]` 稳态统计（规则波跳过前 `0.65*tEnd` 瞬态），计算 `t_eq=37.6 mm` 与下界 `t=30.0 mm` 时程 Von Mises 应力与 S355 安全系数，定位控制截面并导出 TXT/CSV/JSON 汇总 |
| `04-pontoon-sectional-loads/postprocess_s4_psd.m` | **阶段 4 频域 PSD 与频带能量占比分解脚本（2026-12-04 新增，零工具箱依赖）**：基于纯基础 MATLAB Hann 窗 Welch FFT，读取 `s4_results/*.mat`（`B0_LC5_rated_JS`、`B0_LC2_rated_reg`、`B0_S_hingeZeta0`），定量分解平台固有频率（`0.01–0.065 Hz`）、波浪主频（`0.065–0.30 Hz`）与一阶弯曲模态（`0.70–1.50 Hz`）能量占比，导出 `s4_psd_summary.txt/.json` 与 2 张频谱图 |
| `04-pontoon-sectional-loads/s4-baseline0-verification-record.md` | **阶段 4 `Baseline 0` 截面载荷与 S355 强度校核关门记录（2026-12-08 新静水版取代 12-04 初版）**：汇总三级递进核验、4 核一次性 10/10 工况控制截面内力/应力/转角、`B0_LC5_rated_JS` 空间分布、刚柔与铰阻尼消融、4 组敏感性、PSD 频带能量分解、新旧静水刚度版本复核（`VM37.6` 偏差 `-0.015%~+0.024%`、`LC0` `180°` 扭矩归零 `-97.44%`）及阶段 5 基线交接 |
| `04-pontoon-sectional-loads/output/s4_sectional_loads_summary.json` | **阶段 4 `Baseline 0` 截面内力与应力汇总原件（2026-12-08 补盖静水定版，264,602 B，SHA-256 `a04790e4…`）**：后处理脚本导出的干净 10 个 `B0_*` 工况 15 截面内力统计、Von Mises 应力及 S355 安全系数（无历史 Phase A 混入） |
| `04-pontoon-sectional-loads/output/s4_sectional_loads_summary.csv` | **阶段 4 `Baseline 0` 15 截面统计汇总 CSV 版（2026-12-08 补盖静水定版，36,187 B，SHA-256 `1ecb340e…`）**：10 工况 × 15 截面内力、应力与安全系数平面表 |
| `04-pontoon-sectional-loads/output/s4_sectional_loads_report.txt` | **阶段 4 `Baseline 0` 15 截面载荷可读报告原件（2026-12-08 补盖静水定版，20,984 B，SHA-256 `ea3fba07…`）**：逐工况 15 截面详表与控制截面定位 |
| `04-pontoon-sectional-loads/output/s4_flex_angles_summary.csv` | **阶段 4 `Baseline 0` 15 截面三轴相对转角汇总原件（2026-12-08 补盖静水定版，32,535 B，SHA-256 `35e46d27…`）**：各工况稳态窗内 15 道 `Gimbal Joint` 三轴转角均值/绝对峰值/RMS（deg） |
| `04-pontoon-sectional-loads/output/s4_parallel_run_log.txt` | **阶段 4 Phase B 4 核主批运行日志原件（2026-12-08 补盖静水定版，1,355 B，SHA-256 `3a1856e3…`）**：一次性 10/10 零失败完赛日志（壁钟 `66.1 min`、`C16max = 0.0`、`B0_LC5` `3937.3 s`、`B0_S_hingeZeta0` `1669.6 s`） |
| `04-pontoon-sectional-loads/output/s4_psd_summary.txt` | **阶段 4 频域 PSD 能量分解汇总表原件（2026-12-08 补盖静水版重算，1,783 B，SHA-256 `f8582342…`）**：`postprocess_s4_psd.m` 实测输出的 3 工况 4 通道五频带能量占比与主峰频率汇总 |
| `04-pontoon-sectional-loads/output/s4_psd_summary.json` | **阶段 4 频域 PSD 能量分解结构化数据原件（2026-12-08 补盖静水版重算，4,927 B，SHA-256 `f7e469f5…`）**：同上频带占比、总波动方差与主峰频率机器可读版 |
| `04-pontoon-sectional-loads/output/fig_s4_psd_lc5.png` | **阶段 4 `B0_LC5_rated_JS` 频域 PSD 实测图（2026-12-08 补盖静水版重算，54,928 B，SHA-256 `66347c81…`）**：展示控制截面 `300° I-0`（低频固有带 `79.41%` / 波浪带 `20.58%` / `1 Hz` `0.00%`）与塔基弯矩（`69.69%` / `30.30%` / `0.00%`）PSD 分布 |
| `04-pontoon-sectional-loads/output/fig_s4_psd_zeta_ablation.png` | **阶段 4 `LC2` 阻尼消融 PSD 实测图（2026-12-08 补盖静水版重算，88,653 B，SHA-256 `22697e7b…`）**：实证 `0–0.35 Hz` 频段 `ζ=0%` 与 `ζ=1%` 重合、`1.00 Hz` 振铃峰压降 5 个数量级（`96.24% → 0.02%`） |

## 05-wec-impedance-control（阶段 5：柱内惯性式 WEC 阻抗控制与互馈增益，2026-12-10 新建）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `05-wec-impedance-control/s5-load-case-matrix.md` | **阶段 5（兼阶段 4 基准升级）正式对比工况矩阵与控制整定规范（2026-12-10 双轮复核定稿）**：对标 IEC 61400-3-2 / IEA Wind Task 49 VolturnUS-S 缅因湾基准（Sirkis et al., 2026）与罗扬好、李良（2026）四级范式，给出 4 规则波（严格整周期窗与波频滤波要求）+ 6 不规则波（单变量错位对照与 DLC 6.1 `V=0` 口径说明）参数表、`0.036 Hz` 主版 `Control P` / `Control P-wave @ 10 s` / `Control I` 调谐分工、干舱行程与软弹簧重力静下垂红线及全流程柔性铰执行规范 |

## references（参考文献与规范原件）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `references/SOURCES.md` | 本目录索引（出处对照表） |
| `references/nrel-tp-5000-76773-volturnus-s-platform.pdf` | NREL/TP-5000-76773（2020-07）原件 PDF，2,327,676 B：UMaine VolturnUS-S 平台定义 |
| `references/nrel-tp-5000-75698-iea-15mw-turbine.pdf` | NREL/TP-5000-75698（2020-03）原件 PDF，6,290,390 B：IEA 15 MW 参考风机定义 |
| `references/nrel-tp-5000-76773-volturnus-s-platform-zh.md` | NREL/TP-5000-76773 中文版（2026-11-16 翻译）：自然中文（非直译），数字/单位/公式原样保留，表格译表头表题、数据照搬，图只译图题、图面未重绘，参考文献条目保留英文 |
| `references/nrel-tp-5000-76773-volturnus-s-platform-zh.docx` / `.pdf` | 同上中文版的 Word / PDF 版（PDF 19 页） |
| `references/nrel-tp-5000-75698-iea-15mw-turbine-zh.md` | NREL/TP-5000-75698 中文版（2026-11-16 翻译）：口径同 76773 中文版（含附录 A 叶片截面、附录 B 塔架与地基建模） |
| `references/nrel-tp-5000-75698-iea-15mw-turbine-zh.docx` / `.pdf` | 同上中文版的 Word / PDF 版（PDF 34 页） |
| `references/ouc-undergraduate-thesis-spec.doc` | 《中国海洋大学本科毕业论文（设计）撰写规范》，273,689 B |

## bibliography（参考文献阅读清单，2026-11-16 新建）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `bibliography/reading-list.md` | 参考文献阅读清单（2026-11-16 编制，同日补充后共 21 篇；2026-11-21 增补 Souza et al. 2024 为 [20] 后共 22 篇，原 [20] Xu、[21] Gu 顺延为 [21]、[22]，Gu 原文 PDF 文件名仍为 `21-` 前缀、待 Saber 确认后改名；2026-12-11 增补罗扬好、李良 2026 为 [23] 共 23 篇）：按"年份由老到新（1950–2026）+ 内容由广入深"的单一阅读顺序编排，分六个阅读阶段，每篇附定位说明与对应课题环节；出版信息逐条经公开检索核对，DOI 仅标注已核实者。其中 [14] Gaertner et al. 2020（NREL/TP-5000-75698）与 [15] Allen et al. 2020（NREL/TP-5000-76773）原件已在 `references/`，本目录只存清单、不重复存原件 |
| `bibliography/09-jonkman-2009-5mw-reference-turbine.pdf` | 清单 [9] 原文（852,209 B，75 页）：NREL/TP-500-38060 公开报告，经 NREL 官方 FAST 仓库镜像取得，2026-11-16 网页上传入仓（提交 949c32c） |
| `bibliography/11-yu-2014-wec-sim-tool.pdf` | 清单 [11] 原文（903,883 B，8 页）：WEC-Sim METS 2014 论文，OSTI 公开件 SAND2014-3013C，同上入仓 |
| `bibliography/13-perez-collazo-2015-combined-wave-wind-review.pdf` | 清单 [13] 原文（1,807,816 B，39 页含仓储封面）：风浪联合开发综述，普利茅斯大学 PEARL 仓储作者接受稿，2026-11-16 经浏览器通道下载、网页上传补入（提交 003af7a） |
| `bibliography/16-sirigu-2022-most.pdf` | 清单 [16] 原文（1,171,765 B，10 页）：MOST，IOP 开放获取，同上入仓 |
| `bibliography/17-petracca-2022-hybrid-wind-wave-design.pdf` | 清单 [17] 原文（4,219,855 B，28 页）：混合风浪系统设计与技术经济分析，MDPI 开放获取，同上入仓 |
| `bibliography/21-gu-2025-15mw-fowt-wec-combined.pdf` | 清单 [22] 原文（6,843,520 B，15 页）：15 MW 浮式风机+WEC 组合概念，CC 许可开放获取（Tethys 托管出版社版），同上入仓 |
| `bibliography/13-2025294_罗扬好_L.pdf` | 清单 [23] 原文（3,609,522 B，15 页，SHA-256 `21318aaf…`）：罗扬好、李良（2026）《计及水弹性变形的超大型风浪联合系统时域耦合分析》（*海洋工程* 44(2): 1–15），2026-12-11 由 Saber 提供并移入 `bibliography/` 推送入仓 |

## Float8（独立技术路线外部验证目录，2026-12-11 新建，与主课题 01–05 严格隔离）

| 仓库路径 | 来源 / 说明 |
|---|---|
| `Float8/Mega-Float 8体分段平板水弹性与铰链位置对照验证任务计划书.md` | **外部基准验证任务计划书（现行版 `v3.1`，2026-12-14 下午定版，19,528 B，SHA-256 `a4518a5b…`）**：回归 Yago & Endo (1996) 纯平板淡水水槽自然平衡基准（`ρ=1,000`、`9,000 t`、`EI=4.835×10¹¹`、Fig. 12/14 双指标与 `28.57 MN·m/m`），修正 `v3.0` 残留的 `3.75 m` 网格回退、`9` 站 `L/8` 测点（含 `±150 m`）及 `2+7` 模态计数，并锁定共用 `.h5` 复用方案 |
| `Float8/PROGRESS.md` | **Float8 独立进度记录（2026-12-20 `Ainf` 闭环更新，10,430 B，SHA-256 `943bfbf6…`）**：同步记录 `Ainf` Ogilvie 修正、5/5 波长高精闭环与转向主课题阶段 5 |
| `Float8/1996_341.pdf` | **Yago & Endo (1996) 原文 PDF（2026-12-14 入仓，1,678,430 B，12 页，SHA-256 `40ca4f9e…`）**：*浅喫水箱形浮体の波浪中弾性応答について—大型模型による水槽試験—*（日本造船学会論文集 Vol. 180, pp. 341–352），Mega-Float 300×60×2 m（1/30.77 VL10 模型）位移 Fig. 12 与实测弯矩 Fig. 14 原始实验出处 |
| `Float8/gen_megafloat_8body_dat.py` | **Mega-Float 8 体 AQWA 输入生成脚本（2026-12-14，11,325 B，SHA-256 `e20e0645…`）**：程序化生成 `1.50×1.50 m` 均匀网格、8 体独立节点集、`02PMAS` 与 `06FDR1..8`（`40` 频点 `0.05–2.00 rad/s`）的 80 列 ASCII `.dat` |
| `Float8/megafloat_8body.dat` | **Mega-Float 8 体 HYDI 定版输入 Deck（2026-12-14 重生成并实跑，2,277,248 B，34,691 行，SHA-256 `f6126a59…`）**：300×60×2 m（吃水 0.50 m）等分 8 段、`1.50 m` 均匀精网格（`17,558` 节点、`8,480` `DIFF`、`8,480` `DRY`、`8` `PMAS`；`SharedNodes=0`、`BadNormals=0`）、`40` 频点 `0.0500–2.0000 rad/s`（含 `0.5851 / 0.7148 / 1.0134 / 1.4334`） |
| `Float8/MEGAFLOAT_8BODY.MES` | **Mega-Float 8 体 AQWA 实跑日志（2026-12-14 12:16 产出，180,482 B，2,954 行，SHA-256 `33e5f3ab…`）**：真实 `ERROR/FATAL = 0`；含预期 `2` 处 Rule #1（`GOON` 忽略）、`2` 处外体切口 `0.67%` 静力不平衡与 `588` 条开口边界提示 |
| `Float8/megafloat_8body.AH1` | **Mega-Float 8 体 AQWA 实跑水动力输出（2026-12-14 12:16 产出，2,899,252 B，SHA-256 `4b25e2d7…`）**：`40/40` 频点（`0.05–2.00 rad/s`）`B33_tot > 0`、`A` 不对称 `≤0.36%`、`B(ω≥0.20)` 不对称 `≤1.64%`、8 体静水 `K33/K44/K55` 全闭合、`V4/V5` 插值误差上界 `≤0.049%`；通过 BEMIO 归一化共用至 `v3.1` 淡水主基准与海水对照 |
| `Float8/bemio_megafloat_8body.m` | **Float8 Stage 2 BEMIO 转换与校验脚本（2026-12-14 新增，8,422 B，SHA-256 `e38eb5f9…`）**：读取 `.AH1` + `.LIS` 全 `40` 频点并计算辐射/激励 IRF，写出 `megafloat_8body.h5` 后直接回读校验排水体积 `9,000 m³`、淡水 `K33 = 2.2065×10⁷ N/m`、`48×48` `A_∞` 对称度与 IRF 尾端收敛比 |
| `Float8/bemio_megafloat_8body_log.txt` | **Float8 Stage 2 BEMIO 实跑日志（2026-12-15 11:12 产出，1,532 B，SHA-256 `f7f96177…`）**：MATLAB R2025a Update 1 运行实录（`readAQWA` 16.6s / `radIRF` 24.3s / `excIRF` 3.6s / `writeH5` 16.3s），验证 `9,000.00 m³`、`K33_FW = 2.2065e7`、`A_∞` 对称误差 `1.553e-3` 与 IRF 尾端峰比 `0.513%` |
| `Float8/megafloat_8body.h5` | **Float8 WEC-Sim 水动力数据库（2026-12-15 产出，25,346,588 B，SHA-256 `4140fd7b…`）**：8 体 48 自由度全耦合 HDF5 文件（40 频点 `0.05–2.00 rad/s`、5 浪向、100 s IRF），按 `ρ=1025, g=9.81` 归一化存储，同时支持 `v3.1` 淡水（`1000, 9.80665`）与海水（`1025, 9.81`）仿真 |
| `Float8/megafloat_8body_hydro.mat` | **Float8 BEMIO `hydro` 结构体归档（2026-12-15 产出，17,611,689 B，SHA-256 `20a5fa8d…`）**：含 `readAQWA` + `radiationIRF` + `excitationIRF` 全部中间数据 |
| `Float8/build_SModel_megafloat8.m` | **Float8 Stage 3 Simulink 建模脚本（2026-12-15 新增，16,411 B，SHA-256 `81feb43c…`）**：生成 `SModel_megafloat8_gimbal.slx`（7×`Gimbal Joint` 供 A/B1/B2/A_SW 共用）与 `SModel_megafloat8_revolute.slx`（7×`Revolute Joint` 供 C 组等价核验），含水平弱软簧 `Constraint8` 与 `flexAngle1..7_out` |
| `Float8/wecSimInputFile_float8.m` | **Float8 参数化 WEC-Sim 输入文件（2026-12-15 定版更新，6,296 B，SHA-256 `76d571a3…`）**：由 `float8_case_cfg.mat` 切换 `FW/SW`、`A/B1/B2/C` 位置、`Ky1` 开关、`Revolute` 局部 Z 轴对齐、4 项 `initial position` 红线，并支持 `regularCIC`、仅锁定轴 `hingeKxz=1e11 / hingeCxz=5e7`（弯曲轴 `Ry` 严格零阻尼）与 `adjMassWeightFun/adjMassFactor` |
| `Float8/run_float8_matrix.m` | **Float8 Stage 3–4 批处理主控脚本（2026-12-15 定版更新，15,284 B，SHA-256 `3803ae88…`）**：执行 `.h5` vs `.AH1`（`calcWaveNumber`）与 `K33` 复核、`V0_Still` 门控并切换至 `regularCIC` + `adjMassWeightFun=5.0` 稳态求解（现行精简为 `V1_WL02_A / V2_WL04_A / V3_WL06_A` 核心复跑队列），末尾自动调用后处理 |
| `Float8/postprocess_float8.m` | **Float8 Stage 5 提取与出图脚本（2026-12-15 新增，14,351 B，SHA-256 `ed8053fb…`）**：整周期谐波拟合提取 8 体心与 9 站 `L/8` 垂向 RAO、7 铰双尺度弯矩（`MN·m/m` & `kgf·m/cm`）、本构与等效性检验并生成 PNG 图 |
| `Float8/diag_float8_v1_blowup.m` | **Float8 `V1_WL02_A` 发散诊断脚本（2026-12-15 新增，12,537 B，SHA-256 `91897b4e…`）**：初版单频排查脚本（因切至 `regularCIC` + `adjMassWeightFun=5.0` 直接跑通而未再使用） |
| `Float8/float8-verification-report.md` | **Float8 外部技术路线验证总结与对比报告（2026-12-20 `Ainf` 修正定稿，22,183 B，SHA-256 `ae462eea…`）**：完整记录 5/5 波长 `Ainf` 修正定版表、对 `FD_exact (AH1)` `0.0007–0.0026` RAO 闭环、与 Yago & Endo (1996) Fig. 12/14 叠图对比及 `A vs B1/B2` 位置偏置结论 |
| `Float8/overlay_fig12_yago1996.png` | **Float8 垂向位移 RAO 像素级叠图（2026-12-20 5/5 修正定版，342,876 B，SHA-256 `a9d59d57…`）**：同图叠加灰虚线（补丁前）、蓝虚线（`FD_exact`）与红实线（补丁后 WEC-Sim 5/5）至 `1996_341.pdf` Fig. 12 原文扫描图 |
| `Float8/overlay_fig14_yago1996.png` | **Float8 纵向弯矩幅值像素级叠图（2026-12-20 5/5 修正定版，366,548 B，SHA-256 `742e5cb4…`）**：同图叠加灰虚线（补丁前）、蓝虚线（`FD_exact`）与红实线（补丁后 WEC-Sim 5/5）至 `1996_341.pdf` Fig. 14 原文扫描图 |
| `Float8/output/float8_summary.txt` | **Float8 批处理汇总文本报告（2026-12-15 13:39 产出，2,529 B，SHA-256 `99a0d302…`）**：全部 15 个已完赛工况的 RAO 端/中值、最大弯矩、界面间隙 `ContMax`、本构误差及 `C vs A` / `SW vs FW` / `A vs B1/B2` 自检摘要 |
| `Float8/output/float8_summary.json` | **Float8 全精度汇总数据（2026-12-15 13:39 产出，29,115 B，SHA-256 `f59c34af…`）**：15 个已完赛工况的 8 体心/9 站 RAO、7 铰双尺度弯矩及连续性/本构检核 JSON |
| `Float8/output/float8_rao_stations.csv` | **Float8 9 站位垂向位移 RAO 数据表（2026-12-20 更新，6,168 B，SHA-256 `4e8b8bed…`）**：含 5/5 补丁后 `V1–V5` Group A（与 `FD_exact` 差 `0.0007–0.0026`）及 9 组补丁前辅助缓存参考 |
| `Float8/output/float8_bending_moments.csv` | **Float8 7 铰纵弯矩数据表（2026-12-20 更新，6,469 B，SHA-256 `2bef9eae…`）**：含 5/5 补丁后 `V1–V5` Group A（与 `FD_exact` 差 `0.0067–0.0133 kgf·m/cm`）及 9 组补丁前辅助缓存参考 |
| `Float8/output/fig1_rao_wavelengths.png` | **Float8 Group A 垂向位移 RAO 波长谱图（2026-12-15 13:54，97,870 B，SHA-256 `3edc6d2d…`）**：`λ∞/L = 0.2–1.0` 五个周期 9 站分布图 |
| `Float8/output/fig2_bending_moment_dual_axis.png` | **Float8 Group A 纵弯矩双纵轴分布图（2026-12-15 13:53，156,776 B，SHA-256 `2fb908ca…`）**：`λ∞/L = 0.2–1.0` 双尺度弯矩图 |
| `Float8/output/fig3_hinge_location_ab1b2.png` | **Float8 `V2_WL04` 铰链位置 `A/B1/B2` 对比图（2026-12-15 13:54，94,729 B，SHA-256 `1bdd0ec5…`）**：展示体心偏置下位移近同而弯矩偏移 `29%` 的机理证据 |
| `Float8/check_float8_cic_vs_reg.m` | **Float8 `regular` vs `regularCIC` 误差溯源核查脚本（2026-12-19 新增，13,800 B，SHA-256 `35426e1b…`）**：零重跑 AQWA，检验 `BEMIO` Ogilvie 截断误差，并在 `V2_WL04_A / V3_WL06_A` 上同表对照 `regular`（单频精确 `A/B`）、`regularCIC (100 s, 0.05 s)` 与 `FD_exact` 参考解，不覆盖原 `float8_results/` |
| `Float8/check_float8_cic_vs_reg_log.txt` | **Float8 Ogilvie 截断诊断日志（2026-12-19 22:41 产出，1,074 B，SHA-256 `21072ad0…`）**：实锤 `Ainf33_tot/ρ = 1.6729e5 m³`（重构误差 `-70.71%~-77.24%`）与 `A55` 正常（`-0.20%~-0.57%`） |
| `Float8/patch_float8_h5_ainf.m` | **Float8 `.h5` `Ainf` Ogilvie 修正脚本（2026-12-20 新增，11,988 B，SHA-256 `0318d161…`）**：自动备份原 `.h5`，仅以 `0.40–1.50 rad/s`（27 频点中位数 + 对称化）Ogilvie 恒等式更新 `/body1..8/hydro_coeffs/added_mass/inf_freq` 并校验正定性与回读 |
| `Float8/patch_float8_h5_ainf_log.txt` | **Float8 `Ainf` 修正实跑日志（2026-12-20 10:52 产出，3,256 B，SHA-256 `64b77e78…`）**：记录 `Ainf33/ρ: 1.6729e5 → 4.2233e5 m³`、`A33` 重构误差降至 `-0.30%~+1.46%`、回读误差 `0.000e+00` 与 `min eig > 0` |
| `Float8/run_float8_v4v5.m` | **Float8 补跑 `V4_WL08_A / V5_WL10_A` 精简脚本（2026-12-20 新增，6,640 B，SHA-256 `74f17f44…`）**：校验补丁版 `.h5` 后补跑 `T=12.40 / 13.86 s` 并自动刷新 `postprocess_float8` |
| `Float8/run_float8_v4v5_log.txt` | **Float8 `V4/V5` 补跑启动日志（2026-12-20 12:00，435 B，SHA-256 `91bf7ee3…`）**：记录 `H5 total Ainf33/rho = 4.2233e+05 m³` 校验通过（完整 CSV 已随批处理刷新归档） |
| `Float8/plot_wecsim_native_figs.m` | **Float8 MATLAB 原生时域响应出图脚本（2026-12-20 新增）**：直接从 `float8_results/V{1..5}_WL*_A.mat` 弹窗并保存 `body_response` / `joint_loads` / `steady_all_bodies_hinges` 原生时域曲线（无需重跑仿真） |
| `Float8/output/float8_native_figs/*.png` | **Float8 `V1–V5` 原生 MATLAB 时域响应图（2026-12-20，11 张 PNG，共 3.0 MB）**：涵盖 `V1_WL02_A .. V5_WL10_A` 全部垂荡/纵摇/弯矩/剪力时域曲线与 `V2_WL04_A` 全 8 体/7 铰末 4 周期稳态放大图（供组会原图展示；同名 `.fig` 约 16 MB 留本地未入仓） |

## 结构整理（2026-11-13，旧路径 → 新路径）

首次同步时的目录按「到达批次」组织（`docs/`、`stage1-verification/`、`stage2-segmentation/`、`stage3-plan/`、`stage3-multibody-check/` 混杂），现统一为「阶段编号 + 阶段内按计划/验证/原始输出分开」。文件内容除导航文档（README / PROGRESS / 本文件）与计划书文件头的路径指针外未作改动。

| 旧路径 | 新路径 |
|---|---|
| `docs/technical-route-v2.5.md` | `00-route/technical-route-v2.5.md` |
| `stage1-verification/floating-platform-verification-report-brief.md` | `01-single-body-validation/gate1a-verification-report-brief.md` |
| `stage2-segmentation/stage2-pontoon-splitting-plan-v2.md` | `02-two-body-segmentation/pontoon-splitting-plan-v2.md` |
| `stage2-segmentation/stage2-cross-ai-review-package.md` | `02-two-body-segmentation/cross-ai-review-package.md` |
| `stage2-segmentation/stage2-interface-nodes.csv` | `02-two-body-segmentation/interface-nodes.csv` |
| `stage3-plan/stage3-22body-segmentation-plan-v1.2.md` | `03-multibody-19body/plan-22body-superseded/segmentation-plan-v1.2.md` |
| `stage3-multibody-check/19BODY-synthesis-verification.md` | `03-multibody-19body/gate-a-verification/19body-synthesis-verification.md`（文件名同时改为小写） |
| `stage3-multibody-check/verify_19body.py` | `03-multibody-19body/gate-a-verification/verify_19body.py` |
| `stage3-multibody-check/synthesis_log.txt` | `03-multibody-19body/gate-a-verification/synthesis_log.txt` |
| `stage3-multibody-check/synthesis_results.json` | `03-multibody-19body/gate-a-verification/synthesis_results.json` |
| `stage3-multibody-check/FUTI_19BODY.MES` | `03-multibody-19body/gate-a-verification/output/FUTI_19BODY.MES` |

## 大文件：以 Release 附件存放（仓库文件树之外、本项目之内）

| 文件 | 大小 | 存放与校验 |
|---|---|---|
| `FUTI_19BODY.LIS` | 89,926,233 B | 超过 GitHub 网页上传的单文件 25 MB 上限，存于 Release `stage3-19body-aqwa-output` 的附件：https://github.com/Saber0606/bishe/releases/tag/stage3-19body-aqwa-output ；SHA-256 `3a7c566f8646eb204b323a38531e516339897756ebe8e6e2eed21c8f5b99d16b`，与本地原件一致（2026-11-13 核验） |
| `futi_19body.zip`（内含下两行文件） | 261,904,581 B | W6 BEMIO 产出的打包件（Saber 2026-11-15 上传并决定以压缩包形式存放，不拆单独附件；Release 说明中已注明内含文件），存于 Release `W6-output` 的附件：https://github.com/Saber0606/bishe/releases/tag/W6-output ；SHA-256 `f7c4d7800c807a66d6c027cbd737ff4f65b43faadc07c75523f6aae9440f39b9`，与 GitHub 记录的附件摘要一致（2026-11-15 核验） |
| └ `futi_19body.h5` | 155,612,740 B | 上行 ZIP 内文件：BEMIO 生成的 19 体水动力数据库（WEC-Sim 输入）；SHA-256 `5d2cf6520e53f5af9db701a2bbe785987228d2914cc74db2df186d1077c7c612`（解压后核验，大小与运行日志记录一致）；GATE-B 复核已通过（见 `03-multibody-19body/gate-b-verification/`） |
| └ `futi_19body_hydro.mat` | 131,962,908 B | 上行 ZIP 内文件：同一次运行的完整 MATLAB hydro 结构体；SHA-256 `39cedbfa87d1c0a0c998764e9609d60505a73b061e77c971e013ca24632280f1`（解压后核验） |
| `futi_16body.LIS` | 70,936,631 B | 16 体更正链实跑 LIS（2026-11-16）：超过 25 MB 上限，存于 Release `stage3-16body-aqwa-output`（**待上传**，上传后补链接）；SHA-256 `2b78ec2555c9e45929d224dda822cc1fbf63ae55e77ac31de5ce8b373b47b9e0`、MD5 `fb9bdf57ec16846400f742eed7df9645`（本地原件，2026-11-16 核验）；按 Saber 指示统一命名（回传原名 `FUTI_16BODY.LIS`，zip 传输） |
| `futi_16body.zip`（内含下两行文件） | 194,391,226 B | 更正 W6 BEMIO 产出的打包件（Saber 2026-11-16 上传），存于 Release `16-output` 的附件：https://github.com/Saber0606/bishe/releases/tag/16-output ；SHA-256 `6eeab5943af3822c7293e29d92d04ce064e1074ebfdfacf33a89c21d38b88497`，与 GitHub 记录的附件摘要一致（2026-11-16 助理下载实测核验）；该 Release 页面说明为空，校验依据以本节登记为准 |
| └ `futi_16body.h5` | 115,902,180 B | 上行 ZIP 内文件：BEMIO 生成的 16 体水动力数据库（WEC-Sim 输入）；SHA-256 `ceb2231f98df83b1d5a72280f3b8eb09154189be04864036af436d27bc859b7c`（解压后核验，大小与运行日志记录一致）；GATE-B 复核已通过（见 `03-multibody-16body/gate-b-verification/`） |
| └ `futi_16body_hydro.mat` | 98,007,095 B | 上行 ZIP 内文件：同一次运行的完整 MATLAB hydro 结构体；SHA-256 `fe2e7ecbbac7bed6694afe164fa57ad9b180bdbad124d96600afed08720c2ce4`（解压后核验） |

## 未单独入仓的副本

| 文件 | 说明 |
|---|---|
| 原始打包的另两份副本（与已入仓打包件共 3 份） | 三份 MD5 完全相同（`c5cb8e5a144d19cec202296e1077ed4f`），为字节级重复副本，不重复入仓；其内容已由入仓的 `futi-19body-run-bundle.zip` 及 `.LIS` / `.AH1` 单件完整代表 |
