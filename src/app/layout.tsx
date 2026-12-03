import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  // Dominio del sitio: de aquí salen las direcciones completas de la imagen para compartir y el canónico.
  metadataBase: new URL("https://grupoorvexa.com"),
  alternates: { canonical: "/" },
  title: "Orvexa | Maquinaria y servicios para tu obra",
  description:
    "Maquinaria con operador y servicios para obra en toda Guatemala. Hincado de perfiles para parques solares y estudio de suelo con hincado de prueba, con hincadora HWL600R, y más servicios en camino. Próximamente, Bobcat.",
  keywords: [
    "Hincado solar",
    "Hincadora",
    "Parques solares",
    "Bobcat",
    "Alquiler de maquinaria con operador",
    "Servicios para obra",
    "Estudio de suelo",
    "Hincado de prueba",
    "Guatemala",
    "Orvexa",
  ],
  authors: [{ name: "Orvexa" }],
  openGraph: {
    title: "Orvexa | Maquinaria y servicios para tu obra",
    description:
      "Maquinaria con operador y servicios para obra en toda Guatemala, empezando por el hincado solar.",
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
