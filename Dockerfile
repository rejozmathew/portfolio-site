# syntax=docker/dockerfile:1

# ---------- 1. Install dependencies exactly as locked ----------
FROM node:24-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
# `npm ci` installs precisely what package-lock.json records and fails if it
# disagrees with package.json, so the build always uses the audited versions.
RUN npm ci --no-audit --no-fund

# ---------- 2. Build the static site (next.config.ts: output 'export' -> ./out) ----------
FROM node:24-alpine AS builder
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules ./node_modules
COPY . .
RUN npm run build

# ---------- 3. Runtime: unprivileged nginx serving static files only ----------
# No Node.js, no Next.js server and no application code run in production.
# The base image runs as uid 101 (non-root). The site files are owned by root,
# so the web server process cannot modify them.
FROM nginxinc/nginx-unprivileged:stable-alpine-slim AS runner

# The upstream image is rebuilt only every few weeks, so it can lag behind
# Alpine's security fixes (zlib, OpenSSL, musl, ...). Install them now, as
# root, then drop back to the unprivileged user (uid 101) the base image runs
# as. The publish workflow skips the layer cache for this stage, so the weekly
# rebuild fetches fresh fixes instead of replaying an old layer.
USER root
RUN apk upgrade --no-cache
USER 101

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/out /usr/share/nginx/html

# Same port the previous Node-based image used, so the Unraid template and the
# reverse proxy host need no changes.
EXPOSE 3000

# Recommended `docker run` hardening (Unraid: Extra Parameters):
#   --read-only --tmpfs /tmp --cap-drop=ALL --security-opt=no-new-privileges
#   --memory=128m --cpus=0.5 --pids-limit=100
