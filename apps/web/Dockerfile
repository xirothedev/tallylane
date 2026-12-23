# syntax=docker/dockerfile:1

# Bun 1.5.0 on Alpine is the smallest official Bun base (~141 MB of content).
FROM oven/bun:1.5.0-alpine@sha256:7e147893b5d516a55e86dddb9e2613c9ff255533f43d88ae870f5fc86e897645 AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1 \
    BUN_INSTALL_CACHE_DIR=/root/.bun/install/cache

COPY package.json bun.lock bunfig.toml ./
COPY apps/api/package.json apps/api/
COPY apps/web/package.json apps/web/
COPY apps/ios/package.json apps/ios/
COPY packages/contracts/package.json packages/contracts/
RUN --mount=type=cache,target=/root/.bun/install/cache \
    bun install --frozen-lockfile

COPY . .
# validate:release + next build (output: "export") -> apps/web/out
RUN bunx turbo run build --filter=web

# Static-only runtime: no Node/Bun. nginx-unprivileged listens on 8080 as uid 101.
FROM nginxinc/nginx-unprivileged:alpine-slim@sha256:a8cb0f33d51fa107c96fd2bd3a71aaf564ec131e9d2bdf8700944f0ed8b170d7 AS runtime
COPY apps/web/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/apps/web/out /usr/share/nginx/html
USER nginx
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/"]
