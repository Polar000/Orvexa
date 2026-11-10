import Image from "next/image";

type Props = {
  src: string;
  alt: string;
  sizes: string;
  className?: string;
};

/**
 * Foto de obra con el tratamiento de la marca: blanco y negro con contraste, tinte amarillo
 * y degradado negro abajo para que el texto encima se lea. Así fotos de distintas fuentes
 * quedan con el mismo tono que el resto de la página.
 */
export function SitePhoto({ src, alt, sizes, className = "" }: Props) {
  return (
    <div className={`absolute inset-0 overflow-hidden ${className}`}>
      <Image
        src={src}
        alt={alt}
        fill
        sizes={sizes}
        className="object-cover grayscale contrast-125 brightness-75 transition-transform duration-700 group-hover:scale-105"
      />
      <div aria-hidden="true" className="absolute inset-0 bg-[#F5B800] mix-blend-multiply opacity-60" />
      <div aria-hidden="true" className="absolute inset-0 bg-gradient-to-t from-[#080A0B] via-[#080A0B]/55 to-[#080A0B]/10" />
    </div>
  );
}
