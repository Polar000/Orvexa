export interface MachineSpec {
  label: string;
  value: string;
}

export interface EquipmentItem {
  id: string;
  slug: string;
  name: string;
  code: string;
  category: 'hincadora' | 'bobcat' | 'servicios';
  categoryLabel: string;
  tagline: string;
  powerRating: string; // ej. "UNIDAD 01"
  description: string;
  detailedSpecs: MachineSpec[];
  applications: string[];
  /** COMING_SOON: todavía no está en la flota; la página la muestra como "Próximamente". */
  availability: 'IMMEDIATE' | 'RESERVED' | 'IN_OPERATION' | 'COMING_SOON';
  operatingWeight: string;
  enginePower: string;
  bucketCapacity?: string;
  maxDrillDepth?: string;
  featured: boolean;
  image?: string;
}

export const FLEET_CATALOG: EquipmentItem[] = [
  {
    id: 'orvexa-hwl600r',
    slug: 'hincadora-orvexa-hwl600r',
    name: 'HINCADORA SOLAR HWL600R',
    image: '/images/fleet/hwl600r.webp',
    code: 'HWL600R',
    category: 'hincadora',
    categoryLabel: 'Infraestructura Solar & Hincado',
    tagline: 'Hincado rápido de perfiles para parques solares.',
    powerRating: 'UNIDAD 01',
    description: 'Equipo especializado de última generación con chasis de orugas de alta estabilidad y torre hidráulica articulada para la instalación masiva de perfiles y estructuras de soporte en parques solares.',
    detailedSpecs: [
      { label: 'Modelo', value: 'HWL600R' },
      { label: 'Peso Operativo', value: '6,200 kg' },
      { label: 'Potencia de Motor', value: '95 HP Diesel Turbo' },
      { label: 'Fuerza de Impacto', value: '1,350 Joules' },
      { label: 'Altura Máx. Hincado', value: '4.20 m' },
      { label: 'Rendimiento Promedio', value: '400 - 500 hincados / día' }
    ],
    applications: [
      'Hincado de perfiles para trackers y estructuras fijas',
      'Parques solares de cualquier tamaño'
    ],
    availability: 'IMMEDIATE',
    operatingWeight: '6.2 Tn',
    enginePower: '95 HP',
    featured: true
  },
  {
    id: 'orvexa-bobcat-s650',
    slug: 'minicargador-bobcat',
    name: 'MINICARGADOR BOBCAT',
    image: '/images/fleet/bobcat-s570.webp',
    code: 'BOBCAT',
    category: 'bobcat',
    categoryLabel: 'Nivelación y apoyo en obra',
    tagline: 'Nivelación, limpieza y acarreo de material en obra.',
    powerRating: 'UNIDAD 02',
    description: 'Minicargador Bobcat para nivelar, limpiar frentes de trabajo y mover material dentro de la obra, antes y durante el hincado.',
    detailedSpecs: [
      { label: 'Peso Operativo', value: '3,800 kg' },
      { label: 'Potencia de Motor', value: '74 HP Turbo' },
      { label: 'Capacidad Nominal Carga', value: '1,220 kg' },
      { label: 'Ancho de Cucharon', value: '1.85 m' },
      { label: 'Flujo Hidráulico', value: 'Alto flujo' }
    ],
    applications: [
      'Nivelación y preparación de suelo pre y post hincado solar',
      'Acarreo rápido de estructuras, perfiles y material en sitio',
      'Limpieza y arreglo de caminos internos del parque solar'
    ],
    availability: 'COMING_SOON',
    operatingWeight: '3.8 Tn',
    enginePower: '74 HP',
    bucketCapacity: '0.65 m³',
    featured: true
  }
];

/** La máquina todavía no está disponible (se muestra como "Próximamente"). */
export const isComingSoon = (item: EquipmentItem) => item.availability === 'COMING_SOON';
