"use client";

import React from "react";
import { Compass } from "lucide-react";

/** Cómo trabaja Orvexa, de la cotización al cierre del proyecto (pasos en orden). */
export function ConstructionSection() {
  const steps = [
    {
      code: "01",
      title: "COTIZACIÓN",
      desc: "Nos cuentas qué trabajo necesitas, dónde está la obra y para cuándo. Te enviamos la cotización; el hincado, por perfil hincado.",
      note: "Tarifa acordada desde el inicio",
    },
    {
      code: "02",
      title: "MOVILIZACIÓN",
      desc: "Llevamos la máquina a tu obra con su operador; la hincadora, también con su ayudante.",
      note: "Máquina y personal propios",
    },
    {
      code: "03",
      title: "TRABAJO Y REPORTE DIARIO",
      desc: "Cada jornada registramos el avance de cada máquina, con fotos, horómetro y combustible.",
      note: "Avance día por día",
    },
    {
      code: "04",
      title: "CIERRE",
      desc: "Cuando se completa el total de postes cerramos el proyecto y la máquina queda lista para el siguiente.",
      note: "Proyecto completo",
    },
  ];

  return (
    <section id="proceso" className="relative w-full bg-[#080A0B] py-28 border-t border-[#252B2F]/60 overflow-hidden">
      <div className="max-w-7xl mx-auto px-6 md:px-12">
        <div className="space-y-3 mb-16 max-w-2xl">
          <div className="inline-flex items-center gap-2 px-3 py-1 bg-[#15191C] border border-[#F5B800]/30 rounded text-[10px] font-mono tracking-widest text-[#F5F6F3] uppercase font-bold">
            <Compass className="w-3.5 h-3.5 text-[#F5B800]" /> PROCESO
          </div>
          <h2 className="font-heading text-5xl sm:text-7xl font-extrabold text-[#F5F6F3] uppercase tracking-tighter">
            CÓMO TRABAJAMOS.
          </h2>
          <p className="text-base sm:text-lg text-[#9BA2A6] font-sans font-light">
            De la cotización al último poste, en cuatro pasos.
          </p>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
          {steps.map((step) => (
            <div
              key={step.code}
              className="bg-[#15191C] border border-[#252B2F] rounded-2xl p-8 flex flex-col justify-between hover:border-[#F5B800] transition-all duration-300 group hover:-translate-y-1 shadow-xl"
            >
              <div className="space-y-6">
                <div className="flex items-center justify-between border-b border-[#252B2F] pb-4">
                  <span className="font-heading font-black text-4xl text-[#F5B800]">{step.code}</span>
                  <span className="text-[10px] font-mono text-[#9BA2A6] uppercase">PASO {Number(step.code)}</span>
                </div>
                <div>
                  <h3 className="font-heading text-xl font-bold text-[#F5F6F3] uppercase tracking-tight group-hover:text-[#F5B800] transition-colors">
                    {step.title}
                  </h3>
                  <p className="text-xs text-[#9BA2A6] mt-3 font-sans leading-relaxed">{step.desc}</p>
                </div>
              </div>
              <div className="pt-6 mt-6 border-t border-[#252B2F]">
                <span className="text-xs font-mono font-bold text-[#F5B800]">{step.note}</span>
              </div>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
