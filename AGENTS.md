# Project Agents.md Guide

本文件是 moon_launcher 的执行入口：通用规则、项目事实、验证口径写在前面；MoonBit 上游模板原文附在文末。

This is a [MoonBit](https://docs.moonbitlang.com) project.

## 1. 核心规则

### 授权与方案

- 先读当前任务相关文件和真实上下文，再做最小闭环改动；不顺手重构、不加无关功能。
- 用户只要求调研、规划、评审、检查、解释或复盘时，默认保持只读并交付分析，不进入实现、提交或其他写操作；同一请求同时要求规划和执行时，先确认会改变结果的方案与边界，再实现。
- 存在会影响行为、验收口径、数据模型、架构边界、范围、兼容性、依赖或 UI 方向的歧义时，不自行补全：先说明已知事实和具体歧义，再给 2～3 个方案、关键取舍和明确推荐。仅不影响产品行为和方向的机械细节按现有惯例处理。
- 已有确认过的规格或计划时，核对最新指令与当前仓库状态；无冲突就按其执行，不重复规划、不扩大范围。“继续”“确定”只延续最近确认的范围；跨对话先用 `git status`、`git log`、相关 diff 重建进度。
- 模板级改动升级为通用架构（根包拆分出多包、引入状态层/持久化/后台任务、改变 `preferred_target`）前暂停，列清 MVP、后续阶段、非目标、影响范围和最低验证；确认只对已明确范围有效，出现新歧义或前提失效时再次确认。

### 实现与安全

- 涉及并发、后台执行、事件、轮询或订阅（含 MoUI 的 `Effect` / `Subscription`）时，编码前明确唯一事实源、状态所有权、生命周期、失败释放路径和恢复语义。
- 同一处边界连续暴露两个同级问题（状态不一致、生命周期泄漏、重复渲染）时，停止叠加局部修复，回到不变量设计查根因。
- 错误必须显式返回并保留必要上下文；不吞异常、不伪造成功、不用静默兜底掩盖问题。仅明确标注为非关键的 best-effort 行为允许降级，且必须留下可诊断信息。
- 运行时不依赖公网 CDN 或在线资源；依赖写进 `moon.mod` 并锁版本（当前 `wzzc-dev/moui@0.10.7`），工具链版本按 `mise.toml` 固定，不临时升级主依赖。
- 保留 dirty worktree 中与当前任务无关的改动；目标文件已有未提交改动时先读 diff，直接冲突则停下确认。
- 默认在当前工作区和分支修改，不创建 worktree；确需隔离时先说明原因、影响范围与清理方式并取得同意。
- 不自动启动 GUI 或 `moon run cmd/main`；只有用户明确要求才运行。
- 源码统一 UTF-8。`scripts/*.cmd` 会被 cmd.exe 按 OEM 代码页解析，必须保持 ASCII-only（见 README）；含中文的文件优先精确补丁，不整文件盲替换。
- 破坏性操作（删除文件、覆盖数据、推送、发布、修改 CI 触发分支）前，先确认目标、影响和回退方式。

## 2. 项目速览

- MoonBit 模块 `huahua/moon_launcher`，`preferred_target = "wasm"`；GUI 基于 MoUI（`Program` / `View` / `Effect` / `Subscription`）。
- 根包 `moon_launcher`（公共 API 与共享逻辑）＋可执行入口 `cmd/main`（当前只打印 `Hello`）：业务逻辑放根包，`main` 只做装配。
- MoonBit 工具链由 mise 托管（`mise.toml`，版本 `1.0.0-rc1+3c0520448`，`[env] MOON_HOME` 指向安装目录）；换版本要同步 `moonbit_sha256_windows_x64` 并 `mise install`。
- 平台是 Windows + PowerShell：命令串联用 `;`，不用 `&&`。
- 关键路径：`moon.mod`（模块与依赖）、`moon.pkg`（包依赖）、`moon_launcher.mbt`（根包实现）、`cmd/main/`（入口）、`scripts/`（mise postinstall）、`.github/workflows/stable_check.yml`（CI）。
- 外部资料：MoonBit 官方文档在线查 https://docs.moonbitlang.com/en/latest/ （`language/` 语言语义，`toolchain/` 的 `moon` 构建系统、`moon ide`、模块/包配置与命令参考）；查 API、配置字段或命令参数先看这里，不要凭记忆。上游 `LICENSE.md` 规定散文正文在 2024-07-04 前新增的部分版权保留、其后为 CC BY-SA 4.0，代码示例才是 Apache-2.0，所以 **不要把官方文档正文快照提交进仓库**；确需离线副本就抓取到 `.tools/moonbit-docs/`（已被 `.gitignore` 忽略）。
- 当前没有实际测试（`*_test.mbt` / `*_wbtest.mbt` 只有占位注释，`moon test` 报 `no test entry found`）：新增行为自带测试，不要假设已有基线。

## 3. 开工闸门

1. 判断授权边界：只读分析、实施修改，还是提交、推送等外部操作；未获授权不越界。
2. 判断任务领域：根包 API、MoUI 视图、工具链/构建、CI 与钩子、文档。
3. 读当前文件、相关测试，以及 `README.md` / `mise.toml` 里已记录的约定，不重复踩已知坑。
4. 检查需求、验收标准和实现边界是否明确；会影响结果的歧义先列选项确认，不进入编码。
5. 检查联动：改公共 API 是否要 `moon info` 更新 `.mbti`；改根包是否影响 `cmd/main`；改 CI 或钩子是否与本地命令口径一致。
6. 明确最低验证：定向测试优先，其次 `moon check --deny-warn`、`moon test --target all`、`moon fmt` 后工作区干净。
7. 需要删除、覆盖、推送或改动 CI 触发分支时，先确认。

## 4. 常用命令

| 命令 | 用途 |
| --- | --- |
| `moon check` | 类型检查（`.githooks/pre-commit` 用它） |
| `moon check --deny-warn` | CI 口径，warning 视为失败 |
| `moon build` | 构建 |
| `moon test` | 运行当前 target 的测试 |
| `moon test --target all . app b64 calc jsonfmt win_platform` | CI 口径，wasm / wasm-gc / js / native 全覆盖；GUI 入口与 Win32 stub 包不参与 |
| `moon check --target native --deny-warn` | 默认的 `moon check` 只查 wasm target，改到 native 包时用它 |
| `moon test --target all --release` | CI 的 release 一轮 |
| `moon test --update` | 刷新 snapshot |
| `moon info && moon fmt` | 更新 `.mbti` 接口并格式化 |
| `moon run cmd/main` | 运行入口（需 GUI 或用户明确要求时才跑） |
| `.\scripts\setup-skia-icu.ps1` | 构建 `windows_skia` 后把 Skia 的 `icudtl.dat` 拷到 exe 旁边（缺了启动时打印 `SkLoadICU: datafile ... is missing`） |
| `moon coverage analyze > uncovered.log` | 查看未覆盖代码 |
| `mise install` / `mise exec -- moon ...` | 安装或使用 mise 托管的工具链 |

测试写法（`assert_eq`、`debug_inspect`、snapshot 取舍）见文末 Tooling 段。

## 5. 验证与提交

- 验证必须基于实际运行证据；未运行的命令、静态阅读和"看起来对"不得表述为已验证。
- 改动后至少 `moon check --deny-warn`（只查 wasm target，动到 native 包再加 `--target native`）；动到测试或行为再跑 `moon test --target all . app b64 calc jsonfmt win_platform`；收尾 `moon info && moon fmt` 后确认 `git diff` 不再变化——CI 会因格式化差异和 warning 直接失败。
- Bug 必须先复现根因，并在最低稳定层补回归测试；无法自动化时说明原因并给可复现的最小冒烟。用户反馈问题仍存在时，旧诊断与验证结论立即失效。
- 完成一个可独立验收、可回退且验证通过的阶段后，主动提交当前任务改动，不必等用户再次要求；失败、未验证或不可运行的中间态不得提交。
- 提交前跑 `git diff --check`，默认只暂存本任务文件；用户要求"提交所有改动"时先检查全部状态与差异，排除临时文件和无关生成物。提交不自动包含推送、打包或发布。
- 仓库里多数文件是 CRLF，`git diff --check` 会把新增行的行尾 `\r` 误报为 trailing whitespace：本地已设 `git config core.whitespace cr-at-eol`，新克隆环境需重设后再信这条检查的结果。
- 提交信息沿用仓库既有风格：`feat:` / `fix:` / `docs:` / `chore:` / `test:` 加中文描述。
- 主动提交只创建新的本地 commit；未经明确要求不执行 amend、rebase、squash 或 force push。
- 本地与 CI 的口径差异要记住：CI（`.github/workflows/stable_check.yml`）只在推送到 `main` 和 PR 时触发，而本地默认分支是 `master`；`.githooks/pre-commit` 需要 `git config core.hooksPath .githooks` 才生效，且只跑 `moon check`。提交前按 CI 口径自查，不要依赖钩子兜底。

## 6. MoonBit 上游约定（模板原文，随官方更新）

### Project Structure

- MoonBit packages are organized per directory; each directory contains a
  `moon.pkg` file listing its dependencies. Each package has its files and
  blackbox test files (ending in `_test.mbt`) and whitebox test files (ending in
  `_wbtest.mbt`).

- In the toplevel directory, there is a `moon.mod` file listing module
  metadata.

### Coding convention

- MoonBit code is organized in block style, each block is separated by `///|`,
  the order of each block is irrelevant. In some refactorings, you can process
  block by block independently.

- Try to keep deprecated blocks in file called `deprecated.mbt` in each
  directory.

### Tooling

- `moon fmt` is used to format your code properly.

- `moon ide` provides project navigation helpers like `peek-def`, `outline`, and
  `find-references`. See $moonbit-agent-guide for details.

- `moon info` is used to update the generated interface of the package, each
  package has a generated interface file `.mbti`, it is a brief formal
  description of the package. If nothing in `.mbti` changes, this means your
  change does not bring the visible changes to the external package users, it is
  typically a safe refactoring.

- In the last step, run `moon info && moon fmt` to update the interface and
  format the code. Check the diffs of `.mbti` file to see if the changes are
  expected.

- Run `moon test` to check tests pass. MoonBit supports snapshot testing; when
  changes affect outputs, run `moon test --update` to refresh snapshots.

- Prefer `assert_eq` or `assert_true(pattern is Pattern(...))` for results that
  are stable or very unlikely to change. For snapshot tests that record
  structured debugging output, derive `Debug` and use `debug_inspect`, rather
  than deriving `Show` for debugging. For solid, well-defined results (e.g.
  scientific computations), prefer assertion tests. You can use
  `moon coverage analyze > uncovered.log` to see which parts of your code are
  not covered by tests.

You can browse and install extra skills here:
<https://github.com/moonbitlang/skills>

## Agent skills

### Issue tracker

Issues and specs live as local markdown files under `.scratch/<feature>/`. See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context: `GLOSSARY.md` at the repo root, ADRs in `docs/adr/`. See `docs/agents/domain.md`.
