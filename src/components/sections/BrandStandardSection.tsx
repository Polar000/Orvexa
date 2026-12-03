"use client";

import React from "react";
import { Shield } from "lucide-react";

/** Por qué trabajar con Orvexa. Cada punto se apoya en cómo opera la empresa (ver la app de operaciones). */
const REASONS = [
  {
    title: "MÁQUINA PROPIA",
    sub: "El equipo es nuestro.",
    desc: "La hincadora es de Orvexa, con su mantenimiento registrado, y pronto también el Bobcat. No dependemos de terceros para llegar a tu obra.",
  },
  {
    title: "OPERADOR INCLUIDO",
    sub: "Personal con experiencia.",
    desc: "Cada máquina llega con su operador, y la hincadora con su ayudante. Tú no tienes que conseguir ni coordinar personal.",
  },
  {
    title: "AVANCE DIARIO",
    sub: "Sabes cuánto se hizo.",
    desc: "Registramos el trabajo de cada jornada y por máquina, así el avance de tu proyecto siempre está claro.",
  },
  {
    title: "COBRO CLARO",
    sub: "Sin sorpresas.",
    desc: "El hincado se cobra por perfil hincado y el estudio de suelo se cotiza aparte, con la tarifa acordada desde el inicio. No cambia a mitad del proyecto.",
  },
];

export function BrandStandardSection() {
  return (
    <section id="nosotros" className="relative w-full bg-[#080A0B] py-28 border-t border-[#252B2F]/60 overflow-hidden">
      <div className="max-w-7xl mx-auto px-6 md:px-12">
        <div className="space-y-4 mb-16 text-center max-w-3xl mx-auto">
          <div className="inline-flex items-center gap-2 px-3 py-1 bg-[#15191C] border border-[#F5B800]/30 rounded text-[10px] font-mono tracking-widest text-[#F5B800] uppercase font-bold">
            <Shield className="w-3.5 h-3.5" /> NOSOTROS
          </div>
          <h2 className="font-heading text-5xl sm:text-7xl lg:text-8xl font-extrabold text-[#F5F6F3] uppercase tracking-tighter">
            POR QUÉ ORVEXA.
          </h2>
          <p className="text-base sm:text-lg text-[#9BA2A6] font-sans font-light">Lo que puedes esperar en cada obra.</p>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-8">
          {REASONS.map((item) => (
            <div
              key={item.title}
              className="bg-[#15191C]/80 border border-[#252B2F] rounded-2xl p-8 flex flex-col hover:border-[#F5B800] transition-all duration-300 group hover:-translate-y-1 shadow-2xl relative overflow-hidden"
            >
              <div className="space-y-6">
                <h3 className="font-heading text-3xl font-extrabold text-[#F5F6F3] uppercase tracking-tight group-hover:text-[#F5B800] transition-colors">
                  {item.title}
                </h3>
                <p className="text-sm font-mono text-[#F5B800] uppercase font-semibold">{item.sub}</p>
                <p className="text-xs text-[#9BA2A6] font-sans leading-relaxed">{item.desc}</p>
              </div>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
