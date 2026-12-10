# 移植现状（2026-12-09）

设备：主线 Qt 前端已在 **NGP45HT**（4.3 英寸 1024×768，RK3562，Debian 13 trixie，glibc 2.41，Mali G52）实机验证；早期功能验证在 AISLPC AIS 上完成。**2026-12-09 起主线 Qt 前端是 azahar-rf experimental `9399f2793` 候选（见 E 节）**；2127.1 与 2126.2 性能版为历史/回退构建，libretro 核心仍为 2126.2、暂缓。`/home/ark/.config/.DEVICE` 仍保留旧的 `RG52MINI` 值，设备树型号为 `NGP45HT`。

## A. libretro 核心（暂缓）

来源：`azahar-emu/azahar` 2126.2 + `rk3566_core_builds` 的 31 个补丁（000–029、034），无 PGO。

| 项 | 结果 |
|---|---|
| 交叉编译 | 成功，AArch64，47 MB（strip 后） |
| 依赖 | 仅 libc / libm / ld-linux（libstdc++ 静态） |
| glibc 上限 | 2.38 ✅ |
| 设备加载 | 成功，`Using HW render, vulkan driver forced.` |
| 设备运行 | `SET_GEOMETRY 1280x640` → 1.34 s 后 `Unhandled SIGSEGV` |

崩溃点紧接 NWM 初始化之后，与上游已知的“SIGTERM 退出崩溃”不是同一处。按用户选择暂缓，不在本轮继续排查。后续可选方向：

1. 按上游配方重编：trixie clang-19 + PGO（`scripts/ns-chroot.sh` 的 `NS_XTOOL=1` 环境已验证）。
2. 对 31 个补丁二分。
3. 比对 mamaich 的 `azahar_libretro.so` 与本项目构建参数。

## B. Qt 前端（当前可用路径）

| 项 | 结果 |
|---|---|
| 版本 | Azahar 2127.1（tag `b354888`），2026-12-07 从 2126.2 升级 |
| 交叉编译 | trixie chroot，aarch64 gcc 14.2 + arm64 Qt 6.8.2 + LTO（`-flto=auto`），`ENABLE_FFMPEG=OFF`，成功 |
| 产物 | `azahar-qt`，37 MB PIE，GLIBC 上限 2.38 |
| SHA256 | `e823ab0867c2c7cb6e1bfd07018e1d8bdbd9305abcc1ea438f63418b567efc12` |
| 运行包 | `azahar-qt-bundle-2127.1.tar.zst`，58 MB（解压 151 MB），108 个库、12 个 Qt 插件 |
| 运行包 SHA256 | `192d0d9263f5832be7f2304261e27654cb8e3a419a6d38b7a826a342858f0631` |
| qemu 验证 | glibc 2.41 下 `ldd` 零缺项；三个平台插件可加载 |
| 设备启动 | 经 `azahar.sh azahar-qt` 启动《马里奥赛车7 汉化版》，内部日志版本 `b354888`，OpenGL ES 3.2 / Mali-G52，DSP/存档初始化；约 95 秒后实体 Select+Start 退出，ES/音频恢复 |
| 显示 | NGP45HT 4.3 英寸 1024×768，Wayland + Weston kiosk |
| 渲染 | OpenGL ES 3.2，ARM / Mali-G52；Vulkan（libmali / malisx2 ICD）可选 |
| 图形接口 | OSD 视频页「图形接口」可切 OpenGL / Vulkan（全局配置，重启游戏生效）；Vulkan 经 `/opt/vita3k/wsi` 隐式 WSI 层实机进游戏，OSD 反复开关、翻页正常；另有「Vulkan 驱动」可在 libmali / malisx2 间切换（malisx2 0.6.1 时跑通进游戏与 OSD 操作，现为 0.7.0）；历史默认 OpenGL + libmali，主线候选用每游戏 Vulkan + malisx2 0.7.0 |
| 声音 | ALSA PCM `RUNNING`，`Playback Path=SPK` |
| OSD | 原生 Wayland 子表面叠在 GL 画面上，界面支持简体中文 / English（系统页切换，写入 `osd.ini` 持久化）；hotkey（M 键）+ X 反复开关、Select + Start 退出、方向高亮跟手、游戏画面不闪；L1/R1（及 X/Y）切换 主菜单/视频/音频/系统/操作说明 页；Video 页含可视化自定义布局编辑器、「模拟速度」百分比（25% / 50% / 100%（原生）/ 不限速）和「显示帧率」开关（关闭菜单后右上角 FPS 角标，500 ms 刷新）；自动菜单操作触发读档并成功恢复；Exit 确认后结束独立会话并恢复 ES |
| 自定义布局 | 编辑器可拖动/缩放 TOP/BOTTOM 双屏矩形：D-pad 或摇杆移动、L1/R1 调宽、X/Y 调高、A 切屏、Start 重置、B 保存；布局为全局一套，B 时写入 `[Layout] custom_*` 并即时应用；画布超出 1024×768 时自动等比缩放居中，双屏完整显示 |
| 自定义背景 | Video 页「背景图片」从 `share/azahar-emu/backgrounds/` 发现 png/jpg/jpeg/webp/bmp，即时生效并持久化到 `config/azahar-emu/osd.ini`；OpenGL 渲染器在双屏之下绘制全屏背景并等比裁剪，实机帧缓冲回读四角像素与测试图一致 |
| 槽位 1 存档 | 原始约 309 MB，压缩约 20 MB，保存约 16.9 秒，峰值约 800 MB |
| 槽位 1 读档 | 约 12.9 秒，峰值约 738 MB，`Load completed`，无临时文件残留 |
| 手柄 GUID | `1900a4dd726b333536322d6a6f797300`，SDL 确认 `controller=true` |
| 旧退出 | Select+Start 成功终止 Azahar |
| 恢复 | ES、killer_daemon、ogage 均 `active`；Weston/Azahar 无遗留；音频仍为 `SPK` |
| ES 配置 | 已安装 `/usr/local/bin/azahar.sh`，活动配置及 `.sd1/.sd2/.dual` 三个模板均保留 retroarch/azahar 并新增 azahar-qt；核心与 Qt 两条分支都复用原解密包装 |

> **2127.1 升级说明（2026-12-07）**：上游 2126.2 → 2127.1 共 176 个提交、1441 个文件；2127.0 是大版本（FastInterp、ROM Bundle `.bcxi/.bcci/.bcia`、实验性 MSAA、免费相机、延迟优化），并把许可证改为 **GPLv3+**；2127.1 修复了 surface recycling 性能回退、Vulkan Skip Duplicate Frames、Anime4K Vulkan 和触屏幻影输入等问题。2127.0 会清空旧着色器缓存，首次运行需要重新预热。本项目的三个 Qt 补丁已按 2127.1 重生成到 `patches/qt/2127.1/`，2126.2 原补丁保留在 `patches/qt/2126.2/`，三方合并只有 `citra_qt.h` 的 `<set>`/`<string>` include 冲突；关闭了 2127.1 默认开启的 `ENABLE_FFMPEG`（设备不用影片播放）。本次实机覆盖启动、OpenGL 渲染、DSP/音频和实体退出键；OSD、布局编辑器、背景、流式存档沿用 2126.2 的实机结果，2127.1 尚未逐项复测。**2126.2 的 31 个核心/渲染性能补丁仍保留在 `patches/core/`，但基于 2126.2，无法直接套到 2127.1（000 在 dynarmic 上即失败），所以 2127.1 默认路径不启用性能栈；需要原性能构建时用 `AZAHAR_TAG=2126.2 AZAHAR_CORE_PATCHES=1`（建议干净源码树）。** NGP45HT 上另有独立的 `/opt/azahar-rf`（azahar-rf experimental `9399f27`），本次未改动。

> **OSD 关闭闪退修复（2026-12-07）**：2127.1 上打开菜单再关闭时，恢复 frame limiter 会让 Mali 驱动 SIGSEGV（systemd 139，core 落在 `libmali-bifrost-g52-g29p1.so` 的 shader/blend 生成区域，PC 每次相同）。2126.2 同一 OSD 代码没有这个问题。修复版 2127.1 **不再 emit `pauseRequested`/`resumeRequested`**：菜单叠加在继续运行的游戏上，打开菜单时用 `EVIOCGRAB` 独占手柄，关闭/退出时释放；OSD 表面保留，不再在关闭时 hide。调试版连续 3 次开关 OSD 稳定，生产二进制 `e823ab08…` 已部署；2126.2 性能构建仍保留暂停行为。

> **Vulkan 现状（2026-12-07，NGP45HT/Mali-G52）**：Mario Kart 7 的每游戏 Vulkan（`graphics_api=2`）在清空 `shaders/vulkan` 后重建管线仍 SIGSEGV（清除缓存/Continue 无效）；2127.1 的 Vulkan 路径在这台 Mali 上暂不稳定。已把该游戏每游戏覆盖改为 `graphics_api\use_global=true`（全局 OpenGL），OpenGL 加载现有缓存后 50 秒以上稳定；Vulkan 缓存备份在 `/home/ark/azahar-vulkan-cache-20261207*`。需要 Vulkan 性能时回滚 2126.2 性能版备份。

关键实现：

- `device/azahar-qt.sh` 通过 transient systemd service 停 ES、起 `/opt/vita3k/weston`，再以 `ark` 运行 Azahar。
- Vulkan 驱动选择：OSD 视频页「Vulkan 驱动」写 `config/azahar-emu/osd.ini` 的 `[vulkan] driver`（`libmali` / `malisx2`，与背景图片共用该文件）。启动器读取后仅在 malisx2 时注入 `VK_DRIVER_FILES`，优先 `/opt/malisx2-0.6.1/malisx2.json`、其次 `/opt/malisx2/malisx2.json`，都缺失则回退系统 ICD 并告警；libmali 不设该变量，走 `/usr/share/vulkan/icd.d/rk_vk.json`。未安装 malisx2 时该行只显示「仅 libmali」。设备现装 malisx2 **0.7.0**（`/opt/malisx2/libvulkan_malisx2.so` SHA256 `da775a58…`，driverInfo `v1.r44p1-malisx2.0.7.0.s20012a6ffd44`，Mali-G52 上报 apiVersion 1.1.368，与 0.6.2 相同）；`/opt/malisx2-0.6.1` 已不存在，0.6.2 备份在 `/home/ark/malisx2-0.6.2-backup-20261209`。0.6.1（Vulkan 1.1）曾用于验证驱动切换。
- 图形接口切换：核心设置 `Settings::values.graphics_api`（Software=0 / OpenGL=1 / Vulkan=2）。OSD 写全局 `qt-config.ini` 时必须同时写 `graphics_api\default=false`，否则 `default=true` 会在加载时强制回默认值；每游戏覆盖走 `graphics_api\use_global`。启动器不再固定 OpenGL，只负责注入 Vulkan 运行环境：libvulkan + 默认 ICD `rk_vk.json`（libmali G52，可用上述「Vulkan 驱动」覆盖）和 `VK_ADD_IMPLICIT_LAYER_PATH=/opt/vita3k/wsi`（vita3k 的 WSI 是隐式层，`VK_LAYER_PATH` 枚举不到）。`GetVulkanPhysicalDevices()` 在查询前后保存/恢复 Vulkan-Hpp 默认 dispatcher，否则 headless `Vulkan::Instance` 会改写全局 dispatcher，之后 `Swapchain::SetPresentMode` 崩溃。
- Qt 6.8 Wayland 的 OSD 重开：全屏 WSI 子表面遮挡主窗口后，Weston 不再回主窗口的 frame callback；Qt 6.8 100 ms 超时后把主窗口置为 inexposed（`QWaylandWindow::isExposed()` 对子表面取父窗口状态），之后 OSD 子表面 `show()` 不再收到 expose，表现为 Vulkan 下 OSD 只有第一次打开能上屏。启动器设置 `QT_WAYLAND_FRAME_CALLBACK_TIMEOUT=0` 禁用该超时，Vulkan / OpenGL 各连续 3 轮开关与翻页均正常。
- dArkOS4RK3562 的 `azahar.sh` 在 ES 的 Qt 分支复用 `azahar-dec.sh`，并把 `AZAHAR_USER_DIR` 指向 Qt 的 `share/azahar-emu`，避免解密包装把 NAND/SDMC 写到 RetroArch 目录；核心分支解密后通过 `AZAHAR_MODE=core` 回到 `azahar.sh` 启动 RetroArch。
- 数据目录为 `share/azahar-emu`，配置为 `config/azahar-emu/qt-config.ini`，内部日志为 `share/azahar-emu/log/azahar_log.txt`。
- `src/citra_qt/osd_overlay.*` 实现透明游戏内 OSD：简体中文 / English 双语界面、hotkey（M 键，BTN_MODE）+ X 开关、Select + Start 退出（菜单开着时短按 Select 仍关闭）、存档/读档、视频/音频/系统设置、可视化布局编辑器、每游戏覆盖和确认页。
- 界面语言：系统页「界面语言」（中文 / English）即时重建全部页面与提示，写入 `osd.ini` 的 `[ui] language`（`zh` / `en`，默认中文）；进程启动时读取，因此重启游戏后保持。文案集中在 `Tr(中文, English)` 辅助函数，覆盖菜单、页签、横幅提示、布局编辑器和底部按键提示。
- 帧率显示：Video 页「显示帧率」写 `osd.ini` 的 `[ui] show_fps`（默认关闭）。开启后 OSD 子表面保持可见，`PollInput` 每 500 ms 重绘右上角圆角角标；帧率取 `Core::System::GetInstance().GetLastPerfStats().game_fps`（主窗口每秒 `GetAndResetPerfStats` 写入，`GetLastPerfStats` 非破坏性读取），无效时显示 `-- FPS`。菜单打开（暂停）时不绘制角标，返回游戏由 `FinishResume` 保持角标；长按退出和退出确认后设置 `m_exiting`，避免角标在退出过程中重新出现。列表行高与可见行数统一由 `ListRowHeight()` / `ListVisibleRows()` 计算，修复视频页第 10 项起选中行不滚动、被底部提示栏遮挡的问题。
- 模拟速度：Video 页「模拟速度」按原生速度百分比写入 `frame_limit`（25% / 50% / 100%（原生）/ 不限速）。旧版把该百分比误标成 FPS，选「30 FPS」实际是 30% 速度，60 FPS 游戏只剩 18 FPS；已改为百分比选项。每游戏覆盖保存已实机验证（50% → 100% 均正确写入 `custom/0004000000137E00.ini`）；Vulkan + 100% 下文件选择画面实测 58 FPS。
- OSD 菜单输入直读内核 evdev（按名称定位 `rk3562-joystick`，独立线程非阻塞 `read` 解析事件，原子缓存按键/摇杆按下计数，16 ms 轮询补放未处理的按下），不经过 SDL，也不消费核心输入。2126.2 通过 frame limiter 暂停/恢复，不停止 `EmuThread`；2127.1 为规避 Mali resume 崩溃，菜单**不暂停帧推进**，打开期间 `EVIOCGRAB` 独占手柄，关闭/退出释放。游戏本身输入仍走 SDL。
- 布局编辑器按 4:3 预览和网格绘制，蓝色 TOP / 琥珀色 BOTTOM；步长 10 px，最小 80×60，上限 2048，摇杆连续触发 90 ms。自定义坐标构成虚拟画布，`Layout::CustomFrameLayout` 按窗口等比缩放并居中（截图/录像路径传画布尺寸，保持 1:1），编辑器同步显示「缩放 N%」。进入时将 `layout_option` 切到 Custom(6)，保存时 `QtConfig::SaveCustomLayoutValues()` 写全局 `custom_*`，不走每游戏覆盖。
- 自定义背景由 Qt 前端用 `QImage` 解码（RGBX8888，超过 2048 先缩放），经 `RendererBase::SetBackgroundImage` 线程安全地交给 OpenGL 渲染器；`RendererOpenGL::DrawBackground` 在 `DrawScreens` 清屏后、双屏之前上传纹理并绘制全屏四边形，等比裁剪填满窗口。核心没有图像解码器，因此解码放在前端；Vulkan 后端暂不实现。选择结果写入独立的 `config/azahar-emu/osd.ini`，不参与核心设置，也不随每游戏覆盖保存。
- OSD 使用 `WA_NativeWindow` + `WA_DontCreateNativeAncestors` 成为原生 Wayland 子表面。普通子 QWidget 在同级原生 `OpenGLRenderWidget` 存在时首次能画、之后收不到 `paintEvent`，这是“高亮不动”的真正原因；改用原生子表面后每次仅 `repaint()`，避免重建成闪烁。
- 翻页：L1 / X 上一页，R1 / Y 下一页（Main、Video、Audio、System、Controls 循环）。
- 每游戏设置为 `config/azahar-emu/custom/<TitleID>.ini`；启用时不写全局配置。
- `src/core/savestate.cpp` 和 `src/common/zstd_compression.*` 改为流式序列化、Zstandard 压缩/解压和原子替换，解决 RK3562 存档 OOM。
- 完整 evemu 能力记录包含标准手柄键码和 Trigger Happy 键码；D-pad raw index 已从旧的 13–16 修正为 26–29。ABXY 保持设备约定的 A=Linux 305、B=Linux 304。
- 构建脚本按版本选择补丁：2127.1 默认打 `patches/qt/2127.1/` 的 wayland-gles、流式存档、OSD；2126.2 性能模式（`AZAHAR_CORE_PATCHES=1`）先打 `patches/core/` 的 31 个补丁，再打 `patches/qt/2126.2/` 的 wayland/OSD/Mii，并跑 `scripts/fix-gcc-compat.py`。源码树默认 `~/darkos-build/src/azahar-2127.1`，构建固定 `ENABLE_FFMPEG=OFF`。
- 临时 SDL 识别日志、SDL pump 心跳诊断、自动读档诊断代码和虚拟手柄均已移除；OSD 的逐键日志、心跳、绘制日志和 2 秒 fd 重开也已移除。设备 `instant_debug_log` 已恢复 false，`run.sh` 为仓库干净启动器。

剩余项：

- 实体手柄 ABXY 方位、手感、方向键、摇杆和扳机仍需人工确认。OSD 的 hotkey + X 开关、Select + Start 退出、方向/摇杆高亮跟手、L1/R1 翻页、画面不闪、自定义布局编辑器已实机确认；FPS 角标的开关、500 ms 刷新、重启保持、关闭消失与英文文案已实机确认。
- OSD 其他设置保存（模拟速度已验证）、每游戏覆盖删除/重建、Restart 确认需继续实机验证。
- 实际听感未验证，只有 PCM 与输出路径证据。
- Vulkan 长时间运行性能与稳定性：关卡内偶发 0 FPS 卡顿，正在定位（见下节）。
- ES 前端的选择界面与实际按键导航需在掌机上人工确认；命令入口和设备侧返回 ES 链路单独验证。

流程、部署和完整验证记录见 [qt-frontend.md](qt-frontend.md)。

## 关卡内偶发 0 FPS 卡顿（排查中）

- 现象：Vulkan（libmali，Vulkan 1.3.303）进入 W1-2 后偶发游戏帧计数归零约 1 秒。`game_fps` 只在 `GPU::SetBufferSwap` 计数（`EndGameFrame`），说明是仿真侧停帧，不是显示/角标刷新问题。关卡内约 36 FPS，EmuThread 接近 100% 单核；温度约 79 °C（CPU 85 °C 才触发降频），MemAvailable 约 330 MB，SD 无持续读写，暂未发现 OOM、热降频或 IO 常驻。
- 线程级监控：100 ms 遍历全部线程的版本自身占约 27% CPU，已弃用；改为 250 ms 只采样 EmuThread / VulkanWorker / VulkanPresent / FSUSER_Worker / mali-cmar 等关键线程。首轮未捕获 ≥0.4 s 的 EmuThread 停顿，仍需在实机游玩时继续观察。
- 着色器缓存文件在游玩过程中持续追加（21:40、21:43、21:45），说明仍在不断遇到新着色器；`async_shader_compilation` 原为关闭，新管线首次出现时会在渲染队列里同步 `WaitDone()`，是首要嫌疑。已把 `custom/0004000000137E00.ini` 覆盖为 `async_shader_compilation=true`（`use_global=false`），**需退出重进游戏生效**，待实机验证。
- 启动日志有 QtWayland 警告「Non-blocking swap buffers not supported… may also cause the event loop to freeze」；FPS 角标每 500 ms 重绘子表面，是否与卡顿相关，可用关闭 `show_fps` 对比。
- （历史）当时会话实际为 libmali，`osd.ini` 已设 `malisx2`，下次启动才切换。现已固定 malisx2 0.7.0；验证卡顿时应固定驱动，避免混淆变量。

## 经过的弯路

- **WSL + Ubuntu 交叉工具链**：链接时 `-lm` 命中 Ubuntu 的 libm（2.43），产物 glibc 上限 2.43，设备无法加载。改为同一 trixie 发行版内编译后消失。
- **WSL root chroot**：改为免 root 的用户命名空间 chroot，避免 WSL 重启丢挂载。
- **SDL 没有音频后端**：未安装 `libasound2-dev:arm64` 时，SDL 会静默编成没有音频后端的版本；构建依赖已补上。
- **Qt Multimedia ffmpeg 后端**：会拉入整套解码库，多约 95 MB；只服务摄像头，故不带。
- **桌面 OpenGL 初始失败**：Qt 可能先报告 0 个桌面 OpenGL 配置，再回退 GLES 3.2；实机可正常创建 surface，不是黑屏原因。
- **Linux 304 被误认为 A**：设备映射下它是 SDL B；真正的 A 是 Linux 305。
- **GUID 误判**：vendor/product 为 0 不代表 GUID 以 0 开头；设备 bus 为 0x19，名称 CRC 为 `a4dd`，正确 GUID 保持 `1900a4dd...`。
- **按键能力表不完整**：只看 `BTN_TRIGGER_HAPPY*` 会漏掉标准手柄键码，导致 D-pad raw index 错为 13–16；完整记录显示标准键码在前，应为 26–29。
- **存档 OOM**：完整状态先进入内存字符串再压缩，峰值约 1.4 GB；改为文件流式处理，峰值降到约 800 MB。
- **core 直接依赖 zstd 头文件**：core 没有该 include/link 边界；流式实现移到 `common/zstd_compression.*`。
- **诊断日志看似缺失**：Info 日志默认缓冲，SIGKILL 会丢失；调试时临时开启即时日志，正式版已恢复。
- **查看错日志文件**：Qt stderr 在 `logs/azahar-qt.log`，Azahar 内部日志在 `share/azahar-emu/log/azahar_log.txt`。
- **OSD 按键偶发失灵**：现象是 Select 第一次能弹菜单、之后弹不出。逐层排查证明 OSD 逻辑/定时器正常、内核 evdev 始终投递按键、无进程独占手柄、设备无 runtime PM；根因是 SDL 手柄轮询间歇停摆（实测停过约 7 分钟，`raw_select` 恒 false、摇杆恒 0，按键后才恢复），且四次受控复现均未再触发，难以定点根除。改为 OSD 菜单直读 evdev 绕开 SDL，菜单按键不再受 SDL 停摆影响。
- **OSD 高亮不动被误判为输入丢失**：evdev 日志显示按键到达且 `MoveSelection` 已执行，但选择从 0 变到 3 时没有任何 `paintEvent`。真正原因是普通子 QWidget 被同级的原生 `OpenGLRenderWidget` 遮挡，首次绘制后不再收到绘制事件。改为 `WA_NativeWindow` 原生 Wayland 子表面后解决。
- **原生 OSD 初期切页/移动时画面闪**：每次移动都 `hide(); show();` 会重建 Wayland 子表面并扰动 GL 画面；只保留 `repaint()` 后高亮跟手且画面稳定。
- **OSD 多次连按只算一次**：OSD 早期从不读 evdev，内核每客户端 64 事件队列填满后开始丢事件并停止更新该客户端的按键状态，导致连按丢失（右×3 只走 1 步、R1 完全丢失）。改为独立线程持续读取并直接解析事件后恢复。
- **绘制卡顿仍会丢键**：主线程 QPainter 绘制期间到达的按键，若只靠瞬时状态轮询会被漏掉（同一按键按两次只触发一次）。改为在读取线程累计按下次数（EV_KEY value=1），16 ms 轮询时补放未处理的次数（上限 8），连按逐次生效。
- **重置布局后仍需确认保存**：Start 只恢复默认矩形，不会自动落盘；需再按 B 保存，否则退出后仍是旧布局。
- **自定义布局超出屏幕被裁切**：`custom_*` 原先按窗口像素 1:1 摆放，画布 1710×1270 在 1024×768 上只有左上角可见。改为 `Layout::CustomFrameLayout` 把整块画布等比缩放并居中铺进窗口，编辑器显示实际缩放百分比；截图/录像仍按画布原尺寸输出。
- **背景图片验证读到全零像素**：在 `RenderToMailbox` 里用 `glReadPixels` 回读时只绑定了 draw framebuffer，读到的是默认帧缓冲。临时把 `state.draw.read_framebuffer` 指向 mailbox 纹理后，四角像素与测试图一致；该诊断代码已移除。
- **OSD「帧率上限」把百分比误标为 FPS**：`frame_limit` 是原生速度百分比（`sleep_scale = frame_limit / 100`），旧选项却写成 30/60/100/120/144/200 FPS。选「30 FPS」实际把游戏限到 30% 速度，60 FPS 游戏只剩 18 FPS，被误判为设备性能不足。改为「模拟速度」的 25% / 50% / 100%（原生）/ 不限速。

## D. Qt 前端 + 性能补丁（2026-11-28，2126.2）

> 本节描述 2126.2 的 31 个核心/渲染性能补丁栈。2127.1 主线默认不启用这套补丁（不兼容）；需要性能栈时用 `AZAHAR_TAG=2126.2 AZAHAR_CORE_PATCHES=1` 在干净 2126.2 源码树上构建。

裸 2126.2 的 Qt 前端只有 24-30 fps 的手感，和 RA + 核心差距明显。原因是两边不是同一份代码：
核心版的 31 个补丁全在 `src/video_core/` 和 `src/core/`，与前端无关。

补丁顺序（`scripts/build-azahar-qt.sh` 已固化）：

```
patches/core/azahar-patch-000 … 034   31 个，000 是 128 文件的基座，必须最先
patches/qt/2126.2/azahar-qt-wayland-gles.patch
patches/qt/2126.2/azahar-qt-osd.patch
patches/qt/2126.2/azahar-qt-mii-no-applets.patch
scripts/fix-gcc-compat.py              gcc 比 clang 严格的三处等价改写
```

`azahar-qt-streaming-savestate.patch` 与核心 012 重复，打核心时已覆盖，不再单独打。

产物：38,097,200 B，GLIBC 2.38，`OsdOverlay` 符号 30 个。

### 手感问题不是帧率

帧率数字上去了仍然发滞，两个原因：

1. **GPU 一直在 300 MHz**：`simple_ondemand` 升频滞后，帧时间忽长忽短。
   `run.sh` 的 `set_governors` 会写 `performance`，但实测被其它服务改回，启动前需再确认一次。
2. **不限帧**：`frame_limit=0` 配 `async_presentation` 让帧间隔不齐。60 Hz 面板上补默认 100。

两项修好后手感正常。

## E. azahar-rf experimental 9399f2793 候选（2026-12-09，当前主线）

`rfandango/azahar-rf` 的 `experimental` 分支比 2127.1 多 136 个提交（帧节奏/卡顿跟踪、后台管线、per-screen/半分辨率 target、纹理与显存流量、surface recycling、skip duplicate frames、命令列表复用等），但它在 NGP45HT 的 libmali Vulkan 上会 SIGSEGV。**基线不是上游 master**：`experimental` = 上游 `11eceda5`（2026-11-12）+ 136 个 RF 提交，头提交 `9399f27933`（tag/release `9399f2793`，2026-12-06；`9399f27` 只是它的 7 位缩写）；上游 master 现为 `56bf53da`（2026-12-08），这些 RF 提交尚未合并（`compare/master...9399f27933` 为 diverged，ahead 136）。向前移植的做法：

- 基线：`rfandango/azahar-rf` experimental@`9399f2793`（= 上游 `11eceda5` + 136 个 RF 提交；azahar-rf release `9399f2793` 就是这个提交）
- 叠加：`patches/azahar-rf-gcc.patch`、`patches/azahar-rf-mali.patch`、`patches/core/azahar-patch-034-no-null-descriptors-on-arm.patch`、`patches/rf-fwd/azahar-rf-fwd-mali-vulkan.patch`（019 framebuffer 延迟销毁 + 028 上传环 128 MiB）、`patches/azahar-rf-darkos.patch`（Qt/GLES/流式存档/OSD）
- 不移植：`000`（GammaOS 128 文件基座）与依赖它的 `015/018/020`；`010/021/023/024/026/005` 已被上游吸收；`011/016/027` 是 libretro 专用；`012` 由我们的流式存档替代；`025/029` 上游已实现
- 基线自带的提速（release `9399f2793` 相对上一版 `8fc2a9ac5` 的 21 个提交，全部已在候选里）：`2ac1ae82` + dynarmic 子模块 `4eddc54c→2522a8b0`（`a32_direct_translator.cpp` 循环回跳内联）让 recompiled 的内存拷贝/填充/扫描循环周期数大核约 −40%、小核约 −15%（RK3562 是 4×A53 小核，属小核档）；`414db592` 仿真线程按任意时钟切片/自切换/锁移交（`GetTicksRemaining` 改用 `GetInstructionTicksLeft()`、`jit->Run()` 返回 halt 位）让仿真线程工作量 −15~21%（官方骁龙 865 数据）；`c85ba08a` + `950b0c5a` per-screen scale / half-scale target（MM3D 下屏不再按一半分辨率绘制、帧 GPU 时间约减半）；`7998f6ed` + `01064e25` 16:9 不再挤压下屏绘制；`2af594c4` Vulkan texture pack 纹理不再变黑。Android 专属、Qt 侧用不到：`bundled_mods` 的 60/120 FPS 与 16:9 add-on（SM3DL `0004000000053F00`、MM3D `0004000000125500`、MK7 美版 Rev 1 `0004000000030800`，我们的汉化版是 `000400000008B400`）、内置 Turnip v51、NCE 沙箱（`9399f279`）、`3804680e` Game Card Read Timing 的设置界面。升级后每个游戏要重建一次着色器
- 构建：`scripts/build-azahar-rf-fwd.sh`（产物 `out/azahar-rf-fwd-arm64-9399f27`，SHA256 `1449ee8aa04ffa4a6fcded3af7b4d8364c7bf1a7be41103b148a76d5e7fbcc13`，39 MB，GLIBC 2.38，NEEDED 与主线一致）
- 实机（2026-12-09，malisx2 0.6.2）：8 分 46 秒无崩溃，FPS 与 2126.2 性能版持平或更高；平均 CPU 111.5%、峰值 RSS 1.16 GB、最高温度 77.4°C（2126.2 性能版 87.5–94.5% / 0.89–1.25 GB / 61.7°C）
- 实机（2026-12-09，malisx2 **0.7.0**）：升级驱动并清空管线缓存后《马里奥赛车7》约 58.8 FPS（`ReportGpuTime` 300 VBlanks/5.1 s）、GPU 25% 占用、4.33 ms/VBlank；约 3 分钟内 RSS 995→1007 MB 平稳、温度 61–62°C、进程 CPU 约 46%，无崩溃
- libmali 也能稳定运行；**切换 Vulkan 驱动或升级 malisx2 后必须清 `shaders/vulkan/pipeline/*.bin`**，否则会 SIGSEGV（2026-12-09 的两次崩溃都是混用缓存导致）
- 设备 `/opt/azahar/azahar-qt` 是该候选的重建版（SHA `83fcaedf…`，2026-12-10，OSD 按键改为 hotkey + X / Select + Start、重启后不全屏与超级机器人大战BX 栈溢出两项修复；此前为 `741383e9…`/`036a9c3b…`，设备备份 `/home/ark/azahar-qt-741383e9-backup-20261210`、`/home/ark/azahar-qt-1449ee8a-backup-20261209`）。设备上的 2126.2/2127.1 副本已清理，回退靠宿主产物：2126.2 性能版在 dArkOS4RK3562 工作区 `rootfs/opt/azahar/azahar-qt`（SHA `5b3511…`，也可用 `AZAHAR_TAG=2126.2 AZAHAR_CORE_PATCHES=1` 重编），2127.1 修复版在宿主 `~/darkos-build/out/azahar-qt-arm64-2127.1`（`e823ab08…`），候选在 `~/darkos-build/out/azahar-rf-fwd-arm64-9399f27`
- OSD 按键（2026-12-10 实测）：hotkey（M 键 = BTN_MODE）+ X 打开/关闭菜单，Select 不再打开菜单，Select + Start 退出（长按 Select 退出已移除）。实测日志 `OSD opened` → `OSD resumed` 一次，退出时由 `killer_daemon` 先一步 SIGKILL（systemd status 137），ES 恢复
- 2026-12-10 两项修复：① **OSD 菜单里重新开始游戏后不全屏**——Weston kiosk shell 只在新窗口首次上屏时给全屏尺寸，之后客户端的 `set_fullscreen` 不生效（日志：`ShowFullscreen` 后窗口仍是 682×526）；`ShowFullscreen()` 现在在窗口已显示且尺寸不等于屏幕时先 `hide()` 再 `showFullScreen()` 重新上屏，`GRenderWindow::InitRenderTarget()` 同时把最小客户区钳制到屏幕尺寸并重排父布局；实测重启后 `Load complete: main 1024x768 fullscreen true`；② **超级机器人大战BX（`0004000000127900`）Vulkan 冷缓存约 38–85 秒 `*** stack smashing detected ***` → SIGABRT（status 134）**——core 回溯 `__stack_chk_fail` ← `PicaCore::RepeatDrawKey`，根因是 ARM64 着色器 JIT 的 CALL/EX2/LG2 压栈用了 `POST_INDEXED`（先写 `[SP]` 再减 SP）、`Compile_Return` 偏移 `SP+16` 与哨兵 `SP+8` 错位、`Compile_END` 未展开嵌套 CALL 帧；移植上游 `b6b716b9e4` 为 `patches/rf-fwd/azahar-rf-shader-jit-a64-call-ret.patch`。设备二进制 `76693c6d…`，冷缓存 Vulkan 跑 3 分钟无崩溃（malisx2 0.7.0 与 libmali 均曾复现，OpenGL/2126.2 不受影响）
- 设备 `/usr/local/bin/azahar.sh` 已无 `azahar-rf` 分支，RF 测试槽位已清理；测试时用 `/opt/azahar-rf/run.sh` 直接启动
- 遗留：9399f27 默认每 5 秒输出一次 `ReportGpuTime`（带每 draw/pass 计数），CPU/温度高于 2126.2 性能版；如需可加补丁关闭后复测
