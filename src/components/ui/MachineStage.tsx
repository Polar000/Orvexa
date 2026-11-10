import Image from "next/image";

type Props = {
  src: string;
  alt: string;
  /** Ancho que ocupa en pantalla, para que Next.js elija el tamaño de imagen correcto. */
  sizes: string;
  /** Solo para la imagen principal visible al cargar (portada). */
  preload?: boolean;
  /**
   * La foto ya viene sobre fondo negro (no transparente): se mezcla con el fondo de la página
   * para que no se note el borde cuadrado.
   */
  onBlack?: boolean;
  className?: string;
};

/** Foto de una máquina sobre el escenario oscuro de Orvexa: brillo amarillo detrás y sombra en el piso. */
export function MachineStage({ src, alt, sizes, preload = false, onBlack = false, className = "" }: Props) {
  return (
    <div className={`relative w-full h-full ${className}`}>
      <div
        aria-hidden="true"
        className="absolute inset-[6%] bg-[radial-gradient(closest-side_at_50%_58%,rgba(245,184,0,0.18),transparent)]"
      />
      <div
        aria-hidden="true"
        className="absolute left-1/2 bottom-[7%] -translate-x-1/2 w-[64%] h-[10%] rounded-[50%] bg-[#F5B800]/20 blur-2xl"
      />
      <div
        aria-hidden="true"
        className="absolute left-1/2 bottom-[9%] -translate-x-1/2 w-[56%] h-[4%] rounded-[50%] bg-black/80 blur-md"
      />
      <Image
        src={src}
        alt={alt}
        fill
        sizes={sizes}
        preload={preload}
        className={
          onBlack
            ? "object-contain mix-blend-lighten"
            : "object-contain drop-shadow-[0_28px_36px_rgba(0,0,0,0.65)]"
        }
      />
    </div>
  );
}
