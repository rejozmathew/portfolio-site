import type { NextConfig } from 'next';

const nextConfig: NextConfig = {
  allowedDevOrigins: ['rejozmathew.com'],

  // Every route on this site is prerendered at build time, so ship it as plain
  // static files (written to ./out) and serve them with nginx. No Node.js /
  // Next.js server runs in production, which removes the server-side attack
  // surface (React Server Components / Server Actions request handling and the
  // image optimizer).
  output: 'export',

  // The image optimizer needs a running Next.js server; serve images as-is.
  images: { unoptimized: true },

  poweredByHeader: false,
};

export default nextConfig;
