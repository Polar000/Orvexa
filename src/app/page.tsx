"use client";

import React, { useState } from "react";
import { Navbar } from "@/components/ui/Navbar";
import { CustomCursor } from "@/components/ui/CustomCursor";
import { HeroSection } from "@/components/sections/HeroSection";
import { FleetShowroomSection } from "@/components/sections/FleetShowroomSection";
import { OrvexaWorldSection } from "@/components/sections/OrvexaWorldSection";
import { SolarInfrastructureSection } from "@/components/sections/SolarInfrastructureSection";
import { ConstructionSection } from "@/components/sections/ConstructionSection";
import { BrandStandardSection } from "@/components/sections/BrandStandardSection";
import { ContactSection } from "@/components/sections/ContactSection";
import { FLEET_CATALOG, EquipmentItem } from "@/data/fleet";

export default function Home() {
  const [selectedMachine, setSelectedMachine] = useState<EquipmentItem>(FLEET_CATALOG[0]);
  const [quoteTargetMachine, setQuoteTargetMachine] = useState<string>("");

  const handleQuoteClick = (machineName?: string) => {
    if (machineName) setQuoteTargetMachine(machineName);
    document.getElementById("contacto")?.scrollIntoView({ behavior: "smooth" });
  };

  return (
    <main className="relative bg-[#080A0B] text-[#F5F6F3] min-h-screen overflow-x-hidden selection:bg-[#F5B800] selection:text-[#080A0B]">
      <CustomCursor />
      <Navbar onQuoteClick={() => handleQuoteClick()} />

      {/* Portada con la foto de la hincadora */}
      <HeroSection onQuoteClick={() => handleQuoteClick()} />

      {/* Flota: fotos y fichas técnicas */}
      <FleetShowroomSection
        onSelectMachine={(machine) => setSelectedMachine(machine)}
        onQuoteClick={() => handleQuoteClick(selectedMachine.name)}
      />

      {/* Qué hacemos: los cuatro servicios */}
      <OrvexaWorldSection />

      {/* Hincado solar */}
      <SolarInfrastructureSection onQuoteClick={() => handleQuoteClick("Hincadora solar HWL600R")} />

      {/* Cómo trabajamos: los cuatro pasos */}
      <ConstructionSection />

      {/* Por qué Orvexa */}
      <BrandStandardSection />

      {/* Cierre: contacto y cotización */}
      <ContactSection initialMachine={quoteTargetMachine || selectedMachine.name} />
    </main>
  );
}
