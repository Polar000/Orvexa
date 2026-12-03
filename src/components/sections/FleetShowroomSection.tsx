"use client";

import React, { useState } from "react";
import { ArrowRight, CheckCircle2, Cpu, HardHat } from "lucide-react";
import { FLEET_CATALOG, EquipmentItem, isComingSoon } from "@/data/fleet";
import { MachineStage } from "@/components/ui/MachineStage";

interface FleetSectionProps {
  onSelectMachine: (machine: EquipmentItem) => void;
  onQuoteClick: () => void;
}

export function FleetShowroomSection({ onSelectMachine, onQuoteClick }: FleetSectionProps) {
  const [activeMachine, setActiveMachine] = useState<EquipmentItem>(FLEET_CATALOG[0]);
  const soon = isComingSoon(activeMachine);

  return (
    <section id="maquinaria" className="relative w-full min-h-screen bg-[#15191C] py-24 border-t border-[#252B2F]/60 overflow-hidden">
      <div className="max-w-7xl mx-auto px-6 md:px-12">
        {/* SECTION HEADER */}
        <div className="flex flex-col md:flex-row md:items-end justify-between gap-6 mb-12">
          <div className="space-y-3">
            <div className="inline-flex items-center gap-2 px-3 py-1 bg-[#252B2F] border border-[#F5B800]/30 rounded text-[10px] font-mono tracking-widest text-[#F5B800] uppercase font-bold">
              <Cpu className="w-3.5 h-3.5" /> NUESTRA FLOTA
            </div>
            <h2 className="font-heading text-5xl sm:text-7xl font-extrabold text-[#F5F6F3] uppercase tracking-tighter">
              LA FLOTA
            </h2>
            <p className="text-base sm:text-lg text-[#9BA2A6] max-w-xl font-sans font-light">
              Máquinas propias, cada una con su operador. Elige una para ver su ficha técnica.
            </p>
          </div>

          {/* CATEGORY SWITCHER BUTTONS */}
          <div className="flex flex-wrap gap-2">
            {FLEET_CATALOG.map((item) => (
              <button
                key={item.id}
                onClick={() => {
                  setActiveMachine(item);
                  onSelectMachine(item);
                }}
                className={`px-4 py-2.5 text-xs font-mono tracking-wider uppercase font-bold rounded transition-all duration-300 border ${
                  activeMachine.id === item.id
                    ? "bg-[#F5B800] text-[#080A0B] border-[#F5B800] shadow-lg shadow-[#F5B800]/20"
                    : "bg-[#080A0B]/60 text-[#9BA2A6] border-[#252B2F] hover:border-[#F5B800]/40 hover:text-[#F5F6F3]"
                }`}
              >
                {item.code}
                {isComingSoon(item) && <span className="ml-2 opacity-70">· PRÓXIMAMENTE</span>}
              </button>
            ))}
          </div>
        </div>

        {/* SHOWROOM: FOTO DE LA MÁQUINA + FICHA TÉCNICA */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-stretch">
          {/* FOTO DE LA MÁQUINA */}
          <div className="lg:col-span-7 relative bg-[#080A0B] border border-[#252B2F] rounded-2xl min-h-[420px] lg:min-h-[560px] overflow-hidden group shadow-2xl">
            {activeMachine.image && (
              <div className="absolute inset-0 p-6 sm:p-10">
                <MachineStage
                  key={activeMachine.id}
                  src={activeMachine.image}
                  alt={activeMachine.name}
                  sizes="(min-width: 1024px) 56vw, 100vw"
                />
              </div>
            )}


            {soon && (
              <div className="absolute top-4 left-4 px-3 py-1.5 bg-[#F5B800] text-[#080A0B] rounded text-[11px] font-mono font-bold uppercase tracking-widest">
                Próximamente
              </div>
            )}

            <div className="absolute bottom-4 right-4 flex items-center gap-2 px-3 py-1.5 bg-[#15191C]/80 backdrop-blur-md border border-[#252B2F] rounded text-[10px] font-mono text-[#F5B800] uppercase font-bold">
              <span>{activeMachine.powerRating}</span>
            </div>
          </div>

          {/* ACTIVE MACHINE SPECS OVERLAY PANEL */}
          <div className="lg:col-span-5 bg-[#080A0B]/80 border border-[#252B2F] rounded-2xl p-8 flex flex-col justify-between space-y-8 backdrop-blur-md">
            <div className="space-y-6">
              <div className="flex items-center justify-between border-b border-[#252B2F] pb-4">
                <span className="text-xs font-mono tracking-widest text-[#F5B800] uppercase font-bold">
                  {activeMachine.categoryLabel}
                </span>
                <span className="inline-flex items-center gap-1.5 text-[10px] font-mono tracking-widest uppercase font-bold px-2.5 py-1 rounded border bg-[#F5B800]/10 text-[#F5B800] border-[#F5B800]/30">
                  <HardHat className="w-3 h-3" /> {soon ? "PRÓXIMAMENTE" : "CON OPERADOR"}
                </span>
              </div>

              <div>
                <h3 className="font-heading text-3xl font-extrabold text-[#F5F6F3] uppercase tracking-tight">
                  {activeMachine.name}
                </h3>
                <p className="text-sm text-[#9BA2A6] mt-2 font-sans leading-relaxed">
                  {activeMachine.description}
                </p>
                {soon && (
                  <p className="text-sm text-[#F5B800] mt-3 font-sans">
                    Todavía no está en la flota. Escríbenos si la vas a necesitar y te avisamos cuando esté lista.
                  </p>
                )}
              </div>

              {/* TECHNICAL SPECIFICATIONS GRID */}
              <div className="space-y-3 pt-2">
                <span className="text-xs font-mono text-[#F5F6F3] font-bold uppercase tracking-wider block">
                  FICHA TÉCNICA
                </span>
                <div className="grid grid-cols-2 gap-3">
                  {activeMachine.detailedSpecs.map((spec, i) => (
                    <div
                      key={i}
                      className="bg-[#15191C] border border-[#252B2F] p-3 rounded"
                    >
                      <span className="text-[10px] font-mono text-[#9BA2A6] block uppercase">
                        {spec.label}
                      </span>
                      <span className="text-sm font-mono font-bold text-[#F5B800]">
                        {spec.value}
                      </span>
                    </div>
                  ))}
                </div>
              </div>

              {/* APPLICATIONS LIST */}
              <div className="space-y-2">
                <span className="text-xs font-mono text-[#F5F6F3] font-bold uppercase tracking-wider block">
                  PARA QUÉ LA USAMOS
                </span>
                <ul className="space-y-1.5">
                  {activeMachine.applications.map((app, i) => (
                    <li key={i} className="flex items-start gap-2 text-xs text-[#9BA2A6]">
                      <CheckCircle2 className="w-3.5 h-3.5 text-[#F5B800] shrink-0 mt-0.5" />
                      <span>{app}</span>
                    </li>
                  ))}
                </ul>
              </div>
            </div>

            {/* ACTION BUTTON */}
            <div className="pt-4 border-t border-[#252B2F] flex flex-col sm:flex-row gap-3">
              <button
                onClick={onQuoteClick}
                className="w-full inline-flex items-center justify-center gap-2 px-6 py-4 bg-[#F5B800] hover:bg-[#FFD23F] text-[#080A0B] font-mono font-bold text-xs uppercase tracking-widest rounded transition-all duration-300 shadow-lg"
              >
                <span>{soon ? `PREGUNTAR POR ${activeMachine.code}` : `COTIZAR CON ${activeMachine.code}`}</span>
                <ArrowRight className="w-4 h-4" />
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
