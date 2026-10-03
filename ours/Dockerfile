# syntax=docker/dockerfile:1
# Builds MPQExtractor from this working tree (including the pinned StormLib submodule) on Debian
# bookworm, the same runtime as the Docker images that ship it. Context = repo root.
FROM debian:bookworm AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends cmake g++ make zlib1g-dev libbz2-dev \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .
RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DSTORM_USE_BUNDLED_LIBRARIES=ON >/dev/null \
 && cmake --build build -j"$(nproc)" \
 && strip build/bin/MPQExtractor \
 && ldd build/bin/MPQExtractor | awk '{print $1}' | grep -v linux-vdso | tr '\n' ' ' > /ldd.txt

FROM scratch AS artifact
COPY --from=build /src/build/bin/MPQExtractor /MPQExtractor
COPY --from=build /ldd.txt /LDD.txt
