# spine-converter 1.1.1（随项目内置）

来源：<https://github.com/MindsMaster/spine-converter>（v1.1.1, commit `81f5e782943a`）
用途：在 SpineViewer 中把 3.8 / 4.1 / 4.3 的 `.skel` / `.json` 骨架**实时内存转换**到运行时 4.2.9，默认不保存任何文件。4.2.x（含 4.2.33）直接由内置 break-fix 的 `spine-haxe 4.2.9` 解析，不经过转换器。

## 内置文件

| 路径 | 说明 |
|---|---|
| `include/spine_converter.h` | C ABI 头（`SPC_ABI_VERSION = 1`） |
| `bin/windows-x64/spine_converter.dll` / `.lib` / `spine-converter.exe` | Windows x64 动态库、导入库、CLI |
| `bin/linux-x64/libspine_converter.so` | Linux x64 共享库（glibc / musl 均可） |
| `bin/android/arm64-v8a/libspine_converter.so` | Android arm64-v8a |
| `bin/android/x86_64/libspine_converter.so` | Android x86_64（模拟器） |
| `LICENSE` / `LICENSE-MIT` | 授权文件（分发时必须附带） |

Windows 运行目录 `export/release/windows/bin/` 与 Linux 运行目录 `export/release/linux/bin/` 已各放一份库。Android 的 `.so` 必须打包进 APK 的 `lib/<abi>/`（Gradle `jniLibs`），否则 `dlopen("libspine_converter.so")` 找不到。

## 引擎侧代码

- `source/backend/spine/SpineConverter.hx`：C ABI extern 封装（`detect` / `convert` / `convertAtlas`），纯内存输入/输出。通过 `@:cppFileCode` 内联 C++ 桥接，在运行时用 `LoadLibraryW("spine_converter.dll")` / `dlopen("libspine_converter.so")` + `GetProcAddress` / `dlsym` 解析全部 9 个 `spc_*` 符号，**不需要 `.lib`、链接器参数或头文件 include 路径**。
- `source/states/editors/SpineViewerState.hx`：`buildCharacter()` 在解析前检测版本，非 4.2.x 走 `SpineConverter.convert(..., "4.2.9")`；3.x 额外转换 atlas 文本；4.2.x 解析失败时再兜底转换一次。提示条显示「实时转换 Spine X → 4.2.9，未保存文件；有损 N 项」。
- `Project.xml`：无需任何额外编译/链接配置。

## ABI 实测记录（Windows x64, v1.1.1）

```
spc_abi_version() = 1
spc_library_version() = "1.1.1+81f5e782943a"
spc_detect(CH0334_home.skel) -> format=2, version="4.2.33", (4,2,33)
spc_convert(data, len, {struct_size=40, target_version="4.2.9"}, NULL, &res)
  -> status=OK, out_size=2600822, loss_count=0, report=[]
```

## 授权

库与 CLI 中源自 Spine Runtimes 的代码按 `LICENSE`（Spine Runtimes License）分发，其余按 `LICENSE-MIT`。允许集成与修改；每个最终用户需持有自己的 Spine Editor 授权，任何再分发必须附带本目录的 `LICENSE` 与 `LICENSE-MIT`。按 AS IS 提供，无担保。此为非法律意见。

## 库查找顺序（运行时）

| 平台 | 查找方式 | 放置位置 |
|---|---|---|
| Windows | 基于 `GetModuleFileNameW` 的 exe 目录优先找 `plugins/spine/spine_converter.dll`，再回退相对路径与旧 `plugins/` / `spc/` / `assets/spc/` | `Project.xml` 通过 `<assets ... rename="plugins/spine" include="spine_converter.dll" if="windows"/>` 自动部署到运行目录的 `plugins/spine/`，与 VLC 插件隔离 |
| Linux | 基于 `/proc/self/exe` 的 exe 目录优先找 `plugins/spine/libspine_converter.so`，再回退相对路径与旧 `plugins/` / `spc/` / `assets/spc/` | `Project.xml` 自动部署到 `plugins/spine/` |
| Android | `dlopen("libspine_converter.so")`（系统 nativeLibraryDir） | APK `lib/<abi>/`；`project/android/native-template/android/template/app/build.gradle` 已配置自动把 `bin/android/` 加入 `jniLibs.srcDirs`，无需手动复制 |

> Android 官方包只提供 `arm64-v8a` 与 `x86_64`，没有 `armeabi-v7a`（32 位）。32 位 APK 上转换库不可用，Viewer 会显示明确的「当前平台缺少 spine-converter 动态库」提示，4.2.x 骨架仍由内置 break-fix 正常显示。APK 应附带 `LICENSE` 与 `LICENSE-MIT`（已放入 Android assets 与 Windows/Linux 运行目录）。

## 已知待验证项

1. 本机 hxcpp 编译受 MSVC SDK 缺 `crtdbg.h` 与安全策略拦截 `reg.exe` 影响，无法在此环境做 C++ 编译与真机运行；需在可正常构建的环境首次编译并反馈日志。
2. Android `.so` 打包进 APK `lib/<abi>/` 后需真机确认 `dlopen` 成功。
3. 若库未找到，`SpineConverter.isAvailable()` 返回 `false`，Viewer 自动回退到内置 break-fix 解析器（4.2.x 仍正常工作，非 4.2.x 会按原错误提示）。
