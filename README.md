# AC8RealTimeRank

《皇牌空战 8》（ACE COMBAT 8）UE4SS Lua Mod：在游戏左上角 `SCORE` 下方实时显示当前评级、距离 S Rank 的百分比与差值、时间奖励倒计时窗口，以及特殊关卡条件与歼灭战配额。

![HUD 预览](./assets/preview.jpg)

## 功能特性

在游戏左上角原生 `SCORE` 下方采用与原版 `TIME :` / `SCORE :` 对齐的战术分行 HUD 排版，重要指标独立成行并用高饱和线性色彩与深色细描边突出显示：

1. **评级与 S 线百分比（独立行）**：`RANK  : B  74.5%`（按 `S / A / B / C / D / E` 动态着色：金 / 亮青 / 翠绿 / 亮黄 / 橙 / 红）。
2. **S Rank 差值 / 达标状态（独立行）**：
   - 未达标（醒目橙色）：`NEED  : 6,750  (19,750 / 26,500)`
   - 已达 S（金色）：`S-RANK: REACHED  (+3,400)`
3. **时间奖励与剩余倒计时（独立行）**：
   - 满分窗口内（青色，剩余 `<= 60s` 转琥珀色）：`FULL  : 13:19 LEFT  (+8,000)`
   - 衰减阶段（琥珀色，归零前 `<= 60s` 转红色）：`DECAY : 03:45 TO 0  (+4,250)`
   - 已归零（红色）：`BONUS : EXPIRED  (+0)`
4. **TGT 剩余 / 总数指示器（独立行，当前阶段存在 TGT 时自动显示，无 TGT 时自动隐藏）**：
   - 常规显示：`TGT   : 4 / 12  [P1/2]`（含本阶段后续波次未出场统计 `(+N WAIT)` 与阶段进度 `[P1/2]` / `[P2/2 FINAL]` / `[FINAL]`）
   - 若仅剩最后一个场内 TGT、本阶段无待出场波次（`+N WAIT` 为 0）且当前为最终战斗阶段、尚未达到 S 线时，自动转为红色高亮提示，防止误杀最后一个 TGT 直接结算；其余剩 1 个 TGT 或剩余 `<= 3` 时为琥珀色提醒
   - 全部击破（绿色）：`TGT   : 0 / 12  (ALL CLEAR)`
5. **检查点读档惩罚（独立行，仅读档过检查点时显示，红色警示）**：`RETRY : CP x1  (-10%)`
6. **特殊关卡与配额（独立行，按关卡条件显示）**：
   - 歼灭战关卡（`MS08 / MS22 / MS24 / MS25_2 / MS26 / MS27 / MS28`）：`QUOTA : [ACE] P1 36,000 (S 57,600) / P2 22,500 (S 37,500)`
   - 速通/护卫/特殊关卡：`SPEC  : TIME-HEAVY (TB 10K <=04:00)` 等

## 安装位置

将本目录中的文件复制到游戏 UE4SS Mods 目录：

```text
<游戏目录>\Game\Binaries\Win64\ue4ss\Mods\AC8RealTimeRank\
├── enabled.txt
├── config.lua
├── README.md
└── Scripts\
    ├── main.lua
    └── mission_data.lua
```

确保目录中存在 `enabled.txt` 文件即可在启动游戏时自动加载。

## 配置说明（`config.lua`）

| 选项 | 默认值 | 说明 |
| :--- | :---: | :--- |
| `UpdateIntervalMs` | `200` | HUD 刷新间隔（毫秒） |
| `IncludeTimeBonus` | `true` | `true` 按游戏实际结算公式 `round((Score + TimeBonus) * CPMult)` 计算 Rank 与 S%；`false` 仅用原始破坏分除以 S 线 |
| `ShowDetailLine` | `true` | 是否显示 S Rank 差值、时间奖励倒计时与检查点惩罚行 |
| `ShowTgtLine` | `true` | 是否显示当前阶段的 `TGT : 剩余 / 总数` 指示器（当前阶段无 TGT 时自动隐藏） |
| `ShowSpecialLine` | `true` | 是否显示特殊关卡条件 / 难度配额行 |
| `ShowRawScorePercent` | `false` | 开启后在 `IncludeTimeBonus = true` 时额外附带原始破坏分占比 `RAW XX.X%` |
| `FontSizeScale` | `1.0` | 相对于原版 `ScoreText` 字号的缩放比例 |
| `OverrideFontSize` | `0` | 大于 `0` 时强制使用指定字号 |
| `TextOutlineSize` | `1` | 深色细描边宽度（像素），提高亮背景可读性；设为 `0` 关闭 |
| `TopMargin` | `14.0` | 与上方原生 `SCORE` / `TARGET` 的垂直间距 |
| `LineSpacing` | `4.0` | 各行信息之间的垂直行距 |
| `UseDynamicRankColors` | `true` | 是否按当前 Rank 动态变色 |
| `DebugLog` | `false` | 是否输出调试日志到 `UE4SS.log` |

## 详细 S Rank 与 ACE 难度条件

完整全 31 关阈值表与机制解析请参阅：[S_RANK_GUIDE.md](./S_RANK_GUIDE.md)
