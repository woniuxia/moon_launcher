# 第三方数据与许可

本仓库自身以 Apache-2.0 发布，见 `LICENSE`。下面这些第三方代码和数据会编进
`MoonLauncher.exe`，或者和它一起分发：Skia 及其图形栈、ICU 的 Unicode 数据、拼音表的
读音常量。MIT、BSD、zlib、Unicode 这些许可都要求分发二进制时一并保留版权声明与许可
声明，所以每一条的原文都放在 `licenses/<组件>/` 下逐字照录，不要改写、合并或删减；
`scripts/package-windows.ps1` 会把这个目录整份装进免安装包。

| 组件 | 版本 | 许可 | 原文 |
| --- | --- | --- | --- |
| Skia | `dev-6d73578a36`（`wzzc-dev/skia`，提交 `6d73578a3`） | BSD-3-Clause | `licenses/skia/LICENSE` |
| ICU | 74.2 | Unicode License V3 | `licenses/icu/LICENSE` |
| HarfBuzz | 13.1.0 | Old MIT | `licenses/harfbuzz/COPYING` |
| libpng | 1.6.56 | libpng-2.0 | `licenses/libpng/LICENSE` |
| libjpeg-turbo | 3.1.0 | IJG ＋ BSD-3-Clause ＋ zlib | `licenses/libjpeg-turbo/LICENSE.md`、`licenses/libjpeg-turbo/README.ijg` |
| zlib | 1.3.0.1-motley | zlib | `licenses/zlib/LICENSE` |
| Wuffs | 随 Skia 构建内置 | MIT 或 Apache-2.0 | `licenses/wuffs/LICENSE` |
| SPIRV-Cross | Skia DEPS 固定的 `b8fcf307` | Apache-2.0 | `licenses/spirv-cross/LICENSE` |
| pinyin-data | 生成拼音表时的上游快照 | MIT | `licenses/pinyin-data/LICENSE.md` |
| pypinyin | 生成拼音表时的版本 | MIT | `licenses/pypinyin/LICENSE.md` |

MoonBit 标准库与运行时（`moonbitlang/core`、`moonbitlang/async`）、MoUI 这一套
（`wzzc-dev/moui`、`moui_skia`、`moui_skia_renderer`、`window`、`windowing`）以及
`Milky2018/` 的几个包都声明 Apache-2.0，全文就是随包的 `LICENSE.txt`，不再各放一份。

## 图形栈：Skia 和它的依赖

`windows_skia/` 通过 `wzzc-dev/moui_skia` 把 Skia 静态链进 exe。`moon build windows_skia
--target native` 期间，prebuild 把 Skia 包里的 `skia.lib` 和同一目录下的所有 `.lib` 交给
链接器，链接器只取真正被引用的目标文件。release 版 exe 里能查到 Skia 的编解码与文本
整形代码、`SkShaper_harfbuzz.cpp`、libpng 的 `png_*` 报错串、`libjpeg-turbo version
3.1.0`、`deflate 1.3.0.1`、`wuffs_base__image_decoder`、`spirv_cross` 的类型名——这些库
确实进了二进制，所以各自的 BSD / MIT / zlib 声明必须随包发。

Skia 按 BSD-3-Clause（`Copyright (c) 2011 Google Inc.`）发布，原文在
`licenses/skia/LICENSE`；`skcms`、`skshaper`、`skparagraph`、`skunicode` 都是 Skia 仓库
内的模块，同一份声明覆盖。HarfBuzz（Old MIT）、libpng、libjpeg-turbo、zlib、Wuffs、
SPIRV-Cross 的原文各在自己的目录里，版本号取自 Skia 包内对应的头文件（`hb-version.h`、
`png.h`、`zlib.h`、`uvernum.h`）和 exe 里的版本串。

## ICU

`moui_skia` 静态链的是 Skia 自带的 ICU（`SK_USING_THIRD_PARTY_ICU`），启动时
`SkLoadICU()` 从 exe 旁边读 `icudtl.dat`；那个文件就是 ICU 的数据包，exe 里也能查到
`icudt74l` 的包名。ICU 74 用 Unicode License V3，原文在 `licenses/icu/LICENSE`：它同时
覆盖 ICU 的代码和 `icudtl.dat` 这份数据（许可里的 “Data Files”），并附带 ICU 自己列出
的第三方声明，所以整份照录。

## pinyin-data：单字拼音数据

- 项目：<https://github.com/mozillazg/pinyin-data>
- 许可：MIT，原文见 `licenses/pinyin-data/LICENSE.md`
- 版权：Copyright (c) 2016 mozillazg
- 本仓库的用法：`pinyin_table.mbt` 的 GB2312 6763 字读音派生自这份数据——经 pypinyin
  取出每个字的默认读音，去掉声调，`ü` 写作 `v`。派生的范围仅限单个汉字的默认读音，
  不含词组、多音字的上下文判断或声调信息。这张表被编进 exe，所以声明也要跟二进制走。
- 读取方式：由 `scripts/gen-pinyin-table.py` 生成，生成物提交进仓库。

## pypinyin：生成阶段的工具

- 项目：<https://github.com/mozillazg/pypinyin>
- 许可：MIT，原文见 `licenses/pypinyin/LICENSE.md`
- 版权：Copyright (c) 2016 mozillazg, 闲耘 <hotoo.cn@gmail.com>
- 本仓库的用法：只在生成阶段使用（`scripts/gen-pinyin-table.py` 里的 `lazy_pinyin` 配
  `Style.NORMAL`），不是运行时依赖，也不会被分发；它给出的单字读音本身来自上面的
  pinyin-data。

## 修改这张表

改读音之前先确认上游是否已经改过，按 README 的步骤用固定版本的 pypinyin 重新生成，
不要手写改动：`pinyin_table.mbt` 由脚本整体覆盖。重新生成后如果数据来自新的上游版本，
记得回来核对 `licenses/pinyin-data/` 里的原文是否仍然有效。

## 免安装包

`scripts/package-windows.ps1` 把本文件以 `THIRD-PARTY-NOTICES.txt` 的名字放进
`dist\moon-launcher-<version>-windows-x64\`，并把整个 `licenses\` 目录放到同一个
`licenses\` 子目录下，与 `MoonLauncher.exe`、`icudtl.dat`、`LICENSE.txt` 一起压缩。
新增会进二进制的第三方代码时，先补 `licenses/<组件>/` 的原文，再加进脚本的清单，脚本
在打包前会检查这些文件都在。
