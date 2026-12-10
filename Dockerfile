ARG BUN_VERSION=1.4-alpine
ARG NODE_VERSION=24-alpine

# 构建阶段: 安装依赖并编译 Next.js Standalone 产物
FROM --platform=$BUILDPLATFORM  oven/bun:${BUN_VERSION} AS builder
WORKDIR /app

# 须在设置 NODE_ENV=production 之前安装，否则 bun 会跳过 devDependencies
COPY package.json bun.lock ./
RUN --mount=type=cache,target=/root/.bun/install/cache \
  bun install --frozen-lockfile

COPY . .

ENV NEXT_TELEMETRY_DISABLED=1 \
  NODE_ENV=production

RUN --mount=type=cache,target=/app/.next/cache \
  bun run build

# 运行阶段: 仅拷贝 Standalone 产物与静态资源 (体积几十 MB)
FROM node:${NODE_VERSION} AS runner
WORKDIR /app

# musl 按 TZ 在 /usr/share/zoneinfo 下查文件，缺 tzdata 会静默回落 UTC
RUN apk add --no-cache tzdata

ENV NODE_ENV=production \
  NEXT_TELEMETRY_DISABLED=1 \
  PORT=3500 \
  HOSTNAME="0.0.0.0" \
  TZ=Asia/Shanghai

COPY --from=builder --chown=node:node /app/public ./public
COPY --from=builder --chown=node:node /app/.next/standalone ./
COPY --from=builder --chown=node:node /app/.next/static ./.next/static

USER node

EXPOSE 3500

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e 'fetch("http://127.0.0.1:" + (process.env.PORT || 3500) + "/api/health").then(r => r.ok ? process.exit(0) : process.exit(1)).catch(() => process.exit(1))'

CMD ["node", "server.js"]
