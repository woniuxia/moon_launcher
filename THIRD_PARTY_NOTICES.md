# 第三方数据与许可

本仓库自身以 Apache-2.0 发布，见 `LICENSE`。本文件收拢随源码发布的第三方数据，
以及它们的许可原文：`pinyin_table.mbt` 里的读音常量会被编进 `MoonLauncher.exe`，
所以这些声明同时约束源码分发和二进制分发。MIT 要求分发副本或其中的实质部分时
一并保留版权声明与许可声明，因此下面的原文逐字照录，不要改写、合并或删减。

## pinyin-data：单字拼音数据

- 项目：<https://github.com/mozillazg/pinyin-data>
- 许可：MIT
- 版权：Copyright (c) 2016 mozillazg
- 本仓库的用法：`pinyin_table.mbt` 的 GB2312 6763 字读音派生自这份数据——经
  pypinyin 取出每个字的默认读音，去掉声调，`ü` 写作 `v`。派生的范围仅限单个
  汉字的默认读音，不含词组、多音字的上下文判断或声调信息。
- 读取方式：由 `scripts/gen-pinyin-table.py` 生成，生成物提交进仓库。

```
The MIT License (MIT)

Copyright (c) 2016 mozillazg

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## pypinyin：生成阶段的工具

- 项目：<https://github.com/mozillazg/pypinyin>
- 许可：MIT
- 版权：Copyright (c) 2016 mozillazg, 闲耘 <hotoo.cn@gmail.com>
- 本仓库的用法：只在生成阶段使用（`scripts/gen-pinyin-table.py` 里的
  `lazy_pinyin` 配 `Style.NORMAL`），不是运行时依赖，也不会被分发；它给出的
  单字读音本身来自上面的 pinyin-data。

```
The MIT License (MIT)

Copyright (c) 2016 mozillazg, 闲耘 <hotoo.cn@gmail.com>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## 修改这张表

改读音之前先确认上游是否已经改过，按 README 的步骤用固定版本的 pypinyin 重新
生成，不要手写改动：这个文件由脚本整体覆盖。重新生成后如果数据来自新的上游
版本，记得回来核对上面两段许可证原文是否仍然有效。

## 免安装包

`scripts/package-windows.ps1` 会把本文件以 `THIRD-PARTY-NOTICES.txt` 的名字放进
`dist\moon-launcher-<version>-windows-x64\`，与 exe 一起打包。
