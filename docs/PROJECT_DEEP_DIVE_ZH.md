# AnimalChess 项目逻辑、设计与实现详解

## 1. 项目目标与分层
这个仓库本质上是一个“共享规则引擎 + 多前端/多算法入口”的斗兽棋项目，分成三层：

1. `core/`：纯规则与搜索引擎（Rust）。
2. `bin/`：SDL2 图形界面（Rust，可执行程序）。
3. `pymodule/`：Python 绑定 + AlphaZero 风格训练脚本（PyO3 + PyTorch）。

这种拆分的核心价值是：规则只实现一次，GUI 和训练都复用同一份状态转移逻辑。

---

## 2. Core 引擎设计（`core/src`）

### 2.1 数据表示
`core/src/chess.rs` 定义了：
- `ChessKind`：8 种棋子 + `EMPTY`。
- `RoleType`：`RED / BLACK / EMPTY`。
- `ChessId { role, kind }`：棋盘格上的实体。

在 `core/src/board.rs` 中：
- `POS = u8`：高 4 位是行、低 4 位是列。
- `MOVE = u16`：高 8 位是起点 `POS`，低 8 位是终点 `POS`。
- 棋盘固定 `9x7`。

这种编码非常轻量，适合高频搜索与 Python 侧序列化。

### 2.2 Board 状态机
`Board` 的关键字段：
- `chesses`：棋盘格子。
- `role`：当前轮到谁。
- `red_chess_num/black_chess_num`：存活数，用于快速判终局。
- `zobrist_tbl + zobrist_key`：哈希。
- `dup_counter`：重复局面计数。
- `ctx`：走子栈，用于 `undo_move`。

核心方法：
- `load_fen`：从 FEN 构造棋局。
- `move_chess`：更新棋盘、哈希、吃子、轮次、重复计数。
- `undo_move`：回滚到上一步，保证搜索可逆。
- `check_win`：三类终局判定（进兽穴、吃光、重复局面判负）。

### 2.3 规则实现
走子生成采用分层策略：
- `generate_basic_steps`：上下左右 4 邻域基础移动。
- `generate_tl_steps`：狮虎跳河的特殊逻辑。
- `check_movable`：阵营、大小吃子、陷阱、鼠象关系等限制。
- `check_rat`：狮虎跳河时“老鼠挡路”判定。

### 2.4 面向训练的编码
- `encode_move/decode_move`：将动作映射到 `[0, 252)` 策略空间（4 * 9 * 7）。
- `encode_board`：输出 `(18, 9, 7)`，前 16 通道是双方棋子，后 2 通道是当前方与重复计数。

---

## 3. AI 搜索实现

### 3.1 Alpha-Beta（`player/alpha_beta.rs`）
实现了迭代加深 Negamax + Alpha-Beta 剪枝：
- `search_main` 逐层加深，受时间预算约束。
- `evaluate` 为“子力 + 位置分”静态评估。
- `history_table` 做历史启发式排序，提高剪枝效率。

优点：实现简洁、稳定、易调试。  
局限：无置换表、无静态搜索（quiescence）、评估函数较朴素。

### 3.2 MCTS（`player/mcts.rs`）
实现了经典四阶段：
1. Selection（UCT 选子）
2. Expansion（扩展未尝试动作）
3. Rollout（随机对弈到终局）
4. Backpropagation（回传胜率）

当前 GUI 默认用 AlphaBeta，MCTS 保留为可切换实现。

---

## 4. GUI 设计与事件循环（`bin/src`）

### 4.1 启动
`main.rs` 做三件事：
- 初始化 SDL；
- 创建窗口；
- 构造 `Game` 并进入 `run()` 主循环。

### 4.2 Game 对象职责
`gui.rs` 中 `Game` 同时管理：
- 渲染资源（棋盘与棋子贴图）；
- 规则对象 `Board`；
- AI 对手 `Box<dyn Player>`；
- 交互状态（选中棋子、可行步、上一步高亮等）。

资源通过 `include_bytes!` 编译进可执行文件，避免运行时路径依赖。

### 4.3 输入与渲染
主循环每帧执行：
1. 处理 SDL 事件（键盘、鼠标、退出）。
2. 应用操作（走子、悔棋、新局、菜单）。
3. 调用 `render()` 绘制。
4. 若轮到 AI，则搜索并落子。

当前已经支持：
- `N` 新局、`U` 悔棋、`M` 菜单、`Esc` 退出；
- 右键菜单；
- 胜负弹窗；
- 上一步起点/终点高亮（便于复盘）。

---

## 5. Python 绑定与训练链路（`pymodule`）

### 5.1 Rust -> Python 绑定
`pymodule/src/lib.rs` 将 `Board` 暴露给 Python：
- `generate_all_steps`, `move_chess`, `undo_move`, `check_win`, `encode_board` 等。
- `Role` 枚举以常量形式暴露。

### 5.2 训练流程
`training/pipeline.py` 串起两阶段：
1. `MCTS_self_play`（`mcts.py`）生成数据集；
2. `train`（`train.py`）训练策略-价值网络。

网络结构在 `alpha_zero_net.py`：
- `ConvBlock + 19xResBlock + Policy/Value 双头`。
- 输出策略维度 252，与 Rust 动作编码一一对应。

---

## 6. 测试与性能
- 单测：`core/src/tests.rs`（动作编码、FEN 往返、Zobrist 回滚一致性）。
- Rust 基准：`core/benches/core_benmark.rs`（走子生成与随机自博弈）。
- Python 基准：`pymodule/benches/core_benmark.py`。

---

## 7. 当前不足与可优化点

### 7.1 规则与状态一致性
1. `load_fen` 未显式重置部分统计字段（棋子计数、重复计数），多次加载同一 `Board` 可能残留状态。  
2. 重复局面计数机制与“当前局面计数”的关系较绕，建议补充明确单元测试覆盖三次重复边界。  
3. 规则常量（河、陷阱、兽穴）以位掩码硬编码，可读性一般。

### 7.2 搜索算法
1. AlphaBeta 缺少置换表（TT），重复子树计算较多。  
2. 评估函数主要是手工子力/位置分，缺乏“机动性、威胁、兽穴距离”等特征。  
3. MCTS rollout 为纯随机，方差大、收敛慢。  
4. `Rc<RefCell<Board>>` 在高频搜索路径有借用开销，可考虑值语义 + 显式可逆操作。

### 7.3 GUI/交互
1. 当前菜单基于系统 messagebox，体验受平台焦点行为影响。  
2. 仍缺少“历史步列表 / 回放 / 人机难度档位 / 棋盘翻转”等功能。  
3. 渲染与逻辑循环耦合较紧，可抽出 `GameState` + `Renderer` 降低复杂度。

### 7.4 训练工程化
1. 训练脚本缺少“新旧模型对弈评估门槛”（gating），可能退化。  
2. 数据集一次性全量读入内存，规模上去后会吃紧。  
3. 部分代码仍有旧 API 用法（例如 `np.float`），兼容性风险较高。  
4. 缺少统一配置与实验追踪（yaml/argparse + tensorboard/wandb）。

### 7.5 工程基础设施
1. 缺 CI（fmt/clippy/test）。  
2. 缺统一编码规范与提交前检查。  
3. 缺更完整文档（架构图、规则边界、训练说明、平台依赖说明）。

---

## 8. 建议的优化路线（按收益优先）

### P0（优先做）
1. 修复 `load_fen` 状态重置问题并补测试。  
2. 给重复局面判定补“确定性回归测试”集合。  
3. 增加 CI：`cargo fmt --check`、`cargo clippy`、`cargo test`。  

### P1（性能与棋力）
1. AlphaBeta 加置换表（Zobrist 键直接复用）。  
2. 引入 killer move / aspiration window / quiescence search。  
3. 强化评估函数并引入可配置权重。  

### P2（体验与训练）
1. 菜单改为游戏内非阻塞 UI 覆盖层。  
2. 训练流程加入“对弈评估门槛 + 最优模型保留”。  
3. 数据流水线改为分片流式加载，支持大规模自博弈数据。

---

## 9. 总结
该项目的核心优点是“规则内核复用”做得很干净：Rust 规则引擎同时服务 GUI 与 Python 训练，动作和状态编码在两侧保持一致。  
下一步的关键不是“重写”，而是围绕三条主线持续增强：

1. 规则正确性与可测试性。  
2. 搜索性能与棋力上限。  
3. GUI/训练链路的工程化与可维护性。


---

## 10. 新贡献者速览（1-2 页版本）

### 10.1 你先要理解的最小模型
1. `core::Board` 是唯一“真相源”，GUI 和 Python 都只是它的调用方。
2. 落子必须通过 `move_chess`，搜索必须配套 `undo_move`，否则状态会漂移。
3. 动作编码统一是 `[0, 252)`；Python 训练头维度与 Rust 动作空间一一对应。
4. GUI 只负责输入/渲染，不应重写规则。

### 10.2 新人首日建议
1. 先跑：`cargo test -p animal_chess_core`，确认规则层通过。
2. 再跑：`run_windows.cmd build -p animal_chess`，确认 GUI 可编译。
3. 用 `core/src/tests.rs` 读懂三类核心不变量：
   - 动作编码可逆
   - FEN 往返一致
   - Zobrist 回滚一致

### 10.3 改代码时的边界
1. 改规则优先在 `core/`，不要先改 `bin/` 去“补救行为”。
2. 凡是影响走子/终局/回滚的改动，必须补测试。
3. 若引入新特性（如新评估项），要保证 Python 侧接口语义不变，或同步升级。

### 10.4 常见坑
1. 直接操作 `chesses` 而不更新 `zobrist_key/dup_counter/ctx`。
2. `undo_move` 只回滚一步，但上层逻辑假设回滚两步（人机对局）。
3. 在 GUI 帧循环里做重计算，导致输入卡顿。
4. 在训练脚本中一次性加载超大数据，内存占用失控。

---

## 11. 重构任务拆解清单（按阶段）

### 阶段 A：规则正确性加固（1-2 周）
1. 修复 `load_fen` 重置问题：显式重置棋子计数、重复计数、`in_den`、`ctx`。
2. 补测试集：
   - 多次 `load_fen` 后状态一致性
   - 三次重复边界判负
   - 狮虎跳河 + 鼠挡路边界
3. 产出：规则回归测试基线，可防后续搜索优化引入回归。

### 阶段 B：搜索性能与棋力（2-4 周）
1. AlphaBeta 引入置换表（TT，键用 `zobrist_key`）。
2. 增加 move ordering 策略：killer/history 综合排序。
3. 加入 quiescence search，降低 horizon effect。
4. 产出：
   - 节点数下降
   - 同时限下搜索深度提升
   - 对弈胜率有可量化提升

### 阶段 C：GUI 架构整理（1-2 周）
1. 将系统 messagebox 改为游戏内非阻塞 Overlay UI。
2. 拆分 `Game`：
   - `GameState`（状态）
   - `GameController`（输入与规则推进）
   - `Renderer`（仅渲染）
3. 增加历史步列表与回放模式。
4. 产出：更稳定的输入行为和可维护的界面代码。

### 阶段 D：训练管线工程化（2-4 周）
1. 加入模型 gating（新模型必须超过旧模型阈值才替换）。
2. 数据流改造为分片流式读取，避免全量进内存。
3. 清理旧 API（`np.float` 等）并固定依赖版本。
4. 产出：可持续迭代的自博弈训练闭环。

### 阶段 E：工程基础设施（并行推进）
1. 建立 CI：`fmt/clippy/test` + Python lint/test。
2. 补充贡献规范：分支命名、提交规范、PR 模板、回归清单。
3. 建立性能基线报表：每次改动自动对比节点数/耗时。

### 验收指标建议
1. 正确性：核心规则测试全绿且覆盖率持续上升。
2. 性能：固定时限下平均深度和胜率提升。
3. 稳定性：GUI 无阻塞输入问题，训练脚本可连续多轮运行。
4. 维护性：新功能 PR 不需要修改超过 2-3 个核心模块。

---

## 12. 关键类与关键函数（带源码定位）

本节把项目里最重要的类型和函数逐一拆开，按“它做什么、输入输出、状态副作用、易错点”说明。

### 12.1 `core/src/chess.rs`

| 类型/函数 | 位置 | 作用 | 关键点 |
|---|---|---|---|
| `enum ChessKind` | `core/src/chess.rs` | 定义 8 种棋子 + 空格 | `get_idx()` 映射到 `[0..7]`，用于数组索引 |
| `enum RoleType` | `core/src/chess.rs` | 红方/黑方/空 | `iter()` 只返回红黑两方 |
| `struct ChessId` | `core/src/chess.rs` | 棋盘格实体：`role + kind` | `get_chess_idx()` 映射到 `[0..15]`（红 0..7，黑 8..15） |
| `EMPTY_CHESS` | `core/src/chess.rs` | 空格常量 | 规则判断的哨兵值 |

### 12.2 `core/src/board.rs`：状态与规则核心

#### `struct Board`（项目最核心类型）
主要字段：
- `chesses: [[ChessId; 7]; 9]`：棋盘状态。
- `role: RoleType`：当前行动方。
- `red_chess_num / black_chess_num`：剩余棋子数（终局快速判断）。
- `zobrist_tbl / zobrist_key`：局面哈希（搜索复用）。
- `dup_counter`：重复局面计数。
- `ctx: Vec<Context>`：走子历史栈（支持回滚）。

#### 关键函数速查

| 函数 | 位置 | 输入 -> 输出 | 主要副作用 |
|---|---|---|---|
| `Board::new()` | `core/src/board.rs` | 无 -> 初始局面 | 初始化棋盘、哈希表与计数器 |
| `load_fen(&mut self, fen)` | `core/src/board.rs` | FEN -> 无 | 重建棋盘与当前方，重算哈希 |
| `move_chess(&mut self, mv)` | `core/src/board.rs` | `MOVE` -> 无 | 改棋盘、更新哈希、切换行棋方、压栈 |
| `undo_move(&mut self)` | `core/src/board.rs` | 无 -> 无 | 从 `ctx` 回滚一步，并恢复哈希/计数 |
| `check_win(&self)` | `core/src/board.rs` | 无 -> `RoleType` | 判断进兽穴、吃光、重复局面 |
| `generate_all_steps(&self)` | `core/src/board.rs` | 无 -> `Vec<MOVE>` | 遍历当前方所有棋子并聚合合法步 |
| `generate_steps(&self, pos)` | `core/src/board.rs` | `POS` -> `Vec<MOVE>` | 分发到普通步、鼠步、狮虎跳河 |
| `encode_move/decode_move` | `core/src/board.rs` | `MOVE <-> u8` | 与训练策略头 `(4*9*7)` 对齐 |
| `encode_board(&self)` | `core/src/board.rs` | 无 -> `Vec<Vec<Vec<u8>>>` | 输出 18 通道特征张量 |

#### `move_chess` 逻辑分解（最重要）
简化流程：
1. 解码 `mv` 得到 `(src, dst)`。
2. 读取目标格是否有被吃子 `eated`。
3. 用 XOR 更新 `zobrist_key`（先去掉被吃子，再移动源子哈希）。
4. 更新 `chesses[src/dst]`。
5. 更新 `in_den`（是否进对方兽穴）与棋子计数。
6. `switch_player()`。
7. 把旧上下文压入 `ctx`，并更新重复计数 `dup_counter`。

这套顺序保证了：搜索时 `move_chess + undo_move` 可以恢复到一致状态。

#### `undo_move` 逻辑分解
1. 从 `ctx` 弹出最后一步。
2. 还原 `src/dst` 棋子。
3. 还原 `zobrist_key` 与 `dup_counter`。
4. 还原棋子计数与行动方。

#### 合法步生成关键点
- `check_movable` 处理“己方兽穴不可进、同阵营不可吃、鼠象特判、陷阱降级吃子”。
- `generate_tl_steps` 处理狮虎跳河。
- `check_rat` 处理“跳河路径有鼠则不能跳”。

### 12.3 `core/src/player/alpha_beta.rs`

#### `struct AlphaBeta`
字段：
- `board: Rc<RefCell<Board>>`：共享棋盘。
- `history_table`：历史启发式表，改善走子排序。
- `compture_mv`：根节点当前最佳步。

#### 关键函数

| 函数 | 作用 | 说明 |
|---|---|---|
| `search_main()` | 入口 | 迭代加深，受时间预算约束，逐层调用 `alpha_beta` |
| `alpha_beta(cur_depth, depth, alpha, beta)` | 递归搜索 | Negamax 形式 + alpha/beta 剪枝 |
| `evaluate()` | 静态评估 | 子力分 + 位置分；视角随当前 `role` 翻转 |
| `generate_all_steps()` | 走子排序 | 使用 `history_table` 对候选步排序 |
| `store_best_move()` | 经验累积 | 将“导致截断/最优”的步加权到 history 表 |

#### 搜索主干伪代码
```rust
for depth in 1..=MAX_DEPTH {
    if timeout { break; }
    score = alpha_beta(0, depth, -INF, INF);
    if score is win/loss bound { break; }
}
return best_move_or_random();
```

### 12.4 `core/src/player/mcts.rs`

#### `struct Node`
字段核心：
- `wins / visited`：统计量。
- `action`：当前节点合法动作集。
- `untried_moves`：尚未扩展动作索引。
- `children`：子节点数组（与 `action` 对齐）。

#### MCTS 四阶段函数映射
- Selection：`uct_select_child()`
- Expansion：`untried_moves.pop()` + `Node::new(...)`
- Rollout：随机走子到终局（`generate_all_steps().choose(...)`）
- Backprop：`update(result)` 逐层回传

#### 现实问题
- `rollout` 纯随机，方差大。
- 没有并行树搜索与虚损（virtual loss）。
- `wins` 设计为近似奖励，不是严格胜率估计。

### 12.5 `bin/src/gui.rs`：前端控制器

#### `struct Game` 关键字段
- 渲染资源：`chesses_textures / board_texture / selected_frame`。
- 控制状态：`selected_chess / movable_pos / computer_turn`。
- 可用性增强：`last_move`（上一步高亮）、菜单状态、胜负提示状态。

#### 关键函数

| 函数 | 作用 |
|---|---|
| `Game::new(...)` | 初始化窗口画布、贴图、棋局、AI |
| `run()` | 主循环：事件 -> 状态推进 -> 渲染 -> AI 行棋 |
| `process_click(pos)` | 处理选子和走子提交 |
| `render()` | 绘制棋盘、棋子、上一步高亮、选中态 |
| `reset_game()` | 新局重置 |
| `apply_undo()` | 悔棋（人机场景回滚两步） |
| `show_game_menu()` | 菜单交互入口 |

#### `run()` 循环结构
1. 读取事件：键盘/鼠标/退出。
2. 应用控制动作：新局、悔棋、菜单选择。
3. 判断终局：未终局则人类输入 + AI 落子；终局弹窗并处理下一步。
4. 固定帧率休眠（`60 FPS`）。

### 12.6 `pymodule/src/lib.rs`：Rust-Python 边界

#### 暴露给 Python 的核心 API
- `Board.new(fen=None)`
- `generate_all_steps()`：返回编码动作列表 `u8`。
- `move_chess(u8)` / `undo_move()`
- `encode_board()`：输出 `(18, 9, 7)` 特征。
- `check_win()`：映射到 `Role.RED/BLACK/None`。

关键价值：训练端完全复用 Rust 规则，不在 Python 重写规则。

### 12.7 `pymodule/training`：训练代码要点

| 文件 | 关键类/函数 | 作用 |
|---|---|---|
| `alpha_zero_net.py` | `ChessNet`, `AlphaLoss` | 策略-价值网络与损失 |
| `mcts.py` | `Node`, `UCT_search`, `MCTS_self_play` | 自博弈数据生成 |
| `train.py` | `train()` | 读取数据训练并保存权重 |
| `pipeline.py` | 主循环 | 自博弈与训练迭代 |

---

## 13. 关键代码片段精讲

### 13.1 规则状态可逆性的核心（`move_chess/undo_move`）
判断一个规则引擎是否适合搜索，核心标准是“状态可逆且无漂移”。本项目通过 `ctx + zobrist + dup_counter` 做到这一点：
- 每次 `move_chess` 记录“被吃子、旧哈希、动作”。
- 每次 `undo_move` 从记录中恢复，不做猜测。

这保证了 AlphaBeta/MCTS 在递归过程中能安全地前进和回退。

### 13.2 AlphaBeta 为什么可工作
`alpha_beta()` 用 Negamax 写法：
- 当前方总是假设“最大化自己收益”。
- 进入子节点后取负号：`score = -child_score`。
- 剪枝条件：`score >= beta`。

这种写法减少了“红方/黑方两套分支”的代码重复。

### 13.3 GUI 为什么不会阻塞搜索状态
GUI 并不维护“第二份棋盘”：
- 所有落子都落在同一个 `Board` 上。
- AI 通过 `Player` trait 读取同一状态。
- 渲染只读 `Board`，不做规则修改。

这是一种典型的“单状态源 + 多观察者”结构。

### 13.4 Python 训练为什么能和 Rust 对齐
动作空间的关键在于：
- Rust：`encode_move` 定义了动作编号语义。
- Python：策略头输出 `4*9*7 = 252`，直接匹配编号。

因此训练输出可以直接喂回 Rust 规则动作，不需要额外映射层。

---

## 14. 代码级优化建议（函数级）

### 14.1 `Board::load_fen`
建议：
1. 显式重置 `red_chess_num/black_chess_num/dup_counter/in_den`。
2. 增加 `load_fen` 后立即断言字段一致性的测试。

### 14.2 `Board::check_win`
建议：
1. 把重复局面判负规则抽成单独函数，并加注释说明“以谁为输方”。  
2. 补边界测试：刚好第 2 次重复、第 3 次重复、`undo` 后回退行为。

### 14.3 `AlphaBeta::evaluate`
建议：
1. 将位置分表外置为可调参数（便于调参和 A/B 测试）。
2. 增加 mobility、threat、den_distance 特征。

### 14.4 `AlphaBeta::search_main`
建议：
1. timeout 从硬编码常量改为配置项。  
2. 输出搜索统计（节点数、nps、剪枝率），便于调优。

### 14.5 `MCTSPlayer::mcts_run`
建议：
1. rollout 用轻量启发式替代纯随机。  
2. 加温度参数与策略先验（可接神经网络先验）。  
3. 拆分状态复制策略，减少 `Rc<RefCell<...>>` 借用开销。

### 14.6 `Game::run`
建议：
1. 把“输入收集”和“状态推进”拆成两个函数，提高可测性。  
2. 用统一 `Command` 枚举表达操作，减少分支散落。

---

## 15. 建议新增的测试清单（按函数）

1. `Board::load_fen`：
   - 同一 `Board` 连续 `load_fen` 两次，计数和哈希一致。
2. `Board::move_chess/undo_move`：
   - 随机 100 步后完整回滚，棋盘/FEN/哈希一致。
3. `Board::generate_tl_steps`：
   - 狮虎跳河路径有鼠/无鼠两种场景。
4. `Board::check_win`：
   - 进兽穴胜利、吃光胜利、重复局面判负。
5. `encode_move/decode_move`：
   - 对所有合法步双向一致（当前已有，可扩展边界局面）。
6. GUI 行为：
   - 新局、悔棋、右键菜单、终局再开局流程回归测试（可用集成测试脚本）。
