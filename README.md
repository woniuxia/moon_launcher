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

## 结构

```
moon.mod              # 模块元数据与依赖
moon.pkg              # 根包
mise.toml             # mise 托管的 MoonBit 工具链
scripts/              # mise postinstall 脚本
cmd/main/             # 可执行入口包
```
