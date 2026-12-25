# Baut das SD-Karten-Image für den Node NODE. Alle Quellen sind über Prüfsummen festgelegt.
FROM node:22-trixie-slim@sha256:45721e27b64d8e502e2f73c1662ecc4ec1e21da6c750402cbff7b508b4e42298 AS npm
WORKDIR /opt/node-red
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --omit=optional --ignore-scripts --no-audit --no-fund

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS os
RUN apt-get update && apt-get install -y --no-install-recommends \
    dosfstools e2fsprogs fdisk libcap2-bin mtools openssl systemd xz-utils
ADD --checksum=sha256:71b0ba71ecd41671408dae5874a542b4c08eca36aa3fd3c21fb0578a7ca819a5 \
    https://downloads.raspberrypi.com/raspios_lite_armhf/images/raspios_lite_armhf-2026-12-25/2026-12-25-raspios-trixie-armhf-lite.img.xz /os.img.xz
ADD --checksum=sha256:4d376418de29b9897f231957cbdcf86ac0ae9e59d53bd365dcab5d011e742402 \
    https://unofficial-builds.nodejs.org/download/release/v22.24.0/node-v22.24.0-linux-armv6l.tar.xz /node.tar.xz
# 2026-12-25, feste Zeitstempel für reproduzierbare Images
ENV SOURCE_DATE_EPOCH=1798156800
COPY extract.sh /
RUN bash /extract.sh

# Wird immer neu gebaut (siehe Makefile), denn Docker bemerkt geänderte Secrets nicht
FROM os AS build
ARG NODE
COPY --from=npm /opt/node-red/node_modules /root-fs/opt/node-red/node_modules
COPY rootfs /overlay
COPY nodes/$NODE /node
COPY build.sh /
RUN --mount=type=secret,id=env,required=true bash /build.sh

FROM scratch
ARG NODE
COPY --from=build /heizung.img /$NODE.img
