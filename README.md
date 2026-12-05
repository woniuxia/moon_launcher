# moon_launcher

MoonBit 项目，基于 [MoUI](https://github.com/wzzc-dev/MoUI) 声明式 GUI 框架。

## 依赖

| 包 | 版本 | 说明 |
| --- | --- | --- |
| `wzzc-dev/moui` | 0.10.7 | MoUI 核心：`Program` / `View` / `Effect` / `Subscription` |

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
cmd/main/             # 可执行入口包
```
