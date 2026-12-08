# moon_launcher

MoonBit 项目，基于 [MoUI](https://github.com/wzzc-dev/MoUI) 声明式 GUI 框架。

## 依赖

| 包 | 版本 | 说明 |
| --- | --- | --- |
| `wzzc-dev/moui` | 0.10.7 | MoUI 核心：`Program` / `View` / `Effect` / `Subscription` |

## 工具链（mise 托管）

MoonBit 工具链由 `mise.toml` 里的 `http:moonbit` 托管，版本固定为 `1.0.0-rc1+3c0520448`。

```powershell
mise install                  # 下载工具链 + 补 lib\core（postinstall 拉 cores/core-<ver>.zip 并跑 moon update）
mise exec -- moon check       # 或直接在项目里用 moon（shims 已生效）
```

换版本：改 `mise.toml` 里的 `moonbit_version`，同步更新 `moonbit_sha256_windows_x64`（下载地址见文件内注释），然后 `mise install`。

实现细节：`scripts/moonbit-postinstall.cmd`（ASCII-only，cmd 按 OEM 代码页解析批处理，UTF-8 注释会拆行）；`[env] MOON_HOME` 指向 mise 安装目录，否则 `moon` 会去 `~\.moon` 找 `moonc` / `lib/core` / registry。

## 常用命令

```powershell
moon check        # 类型检查
moon build        # 构建
moon test         # 运行测试
moon info && moon fmt   # 更新 .mbti 接口并格式化
moon run cmd/main # 运行 cmd/main 入口
```

## Demo

`app/` 是 MoUI 应用（`Program` / `View` / `update`），`cmd/main` 是终端版装配，`web_wasm/` 是浏览器入口。

启动器窗口的基本形态是一个搜索框加实时候选项列表：输入即时过滤 `LauncherEntry`，`↑` / `↓` 移动高亮，`Enter` 打开当前候选项，`Esc` 清空查询；点击候选项只选中它并把焦点送回搜索框，不启动，避免误点开出程序。

查询以 `=` 开头时进入计算模式，应用候选隐藏，列表只剩一条计算草稿行：等号后面的内容按 `+`、`-`、`*`、`/`、`%`、`^`（右结合）和括号实时求值，数字支持小数点与科学计数法（`1e3`、`1.5E-3`），结果显示在草稿行上并展开成完整十进制；`Enter` 或点击草稿行把结果写入剪贴板；算式不完整、除数为 0 或结果超出范围时，草稿行显示对应原因，不覆盖剪贴板。`Esc` 清空查询并退出计算模式。

查询以 `b64 ` 开头时进入 base64 编解码，候选同样隐藏，列表位置只剩草稿区。方向由载荷自己决定：能按 base64 解码、且解出的字节是合法 UTF-8 就解码，否则编码；标准字母表先试，失败再试 URL-safe（`-_`），所以 JWT 片段这类载荷不用额外语法。草稿区第一行是方向、字符数和反向键（`已解码 · 5 字符 · Alt+Enter 编码`），下面是多行可滚动的结果，超过 2000 字符只渲染开头并给出总长；`Enter` 把完整结果（不是屏幕上截断的那段）写入剪贴板。`Alt+Enter` 把同一个载荷按相反方向再转一次，所以 `aGVsbG8=` 这种自动判定会去解码的文本也能被编码；反向解码失败时（`不是合法的 base64` / `解码结果不是 UTF-8 文本`）草稿区保留原载荷并给出原因。`b64 ` 后面还没输入时，`Enter` 从剪贴板读一次作为载荷，所以「复制一段 base64 → 呼出启动器 → `b64 ⏎` → 看到原文 → `⏎` 复制」是一条连贯路径；读到的内容裁剪掉首尾空白后存进模型，改查询就丢弃，读剪贴板是 `Effect`，浏览器端的异步回答对应 `Msg::ClipboardRead`。前缀必须紧跟空格，所以 `b64tool` 这类程序名照常走目录过滤；载荷和算式一样去掉首尾空白，因此没法编码首尾带空格的文本。

查询以 `json ` 开头时进入 JSON 格式化 / 压缩，候选同样隐藏，草稿区第一行是方向、字符数和反向键（`已格式化 · 128 字符 · Alt+Enter 压缩`），下面是等宽、可滚动的结果，同样超过 2000 字符只渲染开头，`Enter` 复制全文。载荷先解析成 `@json.Json` 再重新输出：对象键序保持载荷里的顺序，数字保留载荷里的写法（`1.000` 不会被压成 `1`，超过 `Double` 精确整数范围的整数也原样回写），空对象和空数组留在同一行，字符串转义按解析器规范重写（`\u00e9` 变成 `é`）。方向默认是格式化（每层两空格缩进），`Alt+Enter` 切到压缩（字符串之外的空白全部去掉），再按一次回到格式化；这和 `b64 ` 的「方向由载荷决定」不同，因为多行 JSON 既可能是别人用了 4 空格、也可能确实是想要压缩，凭形状猜会把「规范化」这个最常用的意图猜掉。载荷不是合法 JSON 时草稿区保留载荷并给出位置（`不是合法的 JSON（第 1 行第 6 列）`），`Enter` 不复制；嵌套超过 256 层直接拒绝，因为缩进结果随深度平方增长（一千字节的 `[` 会变成几百兆），这个上限是草稿的规则，不是 JSON 的规则。`json ` 后面还没输入时 `Enter` 同样从剪贴板读一次，所以「复制一段接口返回 → `json ⏎` → 看清结构 → `⏎` 复制」成立；前缀必须紧跟空格，`jsonlint` 这类程序名照常过滤目录。重复键沿用解析器默认：保留第一次出现的位置、取最后一次的值。

搜索框的焦点 key 是 `app.QUERY_FIELD_KEY`。`windows_skia/` 和 `web_wasm/` 在创建 runtime 后调用 `AppRuntime::focus_key`，所以窗口一出现就能直接打字。快捷键、过滤和候选列表都在 `app/` 内完成，入口只负责把初始焦点、目录和平台能力交给 `app.program`。

### 候选项从哪来

`win_programs/` 在窗口出现前读一次本机目录（约 200～300 行，几十毫秒），打包成 `显示名<TAB>目标` 文本，由根包的 `parse_catalog` 解析、去重、排序：

- **开始菜单快捷方式**：递归两个 `Start Menu\Programs` 目录里的 `.lnk`。显示名是去掉 `.lnk` 的文件名，目标是 `.lnk` 路径本身——shell 打开快捷方式就是启动它指向的程序，所以这里完全不用解析 `.lnk` 二进制格式。
- **`App Paths` 注册表项**：`HKLM` / `HKCU` / `WOW6432Node` 三处的子键，让 `code.exe`、`chrome.exe` 这类可执行名也能直接搜到。
- **固定系统项**（`win_platform/system_rows`）：设置、控制面板、任务管理器、设备管理器、磁盘管理、服务、注册表编辑器、各类 `.cpl` 等。它们的目标都不需要命令行参数；关机、重启、锁屏必须带参数，刻意不在表里。

`parse_catalog` 按目标去重（同一目标保留显示名最短的那条），再按名称字典序排；`filter_entries` 按匹配质量排序：显示名完全相等 > 名称前缀 > 词首或首字母（`FM`、`Manager` 都能命中 `File Manager`）> 拼音 > 名称子串 > 仅目标命中。拼音夹在「词首或首字母」与「名称子串」之间：查询出现在名称开头的字面命中仍然优先，只在名称中间碰到的相同字母则排在拼音之后。

拼音命中只有两档，都按整串前缀匹配：整串首字母（`wjgl`、`wj`）和整串全拼（`wenjianguanli`、`wenj`）。名称里的空格、数字、英文和 GB2312 之外的生僻字按顺序跳过，不参与拼音串，所以 `文件 2 Manager` 的拼音串仍是 `wjgl` / `wenjianguanli`；多音字取默认读音，不做上下文判断。高亮跟着命中走：命中的是汉字本身（`wenj` 只标「文件」两个字），跳过的空格会把色带切成两段。

拼音表是 `pinyin_table.mbt`，由 `scripts/gen-pinyin-table.py` 从 pypinyin 生成（GB2312 全集 6763 字），生成物提交进仓库，并被根 `moon.pkg` 的 `formatter(ignore: [...])` 排除在 `moon fmt` 之外，所以重新生成不会留下格式 diff。读音数据本身来自 pinyin-data（MIT，Copyright (c) 2016 mozillazg），生成工具 pypinyin 也是 MIT：两段许可原文和派生关系都记在 `THIRD_PARTY_NOTICES.md`，表里的常量会编进 exe，所以这个声明要跟着源码和免安装包一起发。`build_pinyin_table` 在模块初始化时把这张表读进 `Map[Char, String]`：一次 6763 条插入（release 下 native 约 2.4 ms、wasm-gc 约 1.0 ms），运行时不读文件。重新生成：

```powershell
python -m pip install pypinyin==0.55.0   # 离线包，读音数据随包发布
python scripts/gen-pinyin-table.py
```

`Enter` 打开候选项时调 `ShellExecuteW(..., L"open", ...)`，成功后隐藏窗口（`win_hotkey/hide_window`），失败则保留窗口并在状态栏显示原因（`SE_ERR_*` / Win32 错误码翻成一句话）。

```powershell
moon build web_wasm --target wasm-gc
python -m http.server 8099 --bind 127.0.0.1   # 在项目根目录启动
```

浏览器打开 <http://127.0.0.1:8099/web_wasm/index.html>（需要支持 WebGPU 的浏览器）。服务根目录必须是项目根，因为 `web_wasm/index.html` 直接引用 `_build/.../web_wasm.wasm` 和 `.mooncakes/` 里的 `runtime.js`。

## Windows 原生窗口

`windows_skia/` 用同一个 `app/` 程序，渲染走 Skia（`wzzc-dev/moui_skia_renderer`），输出真正的 Win32 窗口。首次需要 MSVC（Visual Studio C++ 工具）+ zlib：

```powershell
# 一次性：在 .tools\vcpkg-msvc 下装 zlib（首次会自动下 vcpkg.downloads 里的 CMake）
vcpkg install zlib:x64-windows --triplet x64-windows
# MoUI 的 msvc_env.ps1 只认 z.lib / zlib.lib，vcpkg 产出的是 libz.lib，补一份：
copy .tools\vcpkg-msvc\installed\x64-windows\lib\libz.lib .tools\vcpkg-msvc\installed\x64-windows\lib\z.lib

# 构建 / 运行（每次先导入 MSVC + zlib 环境）
. .\.mooncakes\wzzc-dev\moui\scripts\windows\msvc_env.ps1
moon build windows_skia --target native
.\scripts\setup-skia-icu.ps1                   # 把 Skia 的 icudtl.dat 放到 exe 旁边
.\_build\native\debug\build\windows_skia\windows_skia.exe
```

`setup-skia-icu.ps1` 解决的是启动时的这条提示：

```
SkLoadICU: datafile '...\_build\native\debug\build\windows_skia\icudtl.dat' is missing.
```

moui_skia 静态链的是 Skia 自带的 ICU（`SK_USING_THIRD_PARTY_ICU`），`SkLoadICU()` 只在 exe 所在目录找 `icudtl.dat`，读不到就打印上面那句，ICU 数据没进内存，断行、双向文本和字素切分退回简化实现。数据文件（约 10 MB）随 Skia 包落在 `.mooncakes\wzzc-dev\moui_skia\.skia-cache` 里，`moon build` 没有链接后拷贝钩子，所以这一步手动补；`moon clean` 或重新下载 Skia 包之后要再跑一次。

CI（`.github/workflows/stable_check.yml`）只在纯 MoonBit 的包（根包、`app`、`b64`、`calc`、`jsonfmt`、`win_platform`）上跑测试，不构建 GUI 入口和 Win32 stub 包：前者要 Windows + Skia + zlib，ubuntu / macos runner 上装不起来；后者要真的调 Win32。

### 打包（免安装 zip）

```powershell
. .\.mooncakes\wzzc-dev\moui\scripts\windows\msvc_env.ps1
.\scripts\package-windows.ps1
```

`package-windows.ps1` 做四件事：release 构建 `windows_skia`、把 Skia 的 `icudtl.dat` 贴到 exe 旁边、按 `dist\moon-launcher-<version>-windows-x64\` 摆好 `MoonLauncher.exe` / `icudtl.dat` / `LICENSE.txt` / `THIRD-PARTY-NOTICES.txt` / `README.txt` 和 `licenses\`（第三方许可原文，打包前逐个检查是否还在）、压成同名 zip 并打印 SHA256。版本号取自 `moon.mod`（`-Version` 可覆盖）；`-Configuration debug` 打调试版，`-SkipBuild` 直接打包 `_build` 里已有的产物。

exe 是 x64、Windows GUI 子系统、MSVC 运行时静态链接：`dumpbin /dependents` 只剩系统 DLL（`d3d12.dll`、`USER32.dll` 这批），包里不需要带 VC++ 运行库。未签名，首次运行会有 SmartScreen 提示。

### 居中显示

MoUI 0.10.7 建主窗口时没有位置参数：窗口按 `CW_USEDEFAULT` 落在左上角附近，而且带 `WS_VISIBLE` 一次性创建出来，创建之后再移动，用户会先看到它出现在左上角再跳到中间。`win_placement/` 于是在建窗口的那一刻动手——装一个一次性的线程级 CBT 钩子，在 `HCBT_CREATEWND` 里改写 `CREATESTRUCT` 的坐标，窗口第一次出现就已经在正中。

- 钩子装在创建窗口的那个线程上（`main` 里 `.run()` 之前），只对第一个顶层、尺寸等于启动器窗口（`app/window.mbt` 的 `LauncherWindow`，当前 720×480）的窗口生效一次，随后自己卸掉。
- 工作区取鼠标所在那块显示器（屏幕减任务栏），所以副屏也能居中。位置在启动时确定一次，之后 Alt+Space 只切换显隐，不再移动窗口。
- 读不到工作区或装钩子失败时启动会打印原因，窗口退回 Win32 的默认位置，不影响启动。

### Alt+Space 呼出

MoUI 0.10.7 没有全局热键 API，所以 `win_hotkey/` 直接调 Win32：独立线程上一个只收消息的隐藏窗口注册 `RegisterHotKey(MOD_ALT, VK_SPACE)`，按下时切换启动器窗口——不在前台就显示并聚焦，已在前台就隐藏，最小化则还原。

- 按键时在**当前进程**的顶层窗口里按标题定位启动器，标题来自 `app/window.mbt` 的 `LauncherWindow::new()`；标题对不上而进程只有一个顶层窗口时退到那个窗口。
- 安装失败会在启动时打印原因，最常见的是 Alt+Space 已被别的程序占用（`（Win32 错误码 1409）`）。
- 按键阶段的失败（窗口还没创建、前台锁拒绝置前）只写 `OutputDebugString`：热键线程上跑不了 MoonBit 代码，没法和 `update` 通信。

## 许可

本仓库以 Apache-2.0 发布，全文见 `LICENSE`。第三方组件的版本、来源和用法按组件记在 `THIRD_PARTY_NOTICES.md`，许可原文放在 `licenses/`：exe 静态链了 Skia（BSD-3-Clause）和它的图形栈（HarfBuzz、libpng、libjpeg-turbo、zlib、Wuffs、SPIRV-Cross），启动时读的 `icudtl.dat` 是 ICU 的数据（Unicode License V3），`pinyin_table.mbt` 的单字读音派生自 pinyin-data（MIT，Copyright (c) 2016 mozillazg），生成工具 pypinyin 也是 MIT。这些都被编进或随包分发，所以免安装包里带一份 `THIRD-PARTY-NOTICES.txt` 和整个 `licenses\` 目录——分发源码或二进制时都要连着它们一起发。

## 结构

```
moon.mod              # 模块元数据与依赖
moon.pkg              # 根包
mise.toml             # mise 托管的 MoonBit 工具链
scripts/              # mise postinstall、拼音表生成（gen-pinyin-table.py）
licenses/             # 第三方许可原文，随源码与免安装包一起发（见 THIRD_PARTY_NOTICES.md）
cmd/main/             # 终端入口包
app/                  # MoUI 应用逻辑（Program / View / update）＋窗口几何（window.mbt）
calc/                 # 计算模式：分词、表达式解析、结果格式化
b64/                  # base64 编解码：前缀解析、方向判定与反转、标准/URL-safe 回退
jsonfmt/              # JSON 格式化/压缩：前缀解析、解析后重排、行列号报错与深度上限
web_wasm/             # 浏览器入口（wasm-gc + WebGPU）
windows_skia/         # Windows 原生入口（Skia）
win_platform/         # 不碰 Win32 的平台知识：状态码措辞、显示器几何、固定系统项
win_hotkey/           # Alt+Space 全局热键与窗口隐藏（Win32）
win_placement/        # 启动时按显示器工作区居中窗口（Win32 CBT 钩子）
win_programs/         # 本机程序与系统项枚举、ShellExecuteW 打开（Win32）
```
