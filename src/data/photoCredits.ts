/**
 * Créditos de las fotos de obra tomadas de Wikimedia Commons (public/images/site).
 * Las licencias CC BY y CC BY-SA exigen nombrar al autor y la licencia; por eso se muestran
 * en el pie de página. Las fotos se usan con un tinte de color (adaptación).
 * Al reemplazar una foto por una propia de Orvexa, quitar su línea de aquí.
 */
export interface PhotoCredit {
  file: string;
  author: string;
  license: string;
  licenseUrl?: string;
  source: string;
}

export const PHOTO_CREDITS: PhotoCredit[] = [
  {
    file: 'solar-park.jpg',
    author: 'Hp.Baumeler',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    source: 'https://commons.wikimedia.org/wiki/File:Solar_Power_Plant_Keetmanshoop.jpg',
  },
  {
    file: 'drilling-rig.jpg',
    author: 'Kgbo',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    source: 'https://commons.wikimedia.org/wiki/File:Drilling_rig_at_the_construction_site_at_River_Tce_and_Paton_St,_Kangaroo_Point,_Queensland.jpg',
  },
  {
    file: 'solar-sunset.jpg',
    author: 'Dietmar Rabich',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    source: 'https://commons.wikimedia.org/wiki/File:D%C3%BClmen,_Solarpark_--_2014_--_7060.jpg',
  },
  {
    file: 'loader-site.jpg',
    author: 'Bob Adams',
    license: 'CC BY-SA 2.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/2.0',
    source: 'https://commons.wikimedia.org/wiki/File:Bobcat_S650_skid_steer_loader_(15084521732).jpg',
  },
  {
    file: 'excavator-dusk.jpg, earthmoving-dusk.jpg',
    author: 'Triplec85',
    license: 'CC0',
    source: 'https://commons.wikimedia.org/wiki/File:2021-08-14_Abendd%C3%A4mmerung_in_Werbach_3.jpg',
  },
  {
    file: 'trench.jpg',
    author: 'USDA NRCS Montana',
    license: 'Dominio público',
    source: 'https://commons.wikimedia.org/wiki/File:Watersheds_db026_(39075902321).jpg',
  },
];
