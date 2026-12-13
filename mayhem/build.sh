#!/usr/bin/env bash
# mayhem/build.sh — builds FoundationDB's flow + fdbrpc libraries twice (plus fdbclient for the fuzz build) and the fuzz harnesses.
#   1. mayhem/build/fuzz: flow + fdbrpc with $SANITIZER_FLAGS + SanCov, linked into each harness
#      (libFuzzer binary /mayhem/<target> and run-once reproducer /mayhem/<target>-standalone).
#   2. mayhem/build/test: flow + fdbrpc + upstream's unit-test runners (flow_test, fdbrpc_test) with
#      the project's normal flags; mayhem/test.sh runs them.
# All dependencies are read from /opt/toolchains/deps (baked by mayhem/Dockerfile), so this re-runs
# offline. Both build dirs match upstream's `build/` .gitignore entry.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=}"
if [ -z "$MAYHEM_JOBS" ]; then
  # fdbclient/fdbrpc translation units take up to ~2.5 GB each under ASan+UBSan+SanCov; at -j$(nproc) a
  # 12 GB container runs out of memory. Cap the job count by available memory.
  # Inside a container /proc/meminfo shows the host, so also honour the cgroup memory limit.
  mem_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)
  for f in /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory/memory.limit_in_bytes; do
    lim=$(cat "$f" 2>/dev/null || true)
    case "$lim" in ''|max|*[!0-9]*) ;; *) [ $(( lim / 1024 )) -lt "$mem_kb" ] && mem_kb=$(( lim / 1024 )) ;; esac
  done
  by_mem=$(( mem_kb / 2621440 ))
  MAYHEM_JOBS=$(nproc)
  [ "$by_mem" -lt "$MAYHEM_JOBS" ] && MAYHEM_JOBS=$by_mem
  [ "$MAYHEM_JOBS" -ge 1 ] || MAYHEM_JOBS=1
fi
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export CC CXX

D=/opt/toolchains/deps
BOOST=$D/boost-1.89.0
cd "$SRC"

# Upstream's build always adds -gdwarf-4 (cmake/ConfigureCompiler.cmake) after CMAKE_CXX_FLAGS;
# appending -gdwarf-3 after <FLAGS> in the compile rule keeps the objects at DWARF 3 (§6.2 item 10).
# The fuzz build sets USE_AVX=OFF: with -mavx, flow/rte_memcpy.h replaces memcpy with deliberate unaligned
# 8-byte loads that halt UBSan (-fsanitize=alignment) on every input.
# The fuzz build also relaxes UBSan's `alignment` check only: the backup block format stores lengths at
# arbitrary offsets and fdbclient/BackupFileFormat.h:47 (StringRefReader::consume<T>) reads them with
# *(const T*), and fdbclient/Tuple.cpp:454 reads doubles the same way, so every real input would halt.
# ASan and the rest of UBSan still halt.
common_cmake=(
  -G Ninja
  -DBOOST_ROOT="$BOOST" -DCMAKE_PREFIX_PATH="$BOOST"
  -DFETCHCONTENT_SOURCE_DIR_FMT="$D/fmt-11.1.4/src"
  -DFETCHCONTENT_SOURCE_DIR_TOML11="$D/toml11-3.8.1/src"
  -DFETCHCONTENT_SOURCE_DIR_GOOGLEBENCHMARK="$D/googlebenchmark-1.6.0/src"
  -DFETCHCONTENT_FULLY_DISCONNECTED=ON
  -DUSE_LIBCXX=OFF -DUSE_JEMALLOC=OFF -DCOMPRESS_DEBUG_SYMBOLS=OFF -DFDB_MEMORY_TRACKER=OFF
  -DWITH_ROCKSDB=OFF -DWITH_GRPC=OFF -DBUILD_AWS_BACKUP=OFF -DWITH_CSHARP=OFF
  -DBUILD_JAVA_BINDING=OFF -DBUILD_GO_BINDING=OFF -DBUILD_SWIFT_BINDING=OFF -DBUILD_RUBY_BINDING=OFF
  -DBUILD_DOCUMENTATION=OFF
  -Wno-dev
)

# 1) Sanitized + coverage-instrumented libraries for the harnesses.
case " $SANITIZER_FLAGS " in *undefined*) SANITIZER_FLAGS="$SANITIZER_FLAGS -fno-sanitize=alignment" ;; esac
FUZZ_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"
case " $SANITIZER_FLAGS " in *address*) FUZZ_FLAGS="$FUZZ_FLAGS -DADDRESS_SANITIZER" ;; esac
cmake -S . -B mayhem/build/fuzz "${common_cmake[@]}" \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo -DUSE_AVX=OFF \
  -DCMAKE_C_FLAGS="$FUZZ_FLAGS" -DCMAKE_CXX_FLAGS="$FUZZ_FLAGS -std=c++20" \
  -DCMAKE_CXX_COMPILE_OBJECT="<CMAKE_CXX_COMPILER> <DEFINES> <INCLUDES> <FLAGS> -gdwarf-3 -o <OBJECT> -c <SOURCE>"
ninja -C mayhem/build/fuzz -j"$MAYHEM_JOBS" flow fdbrpc fdbclient

B="$SRC/mayhem/build/fuzz"
INC=(-I"$SRC/mayhem/harnesses" -I"$SRC/fdbclient/include" -I"$B/fdbclient/include" -I"$SRC/fdbrpc" -I"$SRC/fdbrpc/include" -I"$B/fdbrpc/include"
     -I"$SRC/flow/include" -I"$B/flow/include" -I"$SRC/contrib/libb64/include"
     -I"$D/fmt-11.1.4/src/include" -I"$SRC/contrib/SimpleOpt/include" -I"$SRC/contrib/crc32/include"
     -I"$SRC/contrib/md5/include" -I"$SRC/contrib/rapidjson" -isystem "$BOOST/include")
DEFS=(-DBOOST_SYSTEM_NO_DEPRECATED -DFDB_MEMORY_TRACKER=0 -DCMAKE_BUILD -DHAVE_OPENSSL)
LIBS=(-Wl,--whole-archive "$B/lib/libfdbclient.a" "$B/lib/libfdbrpc.a" -Wl,--no-whole-archive
      "$B/lib/libmd5.a" "$B/lib/libcoro.a" "$B/lib/libflow.a" "$B/lib/liblibb64.a" "$B/lib/libstacktrace.a"
      "$B/lib/libfmt.a" "$B/lib/libcrc32.a" "$B/lib/libfolly_memcpy.a" "$B/lib/libeio.a"
      /usr/lib/x86_64-linux-gnu/libssl.a /usr/lib/x86_64-linux-gnu/libcrypto.a
      "$BOOST/lib/libboost_context.a" "$BOOST/lib/libboost_filesystem.a" "$BOOST/lib/libboost_atomic.a"
      "$BOOST/lib/libboost_iostreams.a" "$BOOST/lib/libboost_random.a" "$BOOST/lib/libboost_regex.a"
      "$BOOST/lib/libboost_serialization.a" "$BOOST/lib/libboost_url.a"
      -lz -lzstd -lrt -ldl -latomic -lpthread)

OBJ="$B/mayhem-objs"
mkdir -p "$OBJ"
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$OBJ/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OBJ/standalone_main.o"
for t in fuzz_ip_allow_list fuzz_tls_verify_peers fuzz_jwks fuzz_network_address \
         fuzz_backup_block fuzz_tuple fuzz_wire_message fuzz_cluster_connection_string fuzz_blobstore_url; do
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -O1 -std=c++20 -fPIC "${DEFS[@]}" "${INC[@]}" \
    -c "$SRC/mayhem/harnesses/$t.cpp" -o "$OBJ/$t.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$OBJ/$t.o" "$OBJ/lsan_off.o" "${LIBS[@]}" -o "$SRC/$t"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "$OBJ/standalone_main.o" "$OBJ/$t.o" "$OBJ/lsan_off.o" "${LIBS[@]}" \
    -o "$SRC/$t-standalone"
done

# 2) Upstream unit-test runners with the project's normal flags (the functional oracle).
cmake -S . -B mayhem/build/test "${common_cmake[@]}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="-std=c++20 $COVERAGE_FLAGS"
ninja -C mayhem/build/test -j"$MAYHEM_JOBS" flow_test fdbrpc_test
