# Friday Night Funkin' - Kathy Engine

> **⚠️ NOTICE ⚠️**
>
> The original account [kittycathy233](https://github.com/kittycathy233) is no longer accessible and cannot be recovered. This repository is temporarily maintained and updated by [kittycathy114](https://github.com/kittycathy114), with future plans to be determined.\
> [kittycathy233](https://github.com/kittycathy233) has now reincarnated as [kittycathy332](https://github.com/kittycathy332)!

![Psych Engine Mobile Logo](docs/img/KathyEngineLogoTweak.png)

Based on **Psych Engine Mobile** (commit [`d5f4522`](https://github.com/kittycathy114/FNF-KathyEngine/commit/d5f452261faa32cf71b00ba6f7908d134e7e8c8e)), this engine integrates inspiration from [Funk Archive](https://gamebanana.com/mods/496238) and features tailored for [Blue Archive](https://en.wikipedia.org/wiki/Blue_Archive) players, including a user-friendly UI and enhancements from other Psych Engine branches(i think).

> PsychEngine originally used in the [Mind Games Mod](https://gamebanana.com/mods/301107), designed to fix vanilla issues while preserving casual gameplay. Aimed at providing an accessible alternative for new developers.

***

## 🔧 Customization

To disable features like *Lua Scripts* or *Video Cutscenes*:

1. Open `Project.xml`
2. Locate target variables (e.g., `VIDEOS_ALLOWED`, `LUA_ALLOWED`)
3. **Delete line** or **comment it out** using XML syntax:\
   `<!-- YOUR_LINE_HERE -->`

***

## 📚 Softcoding (.lua/.hx)

As same as [Psych Engine](https://github.com/ShadowMario/FNF-PsychEngine)
Refer to official documentation:
[Psych Engine Lua Scripting Wiki](https://shadowmario.github.io/psychengine.lua)

***

## ✨ Features

A personal Windows / Android / Linux modification of Psych Engine Mobile, focused on:

- Full backup & restore (settings, keybinds, highscores, achievements, standalone `.sol` saves) with a HaxeUI interface
- Spine tooling: Spine Viewer editor, story playback, and Lua `makeSpineSprite` scripts — including runtime version conversion (see [Spine Support](#spine-support))
- Localization: English / 简体中文 / 繁體中文, Fusion Pixel bitmap fonts
- Editor utilities, Android SAF folder access, and other personal-use improvements

For upstream features see [Psych Engine Features](https://github.com/ShadowMario/FNF-PsychEngine).

***

## Spine Support

- **Runtime**: `spine-haxe 4.2.9` (final state of the official 4.2 Haxe branch) plus an in-tree `break-fix` patch in `source/spine/SkeletonBinary.hx` (patch & offline helper: `tools/spine-compat/`). This fixes a Haxe `switch`/`break` scoping bug that caused `Array allocation too large` on complex 4.2.x binary skeletons (e.g. 4.2.33). Spine 4.2.x skeletons load directly without converting assets.
- **Runtime version conversion**: `tools/spine-converter/` bundles **spine-converter 1.1.1** (C ABI shared libraries for Windows x64, Linux x64, Android `arm64-v8a` / `x86_64`, plus CLI and headers). Spine Viewer detects the skeleton version and converts 3.8 / 4.1 / 4.3 data to 4.2.9 **in memory, without saving files**, then reports the source version and any lossy items in the status hint. Libraries are loaded at runtime via `LoadLibraryW` / `dlopen` (`source/backend/spine/SpineConverter.hx`), so no linker flags or header paths are required. See `tools/spine-converter/README.md` for library lookup order and Android packaging notes.
- **Lua API**: `makeSpineSprite` and related callbacks live in `source/psychlua/SpineFunctions.hx` and share the same runtime and `NoCullSkeletonSprite` rendering path.

***

## 💖 Credits

### Kathy Team

| Role         | Contributor                                                                                                               |
| ------------ | ------------------------------------------------------------------------------------------------------------------------- |
| Project Lead | [kittycathy332](https://github.com/kittycathy332) (original account: [kittycathy233](https://github.com/kittycathy233)) |

### Special Thanks

- Engines:  
  **[NovaFlare Engine](https://github.com/NovaFlare-Engine-Concentration/FNF-NovaFlare-Engine)**・
  **[JS Engine](https://github.com/JordanSantiagoYT/FNF-JS-Engine)**・
  **[Seiun Engine](https://github.com/mohong2/FNF-SeiunEngine)**・
  [another PsychEngine Mobile Project](https://github.com/BrenninhoTools/FNF-PsychEngine-Mobile)・
  [Slush Engine](https://github.com/Slushi-Github/Slushi-Engine)・
  [OS Engine](https://github.com/notweuz/FNF-OSEngine)・
  [Kade Engine](https://github.com/KadeArchive/Kade-Engine)
- Trickal: Revive :\
  [KR](https://trickcal.com/)・
  [CN](https://game.bilibili.com/trickcal/)
- Blue Archive:\
  [JP](https://bluearchive.jp/)・
  [Global](https://bluearchive.nexon.com/)・
  [CN](https://bluearchive-cn.com/)
- Tools:\
  [Kimi (AI)](https://kimi.moonshot.cn/)・
  [DeepSeek (AI)](https://www.deepseek.com/)・
  [CodeBuddy (IDE & AI)](https://www.codebuddy.ai/)

***

### Third-Party Code / 第三方代码

- **MIDI / SoundFont 合成（SF2）**\
  `source/backend/soundfont/` 下的代码是 **[spessasynth_core](https://github.com/spessasus/spessasynth_core) 4.4.12**
  的 Haxe 移植与改写版本（SF2 解析、生成器合并、采样声部、音量/调制包络、低通滤波等）。
  上游版权归原作者 **spessasus** 所有，以 **Apache License 2.0** 授权；
  本项目中的移植版本同样以 Apache License 2.0 提供。
  上游源文件对应关系见各 `.hx` 文件头部注释。
  > The code under `source/backend/soundfont/` is a Haxe port of
  > [spessasynth_core](https://github.com/spessasus/spessasynth_core) 4.4.12
  > (Copyright (c) spessasus), licensed under the Apache License 2.0.

- **Spine Runtimes (`spine-haxe` + in-tree patch)**\
  `source/spine/SkeletonBinary.hx` 与 `tools/spine-compat/spine-haxe-4.2.9-break-fix.patch` 是对
  **spine-haxe 4.2.9**（Esoteric Software LLC, Copyright (c) 2013-2025）的修改/衍生作品。
  依据是 **Spine Runtimes License Agreement**，副本见 `tools/spine-converter/LICENSE`，
  各源文件头部亦保留原版权声明。每个使用该产品的用户必须持有自己的 **Spine Editor 授权**；
  以任何形式再分发时必须附带该 LICENSE 与版权声明；按 “AS IS” 提供、无担保。
  > `source/spine/SkeletonBinary.hx` and `tools/spine-compat/spine-haxe-4.2.9-break-fix.patch`
  > are derivative works of spine-haxe 4.2.9 (Copyright (c) 2013-2025 Esoteric Software LLC),
  > distributed under the Spine Runtimes License Agreement (`tools/spine-converter/LICENSE`).

- **spine-converter 1.1.1**\
  `tools/spine-converter/` 中的 C ABI 动态库、CLI 与头文件来自
  **[MindsMaster/spine-converter](https://github.com/MindsMaster/spine-converter)** v1.1.1
  (`81f5e782943a`, Copyright (c) 2026 An5w1r)，是独立第三方工具，与 Esoteric Software 无关。
  源自 Spine Runtimes 的部分按 **Spine Runtimes License** 分发，其余按 **MIT License** 分发，
  两份完整授权见 `tools/spine-converter/LICENSE` 与 `tools/spine-converter/LICENSE-MIT`。
  **再分发本引擎或包含这些 `.dll` / `.so` 的构建（含模组包、APK）时，必须同时附带这两份
  LICENSE 文件与上述版权声明，且每位最终用户须持有自己的 Spine Editor 授权。**
  > Bundled binaries in `tools/spine-converter/` come from spine-converter v1.1.1 by An5w1r.
  > Portions derived from Spine Runtimes are under the Spine Runtimes License; the remainder
  > is under the MIT License. Redistribution of any build containing these binaries must
  > include both `tools/spine-converter/LICENSE` and `tools/spine-converter/LICENSE-MIT`,
  > and each user must hold their own Spine Editor license.

  > 以上为授权文本摘要，非正式法律意见；公开分发或商用前请核对完整条款与
  > [Spine Editor License Agreement Section 2](https://esotericsoftware.com/spine-editor-license)。

### Psych Engine Mobile Team

| Role             | Contributor |
| ---------------- | ----------- |
| Head Porter      | Homura      |
| Assistant Porter | Karim       |
| Project Helper   | Moxie       |

### Core Psych Engine Team

| Role                 | Contributor  |
| -------------------- | ------------ |
| Lead Developer       | Shadow Mario |
| Lead Artist/Animator | Riveren      |

#### Extended Thanks

- bbpanzu (Ex-Programmer)
- crowplexus (HScript Iris, Input System v3)
- Kamizeta (Mascot Designer)
- MaxNeton (Loading Screen Art)
- Keoiki (Note Splash Animations)
- SqirraRNG (Crash Handler)
- EliteMasterEric (Shaders)
- MAJigsaw77 (MP4 Video Loader)
- iFlicky (Music/SFX)
- KadeDev (Chart Editor Fixes)
- superpowers04 (LUA JIT)
- CheemsAndFriends (FlxAnimate)
- Ezhalt (Mascot Jingle)
- MaliciousBunny (Final Update Video)

***

> PsychEngine by **ShadowMario**・Funkin' by **ninjamuffin99**

