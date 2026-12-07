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
#
# nginx needs one extra step: the base image pins it (nginx=1.30.6-r1) and
# installs it from nginx.org's own package repository, so a plain `apk upgrade`
# skips it. Add that repository for this one command (its signing key is
# already in the image), let apk move nginx to the newest stable build, then
# remove the repository again.
USER root
RUN echo "@nginxorg https://nginx.org/packages/alpine/v$(grep -Eo '^[0-9]+\.[0-9]+' /etc/alpine-release)/main" >> /etc/apk/repositories \
 && apk add --no-cache nginx@nginxorg \
 && apk upgrade --no-cache \
 && sed -i '/@nginxorg/d' /etc/apk/repositories
USER 101

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/out /usr/share/nginx/html

# Same port the previous Node-based image used, so the Unraid template and the
# reverse proxy host need no changes.
EXPOSE 3000

# Recommended `docker run` hardening (Unraid: Extra Parameters):
#   --read-only --tmpfs /tmp --cap-drop=ALL --security-opt=no-new-privileges
#   --memory=128m --cpus=0.5 --pids-limit=100
