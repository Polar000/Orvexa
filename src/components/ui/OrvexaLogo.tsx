// Logo de Orvexa (símbolo «Guía» y nombre dibujado). Mismo dibujo que brand/svg/.
// Usan currentColor: el color se da con clases de texto, p. ej. text-[#F5B800].

type Props = { className?: string };

export function OrvexaSymbol({ className }: Props) {
  return (
    <svg viewBox="0 0 256 256" fill="currentColor" className={className} aria-hidden="true">
      <path d="M84 7H172A55 55 0 0 1 227 62V150A55 55 0 0 1 172 205H149V161H172A13 13 0 0 0 185 148V64A13 13 0 0 0 172 51H84A13 13 0 0 0 71 64V148A13 13 0 0 0 84 161H107V205H84A55 55 0 0 1 29 150V62A55 55 0 0 1 84 7Z" />
      <path d="M117 87H139V234L128 249L117 234Z" />
    </svg>
  );
}

export function OrvexaWordmark({ className }: Props) {
  return (
    <svg viewBox="0 0 654 100" fill="currentColor" fillRule="evenodd" className={className} role="img" aria-label="ORVEXA">
      <path d="M28 0H70A28 28 0 0 1 98 28V72A28 28 0 0 1 70 100H28A28 28 0 0 1 0 72V28A28 28 0 0 1 28 0ZM28 22A6 6 0 0 0 22 28V72A6 6 0 0 0 28 78H70A6 6 0 0 0 76 72V28A6 6 0 0 0 70 22Z" />
      <path transform="translate(112 0)" d="M0 0H66A28 28 0 0 1 94 28V36A28 28 0 0 1 66 64H62L94 100H66L35 64H22V100H0ZM22 22V42H66A6 6 0 0 0 72 36V28A6 6 0 0 0 66 22Z" />
      <path transform="translate(218 0)" d="M0 0H24L48 72L72 0H96L62 100H34Z" />
      <path transform="translate(328 0)" d="M0 0H86V22H22V39H76V61H22V78H86V100H0Z" />
      <path transform="translate(428 0)" d="M0 0H27L48 32L69 0H96L62 50L96 100H69L48 68L27 100H0L34 50Z" />
      <path transform="translate(538 0)" d="M34 0H62L96 100H72L65 80H31L24 100H0ZM36 61H60L48 25Z" />
    </svg>
  );
}
