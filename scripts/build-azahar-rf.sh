#!/usr/bin/env bash
# 交叉编译 azahar-rf (rfandango/azahar-rf, experimental 分支) Qt 前端。
# 与 build-azahar-qt.sh 同一套 trixie-amd64 chroot + aarch64 交叉 gcc + arm64 Qt 6.8.2；
# 补丁改为面向 fork 的单一合并补丁 azahar-rf-darkos.patch（含 Wayland/GLES、
# 流式存档、OSD 三部分，已按 fork 的 experimental@9399f27 手工 rebase）。
#
# 用法：
#   build-azahar-rf.sh deps     # chroot 里加 arm64 架构并装依赖（幂等）
#   build-azahar-rf.sh build    # 取源码、配置、全量编译、取产物
#   build-azahar-rf.sh resume   # 中断后续编
#   build-azahar-rf.sh collect  # 取产物并打印 GLIBC 上限与依赖
#
# 环境：DARKOS_BUILD、AZAHAR_RF_BRANCH、OUT_DIR、JOBS
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BASE="${DARKOS_BUILD:-$HOME/darkos-build}"
BRANCH="${AZAHAR_RF_BRANCH:-experimental}"
SRC="$BASE/src/azahar-rf"
SRC_IN_CHROOT=/build-src/azahar-rf
OUT="${OUT_DIR:-$BASE/out}"
JOBS="${JOBS:-$(nproc)}"
LOG="$BASE/logs/build-rf.log"
PATCH="$ROOT/patches/azahar-rf-darkos.patch"

DEPS="gcc-aarch64-linux-gnu g++-aarch64-linux-gnu pkg-config qt6-base-dev-tools \
	qt6-base-dev:arm64 qt6-base-private-dev:arm64 qt6-multimedia-dev:arm64 libqt6opengl6-dev \
	libgl-dev:arm64 libglx-dev:arm64 libopengl-dev:arm64 libegl-dev:arm64 libgles-dev:arm64 \
	libasound2-dev:arm64 libxext-dev:arm64"

ns() {
	mkdir -p "$BASE/logs"
	"$ROOT/scripts/ns-chroot.sh" run amd64 "$@" 2>&1 | tee -a "$LOG"
	return "${PIPESTATUS[0]}"
}

tag() {
	git -C "$SRC" rev-parse --short=7 HEAD 2>/dev/null | sed 's/^/rf-/'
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

build() {
	deps
	mkdir -p "$BASE/src" "$OUT"
	if [ ! -d "$SRC/.git" ]; then
		git clone --recursive --depth=1 --shallow-submodules -b "$BRANCH" \
			https://github.com/rfandango/azahar-rf.git "$SRC"
	fi
	# 拷贝在宿主机上做：chroot 里看不到宿主机的路径
	if [ ! -d "$BASE/trixie-amd64$SRC_IN_CHROOT" ]; then
		mkdir -p "$BASE/trixie-amd64$(dirname "$SRC_IN_CHROOT")"
		cp -a "$SRC" "$BASE/trixie-amd64$SRC_IN_CHROOT"
	fi
	if [ ! -f "$BASE/trixie-amd64$SRC_IN_CHROOT/src/citra_qt/osd_overlay.cpp" ]; then
		ns patch -Np1 -d "$SRC_IN_CHROOT" < "$PATCH"
	fi
	export DARKOS_BUILD="$BASE" JOBS="$JOBS"
	ns bash -c "set -e; cd $SRC_IN_CHROOT; rm -rf build-qt; mkdir build-qt; cd build-qt
		$CMAKE_CMD > /tmp/cmake.log 2>&1 || { echo '== cmake 失败'; tail -40 /tmp/cmake.log; exit 1; }
		echo '== cmake ok'
		ninja -k 0 -j\$JOBS azahar > /tmp/ninja.log 2>&1 || { echo '== ninja 失败'; grep -E 'FAILED:|error:' /tmp/ninja.log | head -20; exit 1; }
		echo '== ninja ok'" || exit 1
	collect
}

resume() {
	export DARKOS_BUILD="$BASE" JOBS="$JOBS"
	ns bash -c "set -e; cd $SRC_IN_CHROOT/build-qt
		ninja -k 0 -j\$JOBS azahar > /tmp/ninja.log 2>&1 || { echo '== ninja 失败'; grep -E 'FAILED:|error:' /tmp/ninja.log | head -20; exit 1; }
		echo '== ninja ok'" || exit 1
	collect
}

collect() {
	local rel="$SRC_IN_CHROOT/build-qt/bin/Release/azahar" artifact
	artifact="$OUT/azahar-rf-arm64-$(tag)"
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
	sed -n '2,12p' "$0" | sed -E 's/^# ?//' >&2
	exit 2
	;;
esac
