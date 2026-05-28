# syntax=docker/dockerfile:1.7

# ---------- Stage 1: dependency resolve ----------
FROM swift:6.3.0-noble AS deps
WORKDIR /build
COPY Package.swift Package.resolved ./
RUN swift package resolve

# ---------- Stage 2: build (статически линкуем Swift stdlib в бинарь) ----------
FROM swift:6.3.0-noble AS build
WORKDIR /build
COPY --from=deps /build/.build /build/.build
COPY Package.swift Package.resolved ./
COPY Sources Sources
COPY Tests Tests
RUN swift build --product Run -c release \
        --static-swift-stdlib \
        -Xswiftc -Osize \
        -Xswiftc -wmo \
    && mkdir -p /out \
    && cp "$(swift build --product Run -c release --show-bin-path)/Run" /out/travel-api \
    && strip --strip-unneeded /out/travel-api

# ---------- Stage 3: минимальный glibc runtime ----------
FROM ubuntu:noble AS runtime
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
        libxml2 \
        libcurl4 \
        tzdata \
        curl \
    && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/* /tmp/* /var/tmp/*

WORKDIR /app
COPY --from=build /out/travel-api /usr/local/bin/travel-api

USER ubuntu
EXPOSE 8080
ENV VAPOR_ENV=production

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/healthz >/dev/null || exit 1

ENTRYPOINT ["travel-api"]
CMD ["serve", "--hostname", "0.0.0.0", "--port", "8080"]
