type Leaflet = typeof import('leaflet');

export async function loadLeaflet(): Promise<Leaflet> {
  // Production bundling can expose Leaflet's CommonJS export as a default.
  const module = await import('leaflet') as Leaflet & { default?: Leaflet };
  return module.default ?? module;
}
