"use client";

import React, { useState } from "react";
import { ClipboardCheck, HardHat, Layers, Sun, Truck, Wrench } from "lucide-react";
import { SitePhoto } from "@/components/ui/SitePhoto";

/** Qué hace Orvexa: sus servicios, cada uno con su foto. */
export function OrvexaWorldSection() {
  const [activeZone, setActiveZone] = useState<number>(0);

  const zones = [
    {
      id: "hincado",
      short: "HINCADO",
      code: "01 / HINCADO SOLAR",
      title: "Hincado de perfiles solares",
      desc: "Hincamos los perfiles que sostienen los paneles, para estructuras fijas y trackers, con la HWL600R, su operador y ayudante.",
      icon: Sun,
      stats: "Con operador y ayudante",
      tag: "PARQUES SOLARES",
      image: "/images/site/solar-park.webp",
    },
    {
      id: "suelo",
      short: "SUELO",
      code: "02 / ESTUDIO DE SUELO",
      title: "Estudio de suelo con hincado de prueba",
      desc: "Servicio de estudio de suelo para antes de tu proyecto: hincamos perfiles de prueba en distintos puntos del terreno y registramos hasta qué profundidad entra cada uno, cuánto tarda y si hay roca. Con esos resultados se diseñan las estructuras sin sorpresas.",
      icon: ClipboardCheck,
      stats: "Se cotiza aparte",
      tag: "ESTUDIO DE SUELO",
      image: "/images/site/earthmoving-dusk.webp",
    },
    {
      id: "terreno",
      short: "TERRENO",
      code: "03 / PREPARACIÓN DE TERRENO",
      title: "Nivelación y limpieza con Bobcat",
      desc: "Muy pronto: nivelar, limpiar frentes de trabajo y arreglar caminos internos antes y después del hincado.",
      icon: Layers,
      stats: "Bobcat con operador · próximamente",
      tag: "PRÓXIMAMENTE",
      image: "/images/site/loader-site.webp",
    },
    {
      id: "acarreo",
      short: "ACARREO",
      code: "04 / ACARREO EN SITIO",
      title: "Movimiento de material en obra",
      desc: "Llevamos perfiles, estructuras y material dentro del sitio para que el frente de hincado no se detenga.",
      icon: Truck,
      stats: "Apoyo diario en sitio",
      tag: "APOYO EN OBRA",
      image: "/images/site/solar-sunset.webp",
    },
    {
      id: "alquiler",
      short: "ALQUILER",
      code: "05 / ALQUILER CON OPERADOR",
      title: "Renta de máquina con operador",
      desc: "Renta la hincadora con nuestro operador (y pronto también el Bobcat). El hincado se cobra por perfil hincado.",
      icon: Wrench,
      stats: "Cobro por hincado",
      tag: "ALQUILER",
      image: "/images/site/earthmoving-dusk.webp",
    },
  ];
  const zone = zones[activeZone];

  return (
    <section id="servicios" className="relative w-full bg-[#080A0B] py-28 border-t border-[#252B2F]/60 overflow-hidden">
      <div className="max-w-7xl mx-auto px-6 md:px-12">
        {/* ENCABEZADO */}
        <div className="space-y-4 mb-16 max-w-3xl">
          <div className="inline-flex items-center gap-2 px-3 py-1 bg-[#15191C] border border-[#F5B800]/30 rounded text-[10px] font-mono tracking-widest text-[#F5B800] uppercase font-bold">
            <HardHat className="w-3.5 h-3.5" /> SERVICIOS
          </div>
          <h2 className="font-heading text-5xl sm:text-7xl font-extrabold text-[#F5F6F3] uppercase tracking-tighter">
            QUÉ HACEMOS.
          </h2>
          <p className="text-base sm:text-lg text-[#9BA2A6] font-sans font-light">
            Servicios para tu obra con maquinaria y personal propio. Empezamos con el hincado solar y vamos sumando más.
          </p>
        </div>

        <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-center">
          {/* PANEL CON LA FOTO DEL SERVICIO ELEGIDO */}
          <div className="lg:col-span-7 bg-[#15191C] border border-[#252B2F] rounded-3xl p-8 min-h-[460px] relative flex flex-col justify-between overflow-hidden shadow-2xl bg-industrial-grid">
            <SitePhoto key={zone.id} src={zone.image} alt={zone.title} sizes="(min-width: 1024px) 58vw, 100vw" className="animate-fadeIn" />

            <div className="absolute -top-20 -right-20 w-64 h-64 bg-[#F5B800]/10 rounded-full blur-3xl" />

            <div className="flex items-center justify-between border-b border-[#252B2F] pb-4 z-10">
              <span className="text-xs font-mono text-[#F5B800] font-bold tracking-widest uppercase">{zone.tag}</span>
              <span className="text-[10px] font-mono text-[#9BA2A6] uppercase">
                {activeZone + 1} DE {zones.length}
              </span>
            </div>

            <div className="my-auto py-8 z-10 space-y-6 text-center lg:text-left">
              <div className="w-16 h-16 bg-[#080A0B] border border-[#F5B800] rounded-2xl flex items-center justify-center yellow-glow mx-auto lg:mx-0">
                {React.createElement(zone.icon, { className: "w-8 h-8 text-[#F5B800]" })}
              </div>

              <div>
                <span className="text-xs font-mono text-[#F5B800] uppercase font-bold tracking-wider block">{zone.code}</span>
                <h3 className="font-heading text-3xl sm:text-4xl font-extrabold text-[#F5F6F3] uppercase tracking-tight mt-1">
                  {zone.title}
                </h3>
                <p className="text-sm text-[#C9CED1] max-w-lg mt-3 font-sans leading-relaxed">{zone.desc}</p>
              </div>

              <div className="inline-block bg-[#080A0B] border border-[#252B2F] px-4 py-2 rounded text-xs font-mono text-[#F5B800] font-bold uppercase">
                {zone.stats}
              </div>
            </div>

            <div className="grid grid-cols-3 sm:grid-cols-5 gap-2 pt-4 border-t border-[#252B2F] z-10">
              {zones.map((z, idx) => (
                <button
                  key={z.id}
                  onClick={() => setActiveZone(idx)}
                  className={`py-2 text-[10px] font-mono tracking-widest uppercase font-bold rounded border transition-all duration-300 ${
                    activeZone === idx
                      ? "bg-[#F5B800] text-[#080A0B] border-[#F5B800]"
                      : "bg-[#080A0B] text-[#9BA2A6] border-[#252B2F] hover:border-[#F5B800]/50"
                  }`}
                >
                  {z.short}
                </button>
              ))}
            </div>
          </div>

          {/* LISTA DE SERVICIOS */}
          <div className="lg:col-span-5 space-y-4">
            {zones.map((z, idx) => {
              const IconComp = z.icon;
              const isSelected = activeZone === idx;
              return (
                <button
                  type="button"
                  key={z.id}
                  onClick={() => setActiveZone(idx)}
                  className={`w-full text-left p-6 rounded-2xl border transition-all duration-300 cursor-pointer ${
                    isSelected
                      ? "bg-[#15191C] border-[#F5B800] shadow-xl translate-x-2"
                      : "bg-[#080A0B]/60 border-[#252B2F] hover:bg-[#15191C]/50 hover:border-[#9BA2A6]/30"
                  }`}
                >
                  <div className="flex items-start gap-4">
                    <div
                      className={`p-3 rounded-xl border ${
                        isSelected ? "bg-[#F5B800] text-[#080A0B] border-[#F5B800]" : "bg-[#15191C] text-[#9BA2A6] border-[#252B2F]"
                      }`}
                    >
                      <IconComp className="w-6 h-6" />
                    </div>
                    <div className="space-y-1">
                      <span className="text-[10px] font-mono font-bold tracking-widest text-[#F5B800] uppercase block">{z.code}</span>
                      <h4 className="text-lg font-heading font-bold text-[#F5F6F3] uppercase">{z.title}</h4>
                      <p className="text-xs text-[#9BA2A6] line-clamp-2">{z.desc}</p>
                    </div>
                  </div>
                </button>
              );
            })}
          </div>
        </div>
      </div>
    </section>
  );
}
