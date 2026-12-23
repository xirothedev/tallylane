# syntax=docker/dockerfile:1

# Bun 1.5.0 on Alpine is the smallest official Bun base (~141 MB of content).
# Both stages share the same digest-pinned base so the runtime is reproducible.
FROM oven/bun:1.5.0-alpine@sha256:7e147893b5d516a55e86dddb9e2613c9ff255533f43d88ae870f5fc86e897645 AS base
WORKDIR /app
ENV BUN_INSTALL_CACHE_DIR=/root/.bun/install/cache

# Full workspace install: Turbo and the Nest/Prisma/SWC build tooling are root devDependencies.
FROM base AS deps
COPY package.json bun.lock bunfig.toml ./
COPY apps/api/package.json apps/api/
COPY apps/web/package.json apps/web/
COPY apps/ios/package.json apps/ios/
COPY packages/contracts/package.json packages/contracts/
RUN --mount=type=cache,target=/root/.bun/install/cache \
    bun install --frozen-lockfile

# Prune the monorepo to the API and its workspace dependencies (keeps bun.lock valid).
FROM deps AS pruned
COPY . .
RUN bunx turbo prune @tallylane/api --docker --out-dir /pruned

# prisma generate + nest build (SWC) through Turbo, including @tallylane/contracts.
FROM deps AS build
COPY . .
RUN bunx turbo run build --filter=@tallylane/api

# Production dependencies for the pruned workspace only.
# --omit peer drops the optional Prisma CLI/typescript peers (~280 MB less than a plain --production install).
FROM base AS prod-deps
COPY --from=pruned /pruned/json/ ./
RUN --mount=type=cache,target=/root/.bun/install/cache \
    bun install --production --omit peer

FROM oven/bun:1.5.0-alpine@sha256:7e147893b5d516a55e86dddb9e2613c9ff255533f43d88ae870f5fc86e897645 AS runtime
WORKDIR /app
ENV NODE_ENV=production \
    PORT=3000

# Hoisted production node_modules (includes the workspace links to apps/api and packages/contracts).
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=prod-deps /app/apps/api/package.json ./apps/api/package.json
# Compiled API: dist already contains the generated Prisma client (src/generated/prisma).
COPY --from=build /app/apps/api/dist ./apps/api/dist
COPY --from=build /app/packages/contracts/package.json ./packages/contracts/package.json
COPY --from=build /app/packages/contracts/dist ./packages/contracts/dist

RUN addgroup -S -g 10001 app && adduser -S -u 10001 -G app app
USER app
EXPOSE 3000

# Liveness only (/health needs no database); readiness is /ready.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["bun", "-e", "fetch('http://127.0.0.1:' + (process.env.PORT || 3000) + '/health').then((r) => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"]

CMD ["bun", "apps/api/dist/main.js"]
