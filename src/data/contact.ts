import { useEffect, useState } from "react";

/**
 * Datos de contacto de Orvexa. Lo que quede vacío no se muestra en la página.
 *
 * Los datos reales se cambian desde la app (admin → menú ⋮ → Página web), que los
 * guarda en Supabase (tabla site_contact). La página los lee al cargar.
 * Los valores de abajo solo se usan si Supabase no responde.
 *
 * - whatsapp: número con código de país, solo dígitos (ej. Guatemala: '50212345678').
 *   Si está, el formulario abre WhatsApp con la cotización ya escrita.
 * - email: si no hay WhatsApp, el formulario abre el correo con la cotización.
 * - phone: cómo se muestra el teléfono en la página (ej. '+502 1234 5678').
 * - city: ciudad o zona donde opera la empresa (ej. 'Guatemala').
 */
export interface Contact {
  whatsapp: string;
  phone: string;
  email: string;
  city: string;
}

export const CONTACT: Contact = {
  whatsapp: "",
  phone: "",
  email: "",
  city: "",
};

// Datos públicos del proyecto (los mismos que usa la app); se pueden cambiar con variables de entorno.
const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "https://bvdidntnbimcpozhfkpl.supabase.co";
const SUPABASE_KEY = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "sb_publishable_Wsk_XbMoGhPR6YlfWklnBg_Rw77lslh";

const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");

/** Lee los datos de contacto de Supabase. Devuelve null si no se pudo. */
export async function fetchContact(signal?: AbortSignal): Promise<Contact | null> {
  try {
    const res = await fetch(`${SUPABASE_URL}/rest/v1/site_contact?id=eq.1&select=whatsapp,phone,email,city`, {
      headers: { apikey: SUPABASE_KEY, Accept: "application/json" },
      signal,
    });
    if (!res.ok) return null;
    const rows: unknown = await res.json();
    const row = Array.isArray(rows) ? (rows[0] as Record<string, unknown> | undefined) : undefined;
    if (!row) return null;
    return { whatsapp: str(row.whatsapp), phone: str(row.phone), email: str(row.email), city: str(row.city) };
  } catch {
    return null;
  }
}

/** Datos de contacto vigentes: los de Supabase en cuanto llegan; mientras tanto (o si falla), los de este archivo. */
export function useContact(): Contact {
  const [contact, setContact] = useState<Contact>(CONTACT);
  useEffect(() => {
    const ctrl = new AbortController();
    fetchContact(ctrl.signal).then((c) => {
      if (c) setContact(c);
    });
    return () => ctrl.abort();
  }, []);
  return contact;
}

/** Arma el enlace para enviar la cotización, o null si todavía no hay WhatsApp ni correo. */
export function quoteLink(text: string, contact: Contact = CONTACT): string | null {
  const digits = contact.whatsapp.replace(/\D/g, "");
  if (digits) return `https://wa.me/${digits}?text=${encodeURIComponent(text)}`;
  if (contact.email) {
    return `mailto:${contact.email}?subject=${encodeURIComponent("Solicitud de cotización")}&body=${encodeURIComponent(text)}`;
  }
  return null;
}

/** Redes sociales de Orvexa. Lo que quede vacío no se muestra. */
export const SOCIAL = {
  facebook: "https://www.facebook.com/profile.php?id=61597374981463",
};
