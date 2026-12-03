"use client";

import React, { useState } from "react";
import { AlertTriangle, ArrowRight, CheckCircle2, Mail, MapPin, MessageCircle, Phone, Send } from "lucide-react";
import { MachineStage } from "@/components/ui/MachineStage";
import { OrvexaSymbol, OrvexaWordmark } from "@/components/ui/OrvexaLogo";
import { PHOTO_CREDITS } from "@/data/photoCredits";
import { SOCIAL, quoteLink, useContact } from "@/data/contact";

function FacebookIcon({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" className={className}>
      <path d="M24 12.07C24 5.41 18.63 0 12 0S0 5.4 0 12.07C0 18.1 4.39 23.1 10.13 24v-8.44H7.08v-3.49h3.04V9.41c0-3.02 1.8-4.7 4.54-4.7 1.31 0 2.68.24 2.68.24v2.97h-1.5c-1.5 0-1.96.93-1.96 1.89v2.26h3.32l-.53 3.5h-2.8V24C19.62 23.1 24 18.1 24 12.07" />
    </svg>
  );
}

interface ContactProps {
  /** Máquina desde la que se pidió la cotización (botones de la flota y de la sección solar). */
  initialMachine?: string;
}

const SERVICES = [
  "Hincado solar (HWL600R)",
  "Estudio de suelo (hincado de prueba)",
  "Nivelación o apoyo con Bobcat (próximamente)",
  "Alquiler de hincadora con operador",
  "Alquiler de Bobcat con operador (próximamente)",
  "Otro",
];

function serviceFor(machine?: string) {
  if (/bobcat/i.test(machine ?? "")) return SERVICES.find((s) => /bobcat/i.test(s)) ?? SERVICES[0];
  return SERVICES[0];
}

const inputClass =
  "w-full bg-[#080A0B] border border-[#252B2F] focus:border-[#F5B800] rounded px-4 py-3 text-xs text-[#F5F6F3] outline-none font-mono";
const labelClass = "text-[11px] font-mono text-[#9BA2A6] uppercase block mb-1";

export function ContactSection({ initialMachine }: ContactProps) {
  // Datos de contacto: se cambian desde la app y llegan de Supabase.
  const CONTACT = useContact();
  const [status, setStatus] = useState<"idle" | "sent" | "unconfigured">("idle");
  const [formData, setFormData] = useState({
    name: "",
    company: "",
    phone: "",
    location: "",
    service: serviceFor(initialMachine),
    posts: "",
    message: "",
  });

  // Si piden cotización desde otra máquina, el servicio del formulario la sigue.
  const [lastMachine, setLastMachine] = useState(initialMachine);
  if (initialMachine !== lastMachine) {
    setLastMachine(initialMachine);
    setFormData((f) => ({ ...f, service: serviceFor(initialMachine) }));
  }

  const set = (key: keyof typeof formData) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement>) =>
    setFormData({ ...formData, [key]: e.target.value });

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const lines = [
      "Hola Orvexa, quiero una cotización.",
      "",
      `Nombre: ${formData.name}`,
      formData.company && `Empresa: ${formData.company}`,
      `Teléfono: ${formData.phone}`,
      formData.location && `Ubicación de la obra: ${formData.location}`,
      `Servicio: ${formData.service}`,
      formData.posts && `Cantidad de postes: ${formData.posts}`,
      formData.message && `Detalles: ${formData.message}`,
    ].filter(Boolean);
    const link = quoteLink(lines.join("\n"), CONTACT);
    if (!link) {
      setStatus("unconfigured");
      return;
    }
    window.open(link, "_blank", "noopener,noreferrer");
    setStatus("sent");
  };

  const channel = CONTACT.whatsapp ? "WhatsApp" : "tu correo";

  return (
    <section id="contacto" className="relative w-full bg-[#080A0B] py-28 border-t border-[#252B2F]/60 overflow-hidden">
      <div className="max-w-7xl mx-auto px-6 md:px-12">
        {/* CIERRE CON LA FOTO DE LA HINCADORA */}
        <div className="relative bg-[#15191C] border border-[#252B2F] rounded-3xl p-8 lg:p-12 mb-16 overflow-hidden shadow-2xl">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-center">
            <div className="lg:col-span-6 space-y-6 z-10">
              <div className="inline-flex items-center gap-2 px-3 py-1 bg-[#080A0B] border border-[#F5B800]/30 rounded text-[10px] font-mono tracking-widest text-[#F5B800] uppercase font-bold">
                CONTACTO Y COTIZACIÓN
              </div>
              <h2 className="font-heading text-5xl sm:text-7xl font-extrabold text-[#F5F6F3] uppercase tracking-tighter leading-none">
                ¿TIENES UN <br />
                <span className="text-[#F5B800]">PROYECTO?</span>
              </h2>
              <p className="text-base sm:text-lg text-[#9BA2A6] font-sans font-light max-w-lg">
                Cuéntanos de tu obra y qué necesitas, y te enviamos una cotización.
              </p>
              <div className="flex flex-wrap gap-4 pt-2">
                <a
                  href="#contact-form"
                  className="inline-flex items-center gap-2 px-8 py-4 bg-[#F5B800] hover:bg-[#FFD23F] text-[#080A0B] font-mono font-bold text-xs uppercase tracking-widest rounded transition-all duration-300 shadow-xl"
                >
                  <span>SOLICITAR COTIZACIÓN</span>
                  <ArrowRight className="w-4 h-4" />
                </a>
              </div>
            </div>

            <div className="lg:col-span-6 relative h-[320px] bg-[#080A0B] border border-[#252B2F] rounded-2xl overflow-hidden">
              <div className="absolute inset-0 p-6 pb-10">
                <MachineStage src="/images/fleet/hwl600r.webp" alt="Hincadora solar HWL600R de Orvexa" sizes="(min-width: 1024px) 45vw, 100vw" />
              </div>
              <div className="absolute bottom-3 left-3 bg-[#15191C]/80 px-3 py-1 rounded text-[10px] font-mono text-[#F5B800] border border-[#252B2F]">
                HINCADORA HWL600R
              </div>
            </div>
          </div>
        </div>

        {/* FORMULARIO Y CONTACTO DIRECTO */}
        <div id="contact-form" className="grid grid-cols-1 lg:grid-cols-12 gap-12 items-start">
          <div className="lg:col-span-5 space-y-8">
            <div className="space-y-3">
              <span className="text-xs font-mono tracking-widest text-[#F5B800] uppercase font-bold">CONTACTO DIRECTO</span>
              <h3 className="font-heading text-3xl font-extrabold text-[#F5F6F3] uppercase tracking-tight">HABLA CON ORVEXA</h3>
              <p className="text-sm text-[#9BA2A6] font-sans">
                Cotizaciones de hincado solar, maquinaria con operador y otros trabajos en obra.
              </p>
            </div>

            <div className="space-y-4">
              {CONTACT.whatsapp && (
                <a
                  href={`https://wa.me/${CONTACT.whatsapp.replace(/\D/g, "")}`}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="flex items-center gap-4 p-4 bg-[#15191C] border border-[#252B2F] hover:border-[#F5B800]/50 rounded-xl transition-colors"
                >
                  <MessageCircle className="w-6 h-6 text-[#F5B800]" />
                  <div>
                    <span className="text-[10px] font-mono text-[#9BA2A6] uppercase block">WHATSAPP</span>
                    <span className="text-sm font-mono font-bold text-[#F5F6F3]">{CONTACT.phone || `+${CONTACT.whatsapp}`}</span>
                  </div>
                </a>
              )}
              {CONTACT.phone && (
                <a href={`tel:${CONTACT.phone.replace(/[^\d+]/g, "")}`} className="flex items-center gap-4 p-4 bg-[#15191C] border border-[#252B2F] hover:border-[#F5B800]/50 rounded-xl transition-colors">
                  <Phone className="w-6 h-6 text-[#F5B800]" />
                  <div>
                    <span className="text-[10px] font-mono text-[#9BA2A6] uppercase block">TELÉFONO</span>
                    <span className="text-sm font-mono font-bold text-[#F5F6F3]">{CONTACT.phone}</span>
                  </div>
                </a>
              )}
              {CONTACT.email && (
                <a href={`mailto:${CONTACT.email}`} className="flex items-center gap-4 p-4 bg-[#15191C] border border-[#252B2F] hover:border-[#F5B800]/50 rounded-xl transition-colors">
                  <Mail className="w-6 h-6 text-[#F5B800]" />
                  <div>
                    <span className="text-[10px] font-mono text-[#9BA2A6] uppercase block">CORREO</span>
                    <span className="text-sm font-mono font-bold text-[#F5F6F3]">{CONTACT.email}</span>
                  </div>
                </a>
              )}
              {SOCIAL.facebook && (
                <a href={SOCIAL.facebook} target="_blank" rel="noopener noreferrer" className="flex items-center gap-4 p-4 bg-[#15191C] border border-[#252B2F] hover:border-[#F5B800]/50 rounded-xl transition-colors">
                  <FacebookIcon className="w-6 h-6 text-[#F5B800]" />
                  <div>
                    <span className="text-[10px] font-mono text-[#9BA2A6] uppercase block">FACEBOOK</span>
                    <span className="text-sm font-sans text-[#F5F6F3]">Grupo Orvexa</span>
                  </div>
                </a>
              )}
              {CONTACT.city && (
                <div className="flex items-center gap-4 p-4 bg-[#15191C] border border-[#252B2F] rounded-xl">
                  <MapPin className="w-6 h-6 text-[#F5B800]" />
                  <div>
                    <span className="text-[10px] font-mono text-[#9BA2A6] uppercase block">DÓNDE ESTAMOS</span>
                    <span className="text-sm font-sans text-[#F5F6F3]">{CONTACT.city}</span>
                  </div>
                </div>
              )}
            </div>
          </div>

          <div className="lg:col-span-7 bg-[#15191C] border border-[#252B2F] rounded-3xl p-8 lg:p-10 shadow-2xl">
            {status === "sent" ? (
              <div className="py-12 text-center space-y-4" role="status">
                <div className="w-16 h-16 bg-[#F5B800]/20 border border-[#F5B800] text-[#F5B800] rounded-full flex items-center justify-center mx-auto yellow-glow">
                  <CheckCircle2 className="w-8 h-8" />
                </div>
                <h4 className="font-heading text-2xl font-extrabold text-[#F5F6F3] uppercase tracking-tight">COTIZACIÓN LISTA PARA ENVIAR</h4>
                <p className="text-sm text-[#9BA2A6] max-w-md mx-auto">
                  Abrimos {channel} con tu solicitud ya escrita. Solo falta que la envíes desde ahí.
                </p>
                <button
                  onClick={() => setStatus("idle")}
                  className="px-6 py-2.5 bg-[#252B2F] text-[#F5F6F3] text-xs font-mono font-bold uppercase tracking-wider rounded hover:bg-[#F5B800] hover:text-[#080A0B] transition-colors"
                >
                  VOLVER AL FORMULARIO
                </button>
              </div>
            ) : (
              <form onSubmit={handleSubmit} className="space-y-6">
                <div className="border-b border-[#252B2F] pb-4">
                  <span className="text-xs font-mono font-bold text-[#F5B800] uppercase tracking-widest">SOLICITUD DE COTIZACIÓN</span>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  <div>
                    <label htmlFor="q-name" className={labelClass}>NOMBRE *</label>
                    <input id="q-name" type="text" required autoComplete="name" value={formData.name} onChange={set("name")} className={inputClass} />
                  </div>
                  <div>
                    <label htmlFor="q-company" className={labelClass}>EMPRESA</label>
                    <input id="q-company" type="text" autoComplete="organization" value={formData.company} onChange={set("company")} className={inputClass} />
                  </div>
                  <div>
                    <label htmlFor="q-phone" className={labelClass}>TELÉFONO *</label>
                    <input id="q-phone" type="tel" required autoComplete="tel" value={formData.phone} onChange={set("phone")} className={inputClass} />
                  </div>
                  <div>
                    <label htmlFor="q-location" className={labelClass}>UBICACIÓN DE LA OBRA</label>
                    <input id="q-location" type="text" placeholder="Municipio o departamento" value={formData.location} onChange={set("location")} className={inputClass} />
                  </div>
                  <div>
                    <label htmlFor="q-service" className={labelClass}>SERVICIO</label>
                    <select id="q-service" value={formData.service} onChange={set("service")} className={inputClass}>
                      {SERVICES.map((s) => (
                        <option key={s} value={s}>{s}</option>
                      ))}
                    </select>
                  </div>
                  <div>
                    <label htmlFor="q-posts" className={labelClass}>CANTIDAD DE POSTES</label>
                    <input id="q-posts" type="text" inputMode="numeric" placeholder="Si ya lo sabes" value={formData.posts} onChange={set("posts")} className={inputClass} />
                  </div>
                </div>

                <div>
                  <label htmlFor="q-message" className={labelClass}>DETALLES</label>
                  <textarea
                    id="q-message"
                    rows={4}
                    placeholder="Tipo de suelo, fecha de inicio, tipo de estructura o lo que necesites contarnos."
                    value={formData.message}
                    onChange={set("message")}
                    className={`${inputClass} resize-none`}
                  />
                </div>

                {status === "unconfigured" && (
                  <p role="alert" className="flex items-start gap-2 text-xs text-[#F5B800] font-sans">
                    <AlertTriangle className="w-4 h-4 shrink-0" />
                    Todavía no hay un WhatsApp o correo configurado para recibir cotizaciones.
                  </p>
                )}

                <button
                  type="submit"
                  className="w-full inline-flex items-center justify-center gap-2 py-4 bg-[#F5B800] hover:bg-[#FFD23F] text-[#080A0B] font-mono font-bold text-xs uppercase tracking-widest rounded transition-all duration-300 shadow-xl"
                >
                  <span>{CONTACT.whatsapp ? "ENVIAR POR WHATSAPP" : "ENVIAR COTIZACIÓN"}</span>
                  <Send className="w-4 h-4" />
                </button>
              </form>
            )}
          </div>
        </div>

        {/* PIE DE PÁGINA */}
        <footer className="mt-24 pt-8 border-t border-[#252B2F] flex flex-col md:flex-row items-center justify-between gap-4 text-xs font-mono text-[#9BA2A6]">
          <div className="flex items-center gap-2">
            <OrvexaSymbol className="w-5 h-5 text-[#F5B800]" />
            <OrvexaWordmark className="h-3.5 w-[92px] text-[#F5F6F3] mr-1" />
            <span>© {new Date().getFullYear()} ORVEXA. TODOS LOS DERECHOS RESERVADOS.</span>
          </div>
          <div className="flex items-center gap-4">
            <span>MAQUINARIA Y SERVICIOS PARA TU OBRA.</span>
            {SOCIAL.facebook && (
              <a href={SOCIAL.facebook} target="_blank" rel="noopener noreferrer" aria-label="Orvexa en Facebook" className="text-[#9BA2A6] hover:text-[#F5B800] transition-colors">
                <FacebookIcon className="w-4 h-4" />
              </a>
            )}
          </div>
        </footer>

        {/* CRÉDITOS DE FOTOS (las licencias CC BY / CC BY-SA lo exigen) */}
        <p className="mt-6 text-[10px] leading-relaxed text-[#9BA2A6]/70 font-sans">
          Fotos de referencia vía Wikimedia Commons, con tinte de color:{" "}
          {PHOTO_CREDITS.map((c, i) => (
            <span key={c.file}>
              {i > 0 && "; "}
              <a href={c.source} target="_blank" rel="noopener noreferrer" className="underline hover:text-[#F5B800]">
                {c.author}
              </a>{" "}
              (
              {c.licenseUrl ? (
                <a href={c.licenseUrl} target="_blank" rel="noopener noreferrer" className="underline hover:text-[#F5B800]">
                  {c.license}
                </a>
              ) : (
                c.license
              )}
              )
            </span>
          ))}
          .
        </p>
      </div>
    </section>
  );
}
