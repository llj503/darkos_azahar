#!/usr/bin/env bash
# 交叉编译 azahar-rf 向前移植候选（rfandango/azahar-rf experimental@9399f2793）：
# RF experimental 头提交 9399f2793（上游 11eceda5 + 136 个 RF 提交，不是上游 master；
# 9399f27 是它的 7 位缩写）+ Qt/GLES/流式存档/OSD 补丁 + gcc/mali 修正
# + 仍需要的 Mali Vulkan 补丁（034 ARM null descriptors、019 framebuffer 延迟销毁、
# 028 上传环 128 MiB）。
# 与 build-azahar-rf.sh 的区别：后者只打 Qt 补丁，不带 Mali Vulkan 修复，libmali Vulkan 会崩。
#
# 用法：
#   build-azahar-rf-fwd.sh deps     # chroot 里加 arm64 架构并装依赖（幂等）
#   build-azahar-rf-fwd.sh build    # 取源码、打补丁、配置、全量编译、取产物
#   build-azahar-rf-fwd.sh resume   # 中断后续编
#   build-azahar-rf-fwd.sh collect  # 取产物并打印 GLIBC 上限与依赖
#
# 环境：DARKOS_BUILD、AZAHAR_RF_BRANCH、AZAHAR_RF_PIN、OUT_DIR、JOBS
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BASE="${DARKOS_BUILD:-$HOME/darkos-build}"
BRANCH="${AZAHAR_RF_BRANCH:-experimental}"
PIN="${AZAHAR_RF_PIN:-9399f27}"
SRC="$BASE/src/azahar-rf-fwd"
SRC_IN_CHROOT=/build-src/azahar-rf-fwd
OUT="${OUT_DIR:-$BASE/out}"
JOBS="${JOBS:-$(nproc)}"
LOG="$BASE/logs/build-rf-fwd.log"

DEPS="gcc-aarch64-linux-gnu g++-aarch64-linux-gnu pkg-config qt6-base-dev-tools \
	qt6-base-dev:arm64 qt6-base-private-dev:arm64 qt6-multimedia-dev:arm64 libqt6opengl6-dev \
	libgl-dev:arm64 libglx-dev:arm64 libopengl-dev:arm64 libegl-dev:arm64 libgles-dev:arm64 \
	libasound2-dev:arm64 libxext-dev:arm64"

# 在 chroot 内执行；输出同时写日志。
ns() {
	mkdir -p "$BASE/logs"
	"$ROOT/scripts/ns-chroot.sh" run amd64 "$@" 2>&1 | tee -a "$LOG"
	return "${PIPESTATUS[0]}"
}

deps() {
	export DARKOS_BUILD="$BASE" JOBS="$JOBS"
	ns bash -c 'export DEBIAN_FRONTEND=noninteractive
		dpkg --add-architecture arm64
		apt-get update -qq
		apt-get install -y -qq --no-install-recommends '"$DEPS"'
		aarch64-linux-gnu-g++ --version | head -1'
}

CMAKE_CMD='export PKG_CONFIG_LIBDIR=/usr/lib/aarch64-linux-gnu/pkgconfig:/usr/share/pkgconfig
	cmake .. -G Ninja \
	-DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
	-DCMAKE_LIBRARY_ARCHITECTURE=aarch64-linux-gnu \
	-DCMAKE_C_COMPILER=aarch64-linux-gnu-gcc -DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++ \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_PREFIX_PATH=/usr/lib/aarch64-linux-gnu/cmake \
	-DENABLE_QT=ON -DENABLE_LIBRETRO=OFF -DENABLE_SDL2=ON -DENABLE_OPENGL=ON \
	-DENABLE_QT_TRANSLATION=OFF -DENABLE_QT_UPDATE_CHECKER=OFF \
	-DENABLE_FFMPEG=OFF \
	-DENABLE_TESTS=OFF -DENABLE_LTO=ON -DCITRA_WARNINGS_AS_ERRORS=OFF \
	-DCMAKE_C_FLAGS="-DUSING_GLES -march=armv8-a -moutline-atomics -fno-math-errno" \
	-DCMAKE_CXX_FLAGS="-DUSING_GLES -march=armv8-a -moutline-atomics -fno-math-errno" \
	-DCMAKE_EXE_LINKER_FLAGS="-static-libstdc++ -static-libgcc"'

# 补丁顺序：gcc 兼容 → Mali GLSL → ARM null descriptors → framebuffer 延迟销毁/上传环 → Qt 补丁。
# 每一步用补丁留下的标记判断，已打过就跳过。
apply_patches() {
	local tree="$BASE/trixie-amd64$SRC_IN_CHROOT"
	if ! grep -Fq 'static_cast<u32>(instr.mad.address_register_index)' \
		"$tree/src/video_core/pica/pica_core.cpp"; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < "$ROOT/patches/azahar-rf-gcc.patch" || exit 1
	fi
	if ! grep -Fq 'vs_depth_scale' \
		"$tree/src/video_core/shader/generator/glsl_shader_gen.cpp"; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < "$ROOT/patches/azahar-rf-mali.patch" || exit 1
	fi
	if ! grep -Fq 'a sampled null descriptor faults the GPU' \
		"$tree/src/video_core/renderer_vulkan/vk_instance.cpp"; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < \
			"$ROOT/patches/core/azahar-patch-034-no-null-descriptors-on-arm.patch" || exit 1
	fi
	if ! grep -Fq 'RetireFramebuffer' \
		"$tree/src/video_core/renderer_vulkan/vk_texture_runtime.h"; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < \
			"$ROOT/patches/rf-fwd/azahar-rf-fwd-mali-vulkan.patch" || exit 1
	fi
	# ARM64 着色器 JIT 的 CALL/EX2/LG2 压栈用错索引、RET/END 偏移错位，会踩调用者栈
	# （超级机器人大战BX 的 stack smashing，上游 b6b716b9e4）
	if ! grep -Fq 'ADD(X29, SP, 0)' \
		"$tree/src/video_core/shader/shader_jit_a64_compiler.cpp"; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < \
			"$ROOT/patches/rf-fwd/azahar-rf-shader-jit-a64-call-ret.patch" || exit 1
	fi
	if [ ! -f "$tree/src/citra_qt/osd_overlay.cpp" ]; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < "$ROOT/patches/azahar-rf-darkos.patch" || exit 1
	fi
}

build() {
	deps
	mkdir -p "$BASE/src" "$OUT"
	if [ ! -d "$SRC/.git" ]; then
		git clone --recursive --depth=1 --shallow-submodules -b "$BRANCH" \
			https://github.com/rfandango/azahar-rf.git "$SRC"
	fi
	git -C "$SRC" fetch --depth=1 origin "$PIN" 2>/dev/null || true
	git -C "$SRC" checkout -q "$PIN" 2>/dev/null || true
	# 拷贝在宿主机上做：chroot 里看不到宿主机的路径
	if [ ! -d "$BASE/trixie-amd64$SRC_IN_CHROOT" ]; then
		mkdir -p "$BASE/trixie-amd64$(dirname "$SRC_IN_CHROOT")"
		cp -a "$SRC" "$BASE/trixie-amd64$SRC_IN_CHROOT"
	fi
	apply_patches
	export DARKOS_BUILD="$BASE" JOBS="$JOBS"
	ns bash -c "set -e; cd $SRC_IN_CHROOT; rm -rf build-qt; mkdir build-qt; cd build-qt
		$CMAKE_CMD > /tmp/cmake-fwd.log 2>&1 || { echo '== cmake 失败'; tail -40 /tmp/cmake-fwd.log; exit 1; }
		echo '== cmake ok'
		ninja -k 0 -j\$JOBS azahar > /tmp/ninja-fwd.log 2>&1 || { echo '== ninja 失败'; grep -E 'FAILED:|error:' /tmp/ninja-fwd.log | head -20; exit 1; }
		echo '== ninja ok'" || exit 1
	collect
}

resume() {
	export DARKOS_BUILD="$BASE" JOBS="$JOBS"
	ns bash -c "set -e; cd $SRC_IN_CHROOT/build-qt
		ninja -k 0 -j\$JOBS azahar > /tmp/ninja-fwd.log 2>&1 || { echo '== ninja 失败'; grep -E 'FAILED:|error:' /tmp/ninja-fwd.log | head -20; exit 1; }
		echo '== ninja ok'" || exit 1
	collect
}

collect() {
	local rel="$SRC_IN_CHROOT/build-qt/bin/Release/azahar" artifact
	artifact="$OUT/azahar-rf-fwd-arm64-$PIN"
	export DARKOS_BUILD="$BASE"
	"$ROOT/scripts/ns-chroot.sh" run amd64 aarch64-linux-gnu-strip -o "$rel.stripped" "$rel"
	cp "$BASE/trixie-amd64$rel.stripped" "$artifact"
	local glibc needed
	# 宿主机可能是中文 locale，readelf 的字段名会被翻译
	export LC_ALL=C
	glibc=$(readelf -V "$artifact" | grep -oE 'GLIBC_[0-9.]+' | sort -Vu | tail -1)
	needed=$(readelf -d "$artifact" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' ')
	{
		echo "产物: $artifact"
		ls -lh "$artifact"
		sha256sum "$artifact"
		readelf -h "$artifact" | grep -E 'Class|Machine|Type'
		echo "GLIBC 上限: $glibc（设备 2.41）"
		echo "NEEDED: $needed"
	} | tee -a "$LOG"
}

case "${1:-}" in
deps) deps ;;
build) build ;;
resume) resume ;;
collect) collect ;;
*)
	sed -n '2,13p' "$0" | sed -E 's/^# ?//' >&2
	exit 2
	;;
esac
