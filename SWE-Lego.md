# SWE-Lego 面试题与参考回答

> 基于当前仓库 README、训练/推理/评测脚本整理，适合项目介绍、技术复盘和面试演练。

---

## 1. 请你先整体介绍一下这个项目。

**参考回答：**

SWE-Lego 是一个面向软件工程问题修复（Software Issue Resolving）的 LLM 训练与评测项目，核心目标是通过更高质量的监督微调（SFT）方法，提升模型在真实仓库 issue 修复场景中的表现。

这个项目主要有三个核心组成部分：

1. **SWE-Lego 数据集**：包含约 32k 高质量任务实例和 18k 验证过的轨迹数据，融合了真实数据和合成数据。
2. **改进的 SFT 训练方法**：包括 error masking 和基于 difficulty 的 curriculum learning，提升 agent action quality。
3. **Verifier 机制**：在 test-time scaling 场景下，对多条 rollout 进行打分与筛选，从而提高最终解题成功率。

从结果上看，项目基于 Qwen3-8B 和 Qwen3-32B 只做 SFT，就能在 SWE-Bench-Verified 上取得比较强的效果。其中 32B 模型达到 **52.6% Pass@1**，配合 verifier 后达到 **58.8% TTS@16**。这说明即使不依赖复杂 RL，单靠高质量数据和训练 recipe，也能显著提升软件工程 agent 的能力。

可参考：`README.md:28-39`

---

## 2. 你为什么做这个项目？业务背景是什么？

**参考回答：**

这个项目的业务背景是：大模型在通用代码生成上已经很强了，但在**真实软件仓库中的 issue resolving** 上，依然存在稳定性不够、长链路决策能力不足、补丁有效率不高的问题。

传统做法往往更关注模型本身规模，或者依赖强化学习、搜索等复杂推理框架，但这类方法训练成本高、工程复现门槛也高。SWE-Lego 的出发点是验证一个问题：

**如果把数据质量、训练过程设计、以及 test-time 的 rerank 做扎实，仅靠 supervised fine-tuning，能不能把软件工程 agent 的上限继续往上推？**

所以这个项目的价值不只是“训了一个模型”，而是在回答一个更关键的问题：

- 软件工程 agent 的性能瓶颈，到底有多少来自模型能力，多少来自数据与训练 recipe？
- 能否用相对可复现、成本更低的方式，逼近甚至达到 SOTA 级别效果？

这个问题对工业界很重要，因为企业真正需要的是**可训练、可复现、可部署、可扩展**的 agent 能力，而不是只在论文里成立的方案。

---

## 3. 你在这个项目中负责什么？做了哪些工作？

**参考回答：**

如果从完整链路来讲，我主要负责的是把这个项目做成一个可复现、可训练、可评测、可扩展的工程体系，工作大致分为四部分：

1. **训练与评测链路搭建**
  - 基于 OpenHands 跑 agent inference；
  - 基于 SWE-bench 跑标准化评测；
  - 基于 LLaMA-Factory 跑 SFT 和 verifier 训练。
2. **数据与训练流程整理**
  - 把真实数据、合成数据、trajectory 数据组织成可直接训练的格式；
  - 梳理从 Hugging Face 下载数据到本地训练的流程；
  - 支撑 policy model 和 verifier model 两条训练线。
3. **复现脚本与工程化封装**
  - 提供 8B/32B 的训练、推理、评测脚本；
  - 提供 verifier 的数据转换、训练、推理脚本；
  - 保证别人拿到仓库后可以按 README 完成完整复现。
4. **结果验证与方法论总结**
  - 对比普通 SFT 与 verifier-enhanced TTS 的效果差异；
  - 验证不同模型规模、不同推理策略下的收益；
  - 总结出“高质量数据 + refined SFT + verifier”这套方法论。

如果面试官继续追问，你可以进一步展开：我既做了研究向的部分，也做了很强的工程落地，把论文方法变成了完整 pipeline。

---

## 4. 这个项目的核心亮点是什么？

**参考回答：**

我认为这个项目最核心的亮点有三个：

### 亮点一：只用 SFT 就把软件工程 agent 做到很强

很多人会默认认为 software agent 要靠 RL 或复杂搜索才能做强，但这个项目证明了：**高质量 SFT 也能非常有竞争力**。

### 亮点二：数据设计不是简单堆量，而是“真实 + 合成 + 轨迹”协同

项目不是单纯把 instruction data 堆大，而是构建了更贴近 agent 行为的数据：

- 真实任务实例；
- 合成任务补充覆盖；
- 验证过的 trajectory 数据帮助模型学习中间决策过程。

### 亮点三：Verifier 把 test-time scaling 真正落地

很多 agent 只能生成一条结果，但实际中多 rollout + rerank 更符合工程应用。这个项目把 verifier 单独训练出来，专门对 rollout 结果做筛选，从而把 TTS 效果做上去。

---

## 5. 为什么要做数据集、SFT recipe、Verifier 这三个模块？怎么想到的？

**参考回答：**

这是从软件工程 agent 的完整误差链路倒推出来的。

如果一个 agent 最终没有解决问题，一般有三类原因：

1. **不会做**：训练数据不足、任务覆盖不足、模型没学会。
2. **会做但过程不稳**：中间 action 决策不稳、上下文利用不好、容易走偏。
3. **生成了多个候选但不会选**：其实某个 rollout 已经对了，但系统缺乏可靠的 selection 机制。

所以我会把问题拆成三层：

- **数据集**解决“会不会做”；
- **refined SFT**解决“做得稳不稳”；
- **Verifier**解决“多个候选里怎么选最优”。

这三个模块分别对应训练前、训练中、推理后的关键瓶颈，组合起来就形成了一个闭环。

---

## 6. 为什么选择 Qwen3-8B 和 Qwen3-32B 作为基座模型？

**参考回答：**

选择 Qwen3-8B 和 Qwen3-32B，主要是从**能力、成本、可复现性、工程适配性**几个维度综合考虑的。

1. **能力足够强**：Qwen 系列在代码、工具调用、长上下文和通用推理上表现都比较稳定，适合作为 software agent 基座。
2. **覆盖不同成本档位**：8B 适合验证方法、控制训练和推理成本；32B 更适合冲效果上限。
3. **社区与生态成熟**：配套推理、训练、量化、部署工具丰富，更容易快速搭建完整 pipeline。
4. **便于做方法验证**：选两个规模差异明显的模型，可以验证方法到底是“只对大模型有效”，还是“本身具有规模泛化性”。

这也是为什么 README 里会同时提供 8B 和 32B 的训练、推理、评测脚本。可参考：`README.md:33-37`、`README.md:94-196`

---

## 7. 为什么不用 RL，而是主打 SFT？

**参考回答：**

不是说 RL 没价值，而是这个项目想回答一个更基础但很重要的问题：**在 software engineering 场景里，SFT 的上限到底有多高？**

RL 的问题在于：

- 训练和调参成本高；
- reward 设计复杂；
- 工程复现难；
- 容易把收益混杂在 sampling / search / rerank 里，不容易拆清楚。

SFT 的优势在于：

- 训练更稳定；
- 复现门槛低；
- 数据驱动，方便快速迭代；
- 更适合工业界先落地、再逐步增强。

SWE-Lego 的结果说明，高质量数据和 refined training recipe 本身就能带来很强收益。因此在工业落地上，我会优先把 SFT 路线做深，再决定是否叠加 RL。

---

## 8. 你们说的 refined SFT 具体做了什么？

**参考回答：**

从 README 信息看，refined SFT 的两个关键点是：

1. **Error masking**
2. **Difficulty-based curriculum**

我的理解是：

### Error masking

在 agent 轨迹里，并不是每一步都值得学习。有些动作本身是错误探索、噪声行为或者无效路径。如果把这些 token 完整纳入监督，模型会学到不稳定甚至错误的行为模式。

所以 error masking 的核心思想是：

- 对轨迹中低价值或错误部分降低训练权重，甚至直接 mask；
- 让模型重点学习那些真正推动问题解决的关键 action 和 reasoning pattern。

### Difficulty-based curriculum

软件工程任务难度差异很大。如果一开始就把最复杂问题混在一起训练，模型优化不稳定。

因此 curriculum 的思路是：

- 先让模型学相对容易、结构更清晰的任务；
- 再逐步引入更复杂、更长链路的问题；
- 让模型从基础修复能力逐渐过渡到复杂仓库级修复能力。

这套设计的本质，是把传统 SFT 从“平铺直叙地喂数据”，升级成“更关注样本价值和训练节奏”的训练方案。

---

## 9. Verifier 是做什么的？为什么需要它？

**参考回答：**

Verifier 本质上是一个**候选解打分器 / 裁判模型**

在软件工程 agent 推理时，我们通常不会只采一条 rollout，因为单条结果偶然性很强。更合理的做法是采样多条 trajectory，每条 trajectory 最终会产出一个 patch。问题在于：

**多个候选 patch 里，哪个更可能真正修好问题？**

Verifier 就是为了解决这个问题。项目里 verifier 的输入构造是：

- `trajectory + patch` 作为输入；
- 训练时再加上 `judgement` 作为监督标签；
- 推理时由 verifier 预测得分，用于 rerank。

README 里明确提到：生成式 verifier selection 比回归式替代方案效果更好。也就是说，这里不是简单打一个标量分，而是让模型以更贴近生成理解的方式判断 patch 质量。可参考：`README.md:148-196`

---

## 10. Verifier 的训练和推理流程是怎样的？

**参考回答：**

Verifier 的完整流程可以分成三步：

### 第一步：准备数据

原始 rollout 里每个样本会包含多个 run，例如 run_1、run_2，每个 run 里会有：

- `funccalloff_messages`
- `patch`
- `resolved`

然后通过转换脚本把它整理成 verifier 可消费的输入格式。对应脚本是：

- `LLaMA-Factory-0.9.4.dev0/tts/convert_trajectories_to_verifier.py`

### 第二步：训练 verifier

项目已经提供了两个训练配置：

- `swe_lego_verifier_qwen3_8b.yaml`
- `swe_lego_verifier_qwen3_30b_a3b.yaml`

以及对应训练脚本：

- `scripts/swe_lego_verifier_qwen3_8b/sft.sh`
- `scripts/swe_lego_verifier_qwen3_30b_a3b/sft.sh`

### 第三步：推理 rerank

推理时调用：

- `scripts/swe_lego_verifier_qwen3_8b/infer.sh`
- `scripts/swe_lego_verifier_qwen3_30b_a3b/infer.sh`

最终输出每个 instance 下各条 run 的 `predicted_score`，然后按分数排序，选择最优 rollout。

这个流程特别适合 test-time scaling，因为 rollout 越多，越需要可靠的筛选器。

---

## 11. 这个项目的整体技术架构是什么？

**参考回答：**

这个项目本质上是把三个成熟系统拼成一条完整 pipeline：

1. **OpenHands**：负责 agent 推理与 rollout 生成。
2. **SWE-bench**：负责标准化评测与结果验证。
3. **LLaMA-Factory**：负责 policy model 与 verifier model 的训练。

所以整体链路是：

- 用数据训练 policy model；
- 在 OpenHands 中加载模型做 issue solving inference；
- 把输出转成 SWE-bench 格式做评测；
- 对多条 rollout 再接 verifier 做 rerank；
- 最终得到 Pass@1 / TTS@k 等指标。

这种架构的优点是模块解耦：

- 训练框架可以替换；
- agent 执行框架可以替换；
- benchmark 可以替换；
- verifier 也可以独立演进。

可参考：`README.md:57-92`、`README.md:94-196`

---

## 12. 你具体是怎么做 inference 和 evaluation 的？

**参考回答：**

推理和评测是分两段完成的。

### Inference

先在 vLLM 里把模型服务起来，然后 OpenHands 通过配置好的模型接口去跑 SWE-bench-Verified 测试集。

对应脚本：

- `scripts/swe_lego_qwen3_32b/serve_vllm.sh`
- `scripts/swe_lego_qwen3_32b/infer.sh`

从推理脚本里可以看到几个关键参数：

- `EVAL_LIMIT=500`
- `MAX_ITER=100`
- `NUM_WORKERS=24`
- `DATASET=princeton-nlp/SWE-bench_Verified`
- `AGENT=CodeActAgent`

也就是说，agent 会在限定最大交互轮数下，面向标准 benchmark 跑批量问题修复。

### Evaluation

OpenHands 先把 output.jsonl 转成 swebench 标准格式，然后切到 SWE-bench harness 跑官方评测。

对应脚本：

- `scripts/swe_lego_qwen3_32b/eval.sh`

这个流程的好处是：

- agent 侧负责“生成”；
- benchmark 侧负责“裁判”；
- 结果更标准、更可比。

可参考：`scripts/swe_lego_qwen3_32b/infer.sh:6-32`、`scripts/swe_lego_qwen3_32b/eval.sh:5-28`

---

## 13. 你们为什么选 OpenHands，而不是自己重写一个 agent 执行框架？

**参考回答：**

我更倾向于把精力投入到真正差异化的地方，而不是重复造轮子。

OpenHands 本身已经具备比较成熟的 agent 执行能力，包括：

- 多轮交互；
- 仓库环境执行；
- benchmark 推理接入；
- agent 配置与 prompt 模板体系。

如果自己重写 agent 框架，会消耗大量工程成本，而且很容易把实验变量搞混：最后你很难判断，性能提升到底来自训练 recipe，还是来自 agent runtime 变化。

所以这里使用 OpenHands 有两个好处：

1. **降低工程成本，聚焦核心创新**；
2. **保证实验变量可控，便于和社区基线对比**。

这其实也是研究工程化里一个很重要的原则：优先把“创新点”与“基础设施”解耦。

---

## 14. 为什么选 LLaMA-Factory 做训练，而不是自己写训练框架？

**参考回答：**

原因类似。LLaMA-Factory 在大模型微调领域已经比较成熟，支持：

- 全参数训练；
- 多种训练配置管理；
- 和 Hugging Face / Deepspeed 等生态兼容；
- 训练脚本与 YAML 配置分离，便于复现实验。

这个项目里最关键的不是“从零写一个 trainer”，而是验证数据和训练 recipe 是否有效，所以直接复用成熟训练框架是最优选择。

同时，从仓库结构看，也明确给出了面向 SWE-Lego 的训练配置和脚本，这说明项目是在成熟训练框架上做了面向 SWE 任务的专门适配，而不是停留在 demo 级别。

---

## 15. 你觉得项目最难的地方是什么？

**参考回答：**

我觉得难点主要有四个：

### 1）数据质量控制难

软件工程任务不是普通问答，光有“问题-答案”不够，还要有中间 trajectory、patch 质量、是否真的 resolved 等信号。数据噪声会直接影响 agent 行为学习。

### 2）训练目标和真实推理目标不完全一致

训练时学的是 token-level 模式，真正评测时看的是 issue 是否被修好。中间存在明显 gap，所以需要 error masking、curriculum、trajectory design 等方法缩小 gap。

### 3）评测成本高

SWE-bench 这种 benchmark 本身重，需要真实运行 patch、执行测试，评测代价远高于普通 NLP 任务。

### 4）test-time scaling 的筛选难

多 rollout 不难，难的是选对。没有 verifier 的话，增加采样数量未必能带来稳定收益，反而可能引入更多噪声候选。

所以这个项目的难点不是某一个模型参数，而是整个数据—训练—推理—评测闭环都要打通。

---

## 16. 你做了哪些性能优化？

**参考回答：**

如果从工程和方法两个层面看，性能优化主要体现在以下几个方面：

### 方法层面

1. **Error masking**：减少无效轨迹对模型学习的干扰。
2. **Difficulty-based curriculum**：让模型按难度逐步学习，提升收敛稳定性。
3. **Verifier rerank**：用 test-time scaling 提高最终解题成功率。

### 工程层面

1. **vLLM serving**：把模型推理服务化，提高大模型推理吞吐。
2. **多 worker 并发推理**：推理脚本里 `NUM_WORKERS=24`，提升 benchmark 推理效率。见 `scripts/swe_lego_qwen3_32b/infer.sh:11`
3. **训练 / 推理 / 评测脚本解耦**：减少手工操作，提高复现实验效率。
4. **独立 verifier 流程**：把 rerank 模块拆出来，便于并行优化与替换。

如果面试官更关注“系统性能”，你可以补一句：

> 我们没有把优化只理解成 latency，而是同时关注训练收敛效率、推理吞吐、候选质量和最终 benchmark 指标，这才是 agent 系统里的真实性能优化。

---

## 17. 你觉得这个项目最有价值的地方是什么？

**参考回答：**

我觉得最有价值的地方，是它证明了：

**软件工程 agent 的进步，不一定只能依赖更大的模型或更重的 RL，数据和训练 recipe 本身就是巨大的杠杆。**

这件事的价值很大，因为它给行业提供了一条更务实的路线：

- 先把高质量数据做扎实；
- 再把训练流程做精；
- 最后用 verifier 在 test-time 做增强。

这条路线比一开始就上复杂 RL 更容易复现，也更适合工程落地。

另外，项目把数据、模型、代码、训练脚本全部开源，这意味着它不是一个只停留在论文结论层面的工作，而是一个可以直接被别人复用、验证和继续扩展的研究资产。

---

## 18. 你了解 OpenHands / SWE-bench / LLaMA-Factory 的原理吗？

**参考回答：**

可以分别讲。

### OpenHands 原理

OpenHands 本质上是一个 agent runtime。它会把任务、环境、工具调用、上下文管理组织成多轮决策过程，让模型不是一次性输出 patch，而是先观察仓库、执行操作、逐步生成修改方案。

### SWE-bench 原理

SWE-bench 是一个标准化 benchmark。核心思想是：

- 给定真实 GitHub issue 和对应仓库上下文；
- 让 agent 产出 patch；
- 在隔离环境里应用 patch 并运行测试；
- 用测试是否通过来判断问题是否真正解决。

所以它不是“看答案像不像”，而是“看 patch 是否真的 work”。

### LLaMA-Factory 原理

LLaMA-Factory 是训练编排框架。它把模型加载、数据集、tokenization、训练参数、分布式配置、日志记录等通用能力封装起来，让研究者能更快迭代训练 recipe，而不是重复写训练基础设施。

这三个组件放在一起，正好覆盖了：

- 训练；
- agent 执行；
- benchmark 验证。

---

## 19. 真实数据和合成数据为什么要混合？

**参考回答：**

因为这两类数据各有优缺点。

### 真实数据的优点

- 分布真实；
- 更贴近真实仓库 issue；
- patch 和 trajectory 更有可信度。

### 真实数据的问题

- 成本高；
- 数量有限；
- 覆盖面未必够广。

### 合成数据的优点

- 数量可扩展；
- 可以覆盖更多模式；
- 有利于增强模型对不同任务类型的泛化能力。

### 合成数据的问题

- 容易有分布偏差；
- 质量不稳定；
- 不一定和真实 issue resolving 完全一致。

所以混合策略的本质是：
**用真实数据兜底质量，用合成数据补足覆盖和规模。**

这也是 README 里强调“real and synthetic data complement each other in both quality and quantity”的原因。见 `README.md:28-31`

---

## 20. 为什么要引入 trajectory，而不是只用最终 patch 做监督？

**参考回答：**

因为 software engineering agent 本质上不是纯生成任务，而是**决策过程任务**。

只看最终 patch，有两个问题：

1. 监督信号太稀疏；
2. 模型学不到中间的搜索、定位、分析、修改路径。

trajectory 的价值在于，它让模型学习的是：

- 如何阅读问题；
- 如何定位代码；
- 如何逐步试探；
- 如何从观察到修改。

也就是说，patch 只告诉模型“结果是什么”，trajectory 则告诉模型“这个结果是怎么得到的”。

对于 agent 来说，后者往往更重要。

---

## 21. 如果让你比较 SFT、Verifier、RL，这三者关系是什么？

**参考回答：**

我会把它们理解成三个不同层次的能力增强：

1. **SFT**：塑造基础策略。
2. **Verifier**：提升候选选择质量。
3. **RL**：在交互反馈上进一步优化策略。

三者不是互斥关系，而是递进关系。

在 SWE-Lego 这个项目里，优先把 SFT 和 verifier 做强，是因为这两者：

- 更稳定；
- 成本更低；
- 更容易复现；
- 更适合快速验证方法有效性。

如果未来继续做，我会考虑在已有高质量 SFT policy 基础上，再叠加 RL 或 search-based improvement，而不是一上来就直接 RL。

---

## 22. 在什么场景下你会选 8B，什么场景下你会选 32B？

**参考回答：**

### 选 8B 的场景

- 快速验证方法；
- 资源有限；
- 需要较高吞吐；
- 希望低成本部署。

### 选 32B 的场景

- 更看重最终效果；
- 任务链路更长、更复杂；
- 对 patch 成功率要求更高；
- 有较强 GPU 资源支持。

本项目同时提供 8B 和 32B，本质上就是为了兼顾“研究验证”和“效果上限”两个目标。

---

## 23. 如果 verifier 打分错了怎么办？有没有考虑过这个问题？

**参考回答：**

这个问题一定考虑过，因为 verifier 不是 oracle，它本身也会犯错。

我会从三个角度回答：

1. **为什么即使会错也值得做？**
  - 因为多 rollout 场景里，没有 verifier 通常更难选；
  - 即使不是完美排序器，只要平均排序质量更好，整体 TTS 就会提升。
2. **怎么降低打分错误风险？**
  - 训练数据尽量覆盖更多正确 / 错误 patch 模式；
  - 输入里保留 trajectory + patch，而不是只看 patch；
  - 用标准 benchmark 验证 rerank 收益，而不是只看 verifier 自身准确率。
3. **如果继续优化，我会怎么做？**
  - 做 pairwise ranking 或 listwise ranking；
  - 引入 patch execution signal；
  - 结合测试反馈做混合排序。

所以 verifier 不是终点，而是一个非常有效的第一版 reranker。

---

## 24. 你会如何继续扩展这个项目？

**参考回答：**

如果继续推进，我会从四个方向扩展：

1. **更强的数据闭环**
  - 自动挖掘更多真实 issue；
  - 构建更高质量的失败轨迹与纠错轨迹。
2. **更强的 verifier**
  - 从 pointwise 走向 pairwise / listwise；
  - 引入测试执行结果和静态分析信号。
3. **引入 RL 或 search**
  - 不是替代 SFT，而是在强 SFT policy 上继续增强。
4. **更强的 agent runtime**
  - 更好的上下文压缩；
  - 更强的工具调用规划；
  - 更长链路任务下的稳定性优化。

也就是说，我会把它从“高质量 SFT recipe”进一步扩展到“完整的 SWE agent optimization stack”。

---

## 25. 如果面试官问：你这个项目和普通代码生成有什么本质区别？

**参考回答：**

普通代码生成一般是：

- 给定 prompt；
- 一次性输出代码；
- 评价标准 often 是语法、风格或样例是否通过。

而 SWE-Lego 面向的是**真实仓库级问题修复**，区别在于：

1. **输入更复杂**：不是一句 prompt，而是 issue + repository context + runtime state。
2. **过程更长**：需要多轮分析、定位、修改、验证。
3. **输出更严格**：不是“看起来对”，而是 patch 真能让测试通过。
4. **评测更真实**：基于 SWE-bench 的真实执行验证，而不是主观打分。

所以它更接近真实工程 agent，而不是普通 code completion。

---

## 26. 如果面试官追问：你的项目有哪些潜在局限？

**参考回答：**

我会比较坦诚地说有三类局限：

1. **对 benchmark 的依赖仍然比较强**
  - 虽然 SWE-bench 已经很真实，但仍然只是 benchmark，不等于所有真实企业场景。
2. **SFT 仍然受数据上限限制**
  - 数据再高质量，最终还是离不开覆盖范围与标注方式的天花板。
3. **Verifier 的收益依赖候选质量**
  - 如果 rollout 本身都很差，verifier 也只是“在差的里面选相对好的”，无法凭空创造正确解。

这个回答的重点不是暴露短板，而是体现你对系统边界有清晰认知。

---

## 27. 你如何理解 Pass@1 和 TTS@16？

**参考回答：**

### Pass@1

表示模型只生成 1 个候选解时，最终能解决问题的比例。它反映的是**单次决策能力**。

### TTS@16

表示在 test-time scaling 场景下，模型生成 16 个候选，再通过一定策略筛选后，最终成功解决问题的比例。它反映的是**候选集质量 + rerank 能力**。

如果 Pass@1 高，说明模型单发很强；
如果 TTS@16 相比 Pass@1 提升明显，说明：

- 多 rollout 有价值；
- verifier / selection 机制有效。

在这个项目里，32B 从 **52.6% Pass@1** 到 **58.8% TTS@16**，说明 verifier 确实带来了实质收益。见 `README.md:33-37`

---

## 28. 你觉得这类项目在工业界落地的关键是什么？

**参考回答：**

我觉得关键不是单点模型效果，而是下面四件事：

1. **数据闭环**：能否持续积累真实问题和修复轨迹；
2. **评测闭环**：能否标准化判断 patch 是否真的有效；
3. **成本闭环**：训练和推理成本是否可控；
4. **安全闭环**：agent 生成 patch 是否可审计、可回滚、可验证。

SWE-Lego 的价值就在于，它已经把“数据—训练—推理—评测”这个工业闭环雏形搭出来了，所以它不是只有研究价值，也具备很强的落地潜力。

---

## 29. 如果问你：这个项目里你学到的最重要的工程经验是什么？

**参考回答：**

我学到最重要的一点是：

**做 agent 系统时，真正决定上限的往往不是某个单点模型技巧，而是整条链路是否闭环。**

比如这个项目里：

- 数据决定模型能不能学会；
- 训练 recipe 决定模型学得稳不稳；
- 推理框架决定模型能不能跑出有效轨迹；
- verifier 决定多候选能不能转化成真实收益；
- benchmark 决定结果是否可信。

任何一个环节缺失，最终效果都会打折扣。所以我现在看项目，会更关注系统性，而不是只盯某个模型指标。

---

## 30. 面试延伸八股：如果让你设计下一代 SWE agent，你会怎么做？

**参考回答：**

我会分三层设计：

### 第一层：强基础策略

先用高质量真实 + 合成 + trajectory 数据，把 policy model 做强。

### 第二层：强搜索与选择

用多 rollout + verifier / ranking / execution feedback，把 test-time scaling 做强。

### 第三层：强反馈学习

在已有强 policy 的基础上，叠加 RL、self-improvement、online data collection，不断闭环迭代。

系统层面我会重点增强：

- 长上下文管理；
- repo-level memory；
- 工具调用规划；
- patch validation；
- failure recovery。

因为真正可用的 SWE agent，一定不是“会写代码”就够了，而是要在复杂仓库环境下稳定完成问题修复。

---

## 快速背诵版

### 一句话介绍项目

SWE-Lego 是一个面向软件工程 issue resolving 的大模型训练与评测项目，通过高质量数据、改进的 SFT recipe 和 verifier rerank，把基于 Qwen3 的软件工程 agent 做到了很强效果。

### 三个关键词

- **高质量数据**
- **Refined SFT**
- **Verifier for TTS**

### 三个核心组件

- 数据集
- Policy model
- Verifier model

### 三个工程支撑

- OpenHands：agent inference
- SWE-bench：benchmark evaluation
- LLaMA-Factory：training

### 一个核心价值判断

这个项目最有价值的地方，是它证明了高质量 SFT 本身就可以显著推动软件工程 agent 能力上限，而不仅仅依赖 RL。

---

## 可引用的仓库依据

- 项目总览与实验结果：`README.md:28-39`
- 环境安装与复现流程：`README.md:42-92`
- 推理与评测流程：`README.md:94-196`
- Qwen3-32B 推理脚本参数：`scripts/swe_lego_qwen3_32b/infer.sh:6-32`
- Qwen3-32B 评测流程：`scripts/swe_lego_qwen3_32b/eval.sh:5-28`
- Qwen3-32B 训练脚本：`scripts/swe_lego_qwen3_32b/sft.sh:2-7`
- Verifier 8B 推理脚本：`scripts/swe_lego_verifier_qwen3_8b/infer.sh:4-19`
- Verifier 8B 训练脚本：`scripts/swe_lego_verifier_qwen3_8b/sft.sh:2-7`

