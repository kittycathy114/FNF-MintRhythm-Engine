# Spine 4.2 兼容转换工具

用于处理 KathyEngine / Psych Engine 旧版 `spine-haxe` 解析 Spine 4.2 二进制骨骼时的兼容问题。

## 功能

- 将 `.skel` 版本头改写为 `4.2.9`，必要时额外生成 `4.2.8` 变体。
- 将同一 physics 约束下包含多条记录的时间轴分组拆成多个单记录外层分组，绕过未修补 `spine-haxe` 中 `switch case` 内错误 `break` 导致的解析错位。
- 转换前后使用真实 `.atlas` 调用 `spine-haxe` 解析器校验：
  - 必须消费到文件末尾；
  - 动画 Timeline 总数必须一致。
- 默认只生成新文件，不覆盖原始 `.skel`。

当前工具只处理 Spine `4.2.x` 二进制格式，不处理 `.json` 骨骼、贴图或音频。

## 使用方法

在 KathyEngine 根目录执行：

```powershell
# 转换指定目录中的所有 .skel（递归）
python tools/spine-compat/convert_spines.py "E:\path\to\images\spines"

# 只转换单个文件，并额外生成 4.2.8 头变体
python tools/spine-compat/convert_spines.py `
  "E:\path\to\CH0334_home.skel" `
  --emit-fallback

# 输出到独立目录，而不是源文件旁边
python tools/spine-compat/convert_spines.py "E:\path\to\spines" `
  --output-dir "E:\path\to\converted"
```

默认产物名：

```text
原文件名_4.2.9-compat.skel
```

使用 `--emit-fallback` 时还会生成：

```text
原文件名_4.2.8-compat.skel
```

若目标引擎的 SpineViewer 或运行时仍提示版本过高，再手动测试 `4.2.8` 变体。版本头本身不会改变动画数据；它主要用于绕过版本检测和旧运行时的保守判断。

## 运行环境

需要本机可通过 PATH 找到：

- Python 3.9+
- Haxe / Neko
- 已安装的 `spine-haxe` 库

工具使用 `bin/range-export.n` 做解析和字节范围导出。若修改了 `src/` 下的 Haxe 辅助代码，可重新编译：

```powershell
haxe -lib spine-haxe `
  -cp tools/spine-compat/src `
  -main CheckSkel `
  -neko tools/spine-compat/bin/range-export.n
```

## KathyEngine 运行时根因修复

补丁文件：

```text
spine-haxe-4.2.9-break-fix.patch
```

问题位于 `spine/SkeletonBinary.hx`：Haxe 的 `break` 会退出外层循环，而不是像 C# `switch` 那样只结束当前 `case`。physics 的 6 个分支和 `ATTACHMENT_SEQUENCE` 分支末尾的独立 `break;` 会让多记录时间轴分组提前停止解析，后续字节错位后可能出现：

```text
Invalid operation (|)
Array allocation too large
```

当前开发机实际构建使用的库路径为：

```text
C:\HaxeToolkit\haxe\lib\spine-haxe\git\spine-haxe
```

该副本和项目内同步副本均已应用此补丁。

**全平台内置（推荐）**：打过补丁的 `SkeletonBinary.hx` 已随项目内置在
`source/spine/SkeletonBinary.hx`。Lime/OpenFL 生成构建 hxml 时 `-cp source`
排在 `-cp <spine-haxe>` 之后，而 Haxe 后指定的 classpath 优先，因此
Windows / Linux / macOS / Android 构建都会自动使用内置补丁版本，**无需在
每台构建机或 CI 上手动 patch 全局 haxelib**。升级 `spine-haxe` 时，把新版
`spine/SkeletonBinary.hx` 覆盖到 `source/spine/` 并重新应用本补丁即可。

其他机器若仍想修补本地 haxelib，可在 `spine-haxe` Git 仓库根目录执行：

```powershell
git apply "E:\EXTRA\FNF\For Android\KathyEngine\tools\spine-compat\spine-haxe-4.2.9-break-fix.patch"
```

注意：`if (frame == frameLast) break;` 是正常的帧循环结束逻辑，不能删除；补丁只删除 `timelines.push(...)` 后误退出时间轴类型循环的 `break`。

## 限制

- 离线拆分目前覆盖已确认的 physics 多记录分组。
- `ATTACHMENT_SEQUENCE` 的同类 `break` 已通过运行时补丁修复；若要在完全未打补丁的旧引擎上转换包含 sequence 多时间轴分组的文件，需要再扩展转换器的 deform/attachment 分组拆分。
- 若解析失败来自其他 Spine 版本格式变更、文件损坏或缺失 Atlas，本工具不会强行改写。
