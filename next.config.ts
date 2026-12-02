import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Sitio 100% estático: `npm run build` deja todo en la carpeta `out/`,
  // lista para Cloudflare Pages (o cualquier hosting de archivos).
  output: "export",
  images: {
    // Sin servidor no hay optimización al vuelo; las fotos ya van comprimidas en WebP.
    unoptimized: true,
  },
};

export default nextConfig;
