/**
 * Datos de contacto de Orvexa. Lo que quede vacío no se muestra en la página.
 *
 * - whatsapp: número con código de país, solo dígitos (ej. Guatemala: '50212345678').
 *   Si está, el formulario abre WhatsApp con la cotización ya escrita.
 * - email: si no hay WhatsApp, el formulario abre el correo con la cotización.
 * - phone: cómo se muestra el teléfono en la página (ej. '+502 1234 5678').
 * - city: ciudad o zona donde opera la empresa (ej. 'Guatemala').
 */
export const CONTACT = {
  whatsapp: '',
  phone: '',
  email: '',
  city: '',
};

/** Arma el enlace para enviar la cotización, o null si todavía no hay WhatsApp ni correo. */
export function quoteLink(text: string): string | null {
  const digits = CONTACT.whatsapp.replace(/\D/g, '');
  if (digits) return `https://wa.me/${digits}?text=${encodeURIComponent(text)}`;
  if (CONTACT.email) {
    return `mailto:${CONTACT.email}?subject=${encodeURIComponent('Solicitud de cotización')}&body=${encodeURIComponent(text)}`;
  }
  return null;
}
