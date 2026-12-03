import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  // Dominio del sitio: de aquí salen las direcciones completas de la imagen para compartir y el canónico.
  metadataBase: new URL("https://grupoorvexa.com"),
  alternates: { canonical: "/" },
  title: "Orvexa | Hincado solar y maquinaria con operador",
  description:
    "Hincado de perfiles para parques solares con hincadora HWL600R y alquiler de maquinaria con operador en toda Guatemala. Cobro por hincado o por día. Próximamente, Bobcat.",
  keywords: [
    "Hincado solar",
    "Hincadora",
    "Parques solares",
    "Bobcat",
    "Alquiler de maquinaria con operador",
    "Orvexa",
  ],
  authors: [{ name: "Orvexa" }],
  openGraph: {
    title: "Orvexa | Hincado solar y maquinaria con operador",
    description:
      "Hincado de perfiles para parques solares y alquiler de maquinaria con operador en toda Guatemala.",
    siteName: "Orvexa",
    url: "/",
    locale: "es_GT",
    type: "website",
  },
  // Íconos: archivos en src/app (favicon.ico, icon.svg, apple-icon.png), que Next.js agrega solo.
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="es" className="scroll-smooth">
      <body className="bg-[#080A0B] text-[#F5F6F3] antialiased selection:bg-[#F5B800] selection:text-[#080A0B]">
        {children}
      </body>
    </html>
  );
}
