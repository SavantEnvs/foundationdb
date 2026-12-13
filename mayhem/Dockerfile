# syntax=docker/dockerfile:1.7
# Commit image for FoundationDB: flow + fdbrpc built from source with ASan+UBSan, the libFuzzer harnesses
# in mayhem/harnesses, and upstream's flow_test/fdbrpc_test unit-test runners (mayhem/test.sh).
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

USER root
# python3-jinja2 (flow's protocol_version.py codegen) and python3-build (bindings/python configure check)
# are read at configure time; libzstd-dev for the unit-test runners' link line; libmsgpack-cxx-dev so
# cmake/GetMsgpack.cmake finds msgpack-cxx instead of downloading it (fdbclient needs it).
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends python3-jinja2 python3-build python3-venv libzstd-dev libmsgpack-cxx-dev \
 && rm -rf /var/lib/apt/lists/*

# Dependencies upstream's CMake would download (cmake/CompileBoost.cmake, GetFmt.cmake, FDBComponents.cmake,
# FDBBenchmark.cmake), pinned by sha256 under /opt/toolchains/deps (SPEC §6.2 item 19); build.sh points
# CMake at them and turns FetchContent downloads off, so the build re-runs offline.
ARG BOOST_VER=1.89.0
RUN d=/opt/toolchains/deps/boost-${BOOST_VER} && mkdir -p "$d/src" /tmp/bb \
 && curl -fsSL -o /tmp/boost.tbz https://archives.boost.io/release/1.89.0/source/boost_1_89_0.tar.bz2 \
 && echo "85a33fa22621b4f314f8e85e1a5e2a9363d22e4f4992925d4bb3bc631b5a0c7a  /tmp/boost.tbz" | sha256sum -c - \
 && tar -xjf /tmp/boost.tbz --strip-components=1 -C "$d/src" && rm /tmp/boost.tbz \
 && cd "$d/src" && ./bootstrap.sh --with-libraries=context,filesystem,iostreams,serialization,program_options,url --with-toolset=clang \
 && ./b2 -j"$(nproc)" toolset=clang link=static variant=release --build-dir=/tmp/bb -s NO_BZIP2=1 -s NO_LZMA=1 -s NO_ZSTD=1 --disable-icu \
      cxxflags="-fPIC -std=c++17 -g -gdwarf-3" --prefix="$d" install >/tmp/b2.log 2>&1 || (tail -50 /tmp/b2.log; exit 1) \
 && rm -rf /tmp/bb /tmp/b2.log "$d/src/bin.v2" "$d/src/b2" "$d/src/bootstrap.log" "$d/src/project-config.jam"* \
 && chmod -R a+rX "$d"
RUN set -e; for spec in \
      "fmt-11.1.4 https://github.com/fmtlib/fmt/archive/11.1.4.tar.gz ac366b7b4c2e9f0dde63a59b3feb5ee59b67974b14ee5dc9ea8ad78aa2c1ee1e" \
      "toml11-3.8.1 https://github.com/ToruNiina/toml11/archive/v3.8.1.tar.gz 6a3d20080ecca5ea42102c078d3415bef80920f6c4ea2258e87572876af77849" \
      "googlebenchmark-1.6.0 https://github.com/google/benchmark/archive/f91b6b42b1b9854772a90ae9501464a161707d1e.tar.gz ea419b2946bac97468b3a9ed1d8a900be6bf8adf934b5da9a6ccf81a47f30c61"; do \
      set -- $spec; d=/opt/toolchains/deps/$1; mkdir -p "$d/src"; curl -fsSL -o /tmp/x.tgz "$2"; \
      echo "$3  /tmp/x.tgz" | sha256sum -c -; tar -xzf /tmp/x.tgz --strip-components=1 -C "$d/src"; rm /tmp/x.tgz; done; \
    chmod -R a+rX /opt/toolchains/deps

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh — repo ships no functional tests"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
