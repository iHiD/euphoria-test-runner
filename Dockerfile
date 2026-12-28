# The release is unpacked in Ubuntu 24.04, because tar in Ubuntu 26.04 fails under
# amd64 emulation on Apple Silicon Macs ("Cannot open: Function not implemented").
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09 AS build

ARG OPEN_EUPHORIA_ARCH=Linux-x64
ARG OPEN_EUPHORIA_VERSION=4.1.0
ARG OPEN_EUPHORIA_SHA=57179171dbed

RUN apt-get update && \
    apt-get install --yes --no-install-recommends curl ca-certificates gcc libc6-dev make patch && \
    rm -rf /var/lib/apt/lists/*

RUN filename="euphoria-${OPEN_EUPHORIA_VERSION}-${OPEN_EUPHORIA_ARCH}-${OPEN_EUPHORIA_SHA}.tar.gz" && \
    curl -L -O "https://github.com/OpenEuphoria/euphoria/releases/download/${OPEN_EUPHORIA_VERSION}/${filename}" && \
    tar -xzf "${filename}" -C /usr/local && \
    rm "${filename}"

# Builds eui-worlds, an interpreter with the patch that bin/run-program.sh needs to
# trace a program's lines. The release ships its own source, and its euc translates
# the interpreter's front end to C.
COPY program/euphoria-4.1.0-worlds.patch /tmp/
RUN home="/usr/local/euphoria-${OPEN_EUPHORIA_VERSION}-${OPEN_EUPHORIA_ARCH}" && \
    mkdir /tmp/eu && \
    cp -r "${home}/source" "${home}/include" /tmp/eu/ && \
    cd /tmp/eu && \
    patch -p0 < /tmp/euphoria-4.1.0-worlds.patch && \
    cd source && \
    PATH="${home}/bin:${PATH}" ./configure --use-binary-translator > /dev/null && \
    PATH="${home}/bin:${PATH}" make -j"$(nproc)" interpreter > /dev/null && \
    cp build/eui "${home}/bin/eui-worlds"

FROM ubuntu:26.04@sha256:d66b366dac61b575bee2aef07e9c26e8070096fbe84a3d4d3eb0da069b5d76db

ARG OPEN_EUPHORIA_ARCH=Linux-x64
ARG OPEN_EUPHORIA_VERSION=4.1.0

COPY --from=build "/usr/local/euphoria-${OPEN_EUPHORIA_VERSION}-${OPEN_EUPHORIA_ARCH}" "/usr/local/euphoria-${OPEN_EUPHORIA_VERSION}-${OPEN_EUPHORIA_ARCH}"
RUN cd /usr/local/bin && \
    find "/usr/local/euphoria-${OPEN_EUPHORIA_VERSION}-${OPEN_EUPHORIA_ARCH}/bin" -type f -executable -exec ln -s {} \; && \
    eui --version

WORKDIR /opt/test-runner
COPY . .
ENTRYPOINT ["/opt/test-runner/bin/run.sh"]
