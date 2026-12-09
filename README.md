# darkos_azahar

Azahar（Nintendo 3DS）在 dArkOS / RK3562 上的移植记录与构建脚本。

移植思路来自两个上游：

- [mamaich/dArkOS_rg52mini](https://github.com/mamaich/dArkOS_rg52mini)：libretro 核心的完整配方（2126.2 + 31 个补丁 + PGO），实测 60 fps
- [mamaich/GammaOSNext-RG52mini](https://github.com/mamaich/GammaOSNext-RG52mini)：Android 版 azahar-nano，含 OSD 菜单设计

## 三条路线

| 路线 | 形态 | 现状 |
|---|---|---|
| A. libretro 核心 | RetroArch 加载 `azahar_libretro.so` | 能编、能加载、Vulkan 正常，运行约 1.3 s 后 SIGSEGV（按用户选择暂缓） |
| B. 独立 Qt 前端 | `azahar-qt` + Wayland/Weston | **2026-12-07 升级到 Azahar 2127.1，NGP45HT 实机通过**：Mario Kart 7 经 ES 入口进入游戏，OpenGL ES 3.2 / Mali-G52，ALSA PCM `RUNNING`，实体 Select+Start 退出后 ES、音频恢复；AISLPC AIS 上 2126.2 已完成 OSD、布局编辑器、自定义背景和流式存档验证。2127.1 的 OSD 关闭闪退已用“菜单不暂停帧推进 + 菜单期间独占手柄”修复（Mali 驱动在 pause/resume 时崩溃）；2126.2 性能构建仍保留暂停行为。游戏内 OSD 可反复开关，L1/R1 翻页，支持简体中文 / English 即时切换（系统页，持久化到 `osd.ini`），存档/读档、设置和每游戏覆盖可用；Video 页可在 Vulkan/OpenGL 间切换图形接口（写全局配置，重启游戏生效），Vulkan 经 `/opt/vita3k/wsi` 隐式 WSI 层实机验证，并可在 libmali/malisx2 两种 Vulkan 驱动间切换（malisx2 需预装，默认 libmali）；Video 页可视化自定义布局编辑器可拖动/缩放双屏并保存全局布局，画布超出 1024×768 时自动等比缩放居中、双屏完整显示；可为布局黑边选择自定义背景图片，保存在 `backgrounds/` 目录并在游戏画面下方居中裁剪绘制；Video 页「显示帧率」开启后，菜单关闭时右上角显示实时 FPS 角标（写 `osd.ini` 的 `[ui] show_fps`，重启保持）；OSD 退出后恢复 ES；ES 的 3DS 系统可选择 `azahar-qt`（见 [docs/qt-frontend.md](docs/qt-frontend.md)） |

已验证可用、与核心无关的部分：

- Qt 正式版（2127.1）：Mali-G52 / OpenGL ES 3.2 显示，PCM `RUNNING`，Select+Start 退出后 ES、killer_daemon、ogage 和 `SPK` 输出恢复
- OSD 界面支持简体中文 / English：系统页「界面语言」即时切换，写入 `osd.ini` 的 `[ui] language`，退出重启游戏后仍保持
- FPS 显示：Video 页「显示帧率」开关写入 `osd.ini` 的 `[ui] show_fps`；开启后返回游戏时右上角常驻半透明角标，每 500 ms 刷新，菜单打开（暂停）时自动隐藏，重启游戏后自动恢复
- per-core 配置 `config/Azahar/Azahar.cfg`：让 RetroArch 只对 Azahar 用 Vulkan，不需要 `--appendconfig` 包装
- Vulkan 驱动：OSD 视频页「Vulkan 驱动」可在 libmali/malisx2 间切换。2026-11 用 malisx2 0.6.1 验证时 Azahar 比 libmali 慢 13–20%，当时默认 libmali；2026-12-09 起设备装 **malisx2 0.7.0**（driverInfo `v1.r44p1-malisx2.0.7.0.s20012a6ffd44`，Mali-G52 上报 apiVersion 1.1.368，与 0.6.2 相同），主线候选在它上面约 58.8 FPS。切换驱动或升级 malisx2 后必须清 `shaders/vulkan/pipeline/*.bin`

Qt 路线剩余人工体验项，详见 [docs/status.md](docs/status.md)。

## 目录

```
config/Azahar/Azahar.cfg      # 每核心 RetroArch 覆盖配置（已验证）
docs/status.md                # 移植现状与实测数据
docs/qt-frontend.md           # Qt 前端：构建、运行包、设备部署与验证清单
docs/gcc-compat.md            # gcc 兼容记录（2126.2 核心；2127.1 Qt 无需改动）
docs/azahar-nano-osd.md       # azahar-nano 的 OSD 菜单结构分析
device/                        # 设备文件：azahar-qt.sh（Weston 启动器，安装为 /opt/azahar/run.sh）
patches/core/                  # 2126.2 的 31 个核心/渲染性能补丁（性能构建模式）
patches/rf-fwd/                # 9399f27 向前移植的 Mali Vulkan 补丁（019 framebuffer 延迟销毁 + 028 上传环 128 MiB）
patches/azahar-rf-darkos.patch # azahar-rf 的 Qt/GLES/流式存档/OSD 合并补丁
patches/azahar-rf-gcc.patch   # azahar-rf 的 gcc 兼容修正
patches/azahar-rf-mali.patch  # azahar-rf 的 Mali GLSL 修正
patches/qt/2126.2/             # 2126.2 的 Qt 补丁（wayland/流式存档/OSD/Mii）
patches/qt/2127.1/             # 2127.1 的 Qt 补丁（wayland/流式存档/OSD）
scripts/fix-gcc-compat.py     # 2126.2 性能模式的 gcc 兼容改写
scripts/build-azahar-rf-fwd.sh # 9399f27 向前移植候选（当前主线）的构建脚本
scripts/build-azahar-rf.sh    # 纯 azahar-rf（不带 Mali Vulkan 修复）的构建脚本
scripts/ns-chroot.sh          # 免 root 的 trixie chroot（用户命名空间）
scripts/build-azahar-qt.sh    # 交叉编译 Qt 前端（2127.1 默认；2126.2 性能模式可选）
scripts/make-azahar-qt-bundle.sh  # 连同 Qt 运行库打成设备运行包
scripts/build-azahar-libretro.sh  # libretro 核心（仍是 WSL 版本，路径待改）
```

## 构建（Qt 前端）

在 Debian/Ubuntu 上，不需要 root：

```sh
scripts/ns-chroot.sh setup amd64
scripts/build-azahar-qt.sh build
scripts/make-azahar-qt-bundle.sh
```

Qt 独立端关键参数（2026-11-27 起启用 LTO，2026-12-07 升级 2127.1）：

```
-DENABLE_LTO=ON                    # CMake 映射为 -flto=auto -fno-fat-lto-objects
-DENABLE_FFMPEG=OFF                # 2127.1 默认启用系统 FFmpeg；设备不用影片播放，关闭以免拉入编解码库
-march=armv8-a -moutline-atomics   # A53 只有 ARMv8.0，不能有 LSE 指令
-fno-math-errno                    # 避免 sqrtf 等绑定到 GLIBC_2.43
-static-libstdc++ -static-libgcc
```

源码树默认取 `~/darkos-build/src/azahar-2127.1`（`AZAHAR_TAG` / `AZAHAR_SRC` 可覆盖），chroot 内对应 `build-src/azahar-2127.1`。产物在 `~/darkos-build/out/`：`azahar-qt-arm64-2127.1` 和 `azahar-qt-bundle-2127.1.tar.zst`。LTO 正式二进制 SHA256 为 `e823ab0867c2c7cb6e1bfd07018e1d8bdbd9305abcc1ea438f63418b567efc12`，运行包 SHA256 为 `192d0d9263f5832be7f2304261e27654cb8e3a419a6d38b7a826a342858f0631`。部署与 EmulationStation 配置见 [docs/qt-frontend.md](docs/qt-frontend.md)。

2126.2 的 31 个核心/渲染性能补丁（`patches/core/`，000–034）保留为独立构建模式；2127.1 默认不套用（补丁基于 2126.2，dynarmic/video_core 已变化）。需要原性能构建时，在干净的 2126.2 源码树上运行：

```sh
AZAHAR_TAG=2126.2 AZAHAR_SRC="$HOME/darkos-build/src/azahar-2126.2" \
AZAHAR_SRC_IN_CHROOT=/build-src/azahar-2126.2 AZAHAR_CORE_PATCHES=1 \
scripts/build-azahar-qt.sh build
```

该模式还会应用 Mii/applet 开关和 `scripts/fix-gcc-compat.py`；`patches/core/012` 已覆盖流式存档，脚本会跳过 streaming-savestate 补丁。

**2026-12-09 起主线改用 9399f27 向前移植候选**（设备 `/opt/azahar/azahar-qt` 已是它）：`scripts/build-azahar-rf-fwd.sh` 在 `rfandango/azahar-rf` experimental 头提交 `9399f2793`（上游 `11eceda5` + 136 个 RF 提交，**不是上游 master**；`9399f27` 只是它的 7 位缩写，上游 master 现为 `56bf53da` 且尚未合并这些提交）上叠加现有 Qt 补丁、gcc/mali 修正、`patches/core/034`（ARM null descriptors）和 `patches/rf-fwd/`（framebuffer 延迟销毁 + 上传环 128 MiB）。基线即 azahar-rf release `9399f2793`，相对上一版 `8fc2a9ac5` 的 21 个提交全部包含：recompiler 的内存拷贝/填充/扫描循环周期数大核约 −40%、小核约 −15%（dynarmic `2522a8b0`）、仿真线程工作量 −15~21%、per-screen/half-scale target 与 16:9 不再挤压下屏；内置 60/120 FPS mods、Turnip v51 与 NCE 沙箱只在 Android 前端，Qt 侧用不到。实机 malisx2 0.6.2 下 8 分 46 秒无崩溃，FPS 与 2126.2 性能版持平或更高（平均 CPU 111.5%、峰值 RSS 1.16 GB、最高温度 77.4°C）；升级到 malisx2 0.7.0 后约 58.8 FPS（300 VBlanks/5.1 s）、GPU 25% 占用、RSS 约 1.0 GB、61–62°C。libmali 也能稳定运行，但**切换 Vulkan 驱动或升级 malisx2 后必须清 `shaders/vulkan/pipeline/*.bin`**，否则会 SIGSEGV。2126.2 性能版（`AZAHAR_TAG=2126.2 AZAHAR_CORE_PATCHES=1`）仍是回退路径，2127.1 为历史构建。

## 构建（libretro 核心）

```sh
bash scripts/build-azahar-libretro.sh
```

依赖：Debian/Ubuntu + aarch64 交叉 gcc、Debian trixie sysroot（glibc 2.41）、上游 PGO profile。
产物需满足 `GLIBC <= 2.41`，否则在 Debian 13 设备上无法加载。

关键参数：

```
-march=armv8-a -moutline-atomics   # A53 只有 ARMv8.0，不能有 LSE 指令
-fno-math-errno                    # 避免 sqrtf 等绑定到 GLIBC_2.43
-static-libstdc++ -static-libgcc
```

## 上游关键结论

- 2026-11-29 上游发布 2127.1（2127 分支的稳定性/性能修复版）；2126.2 → 2127.1 共 176 个提交、1441 个文件，2127.0 会清空已有着色器缓存，首次运行需重新预热
- 2127.0 起上游许可证改为 **GPLv3+**；本仓库的 2127.1 补丁和构建按 GPLv3+ 分发。`src/citra_qt/osd_overlay.*` 已同步到 GPLv3+ 头
- 2127.1 在 NGP45HT 上关闭 OSD 时曾触发 libmali SIGSEGV（frame limiter pause/resume 路径）；修复版 2127.1 的 OSD 菜单不暂停帧推进，菜单期间用 `EVIOCGRAB` 独占手柄，关闭/退出时释放。2126.2 性能构建不受影响，仍保留菜单暂停。
- 2127.1 的 Vulkan 路径在 NGP45HT/Mali-G52 上暂不稳定：Mario Kart 7 清空 Vulkan 缓存后重建管线仍 SIGSEGV；该游戏已改为使用全局 OpenGL。需要 Vulkan 性能时回滚 2126.2 性能版备份。官方 aarch64 包不能用：ARMv8.1/LSE 指令在 A53 上 SIGILL
- 核心沿用 clang + PGO；LTO 在 PGO 之上没有额外收益且需要 lld，因此核心保持 `ENABLE_LTO=OFF`；Qt 独立端单独启用 GCC LTO
- `ENABLE_OPENGL=ON` + `-DUSING_GLES`，否则 RetroArch 的 gl 驱动起不来
- 存档走 zstd 流式（patch 012），加载不预问尺寸（RetroArch patch 0024），否则每次读档先序列化整个 292 MB 状态
- 纹理上传环从 512 MiB 降到 128 MiB（patch 028），Mali 驱动不可换出，省 345 MB
