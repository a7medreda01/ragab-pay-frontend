import { ChangeDetectionStrategy, Component, input } from '@angular/core';

const icons = {
  search: 'M20 20l-4.2-4.2m1.7-5.1a6.8 6.8 0 1 1-13.6 0 6.8 6.8 0 0 1 13.6 0Z',
  microphone: 'M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0Zm-3 4v1a6 6 0 0 0 12 0v-1m-6 7v4m-3 0h6',
  bell: 'M5 17h14l-2-3V9a5 5 0 0 0-10 0v5Zm5 3a2 2 0 0 0 4 0',
  attachment: 'm9 13 5.5-5.5a2 2 0 0 1 3 3L10 18a4 4 0 0 1-5.5-5.5l8-8a5 5 0 0 1 7 7l-7 7',
  download: 'M12 3v12m-4-4 4 4 4-4M4 16v4h16v-4',
  send: 'm3 10 18-6-6 17-4-8Zm8 3 5-5',
  globe: 'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0ZM3.5 12h17M12 3c2.2 2.4 3.2 5.4 3.2 9s-1 6.6-3.2 9c-2.2-2.4-3.2-5.4-3.2-9S9.8 5.4 12 3Z',
  filter: 'M4 6h4m4 0h8M8 3v6m-4 3h10m4 0h2m-6-3v6M4 18h4m4 0h8m-12-3v6',
  villa: 'M2.5 12 11 4l8 7.5M5 10v10h14v-7m-10 7v-6h4v6m2-13V4h3v5M3 21h18',
  chalet: 'm2.5 18 9-14 10 14H3m4-5 4.5-1 3 1 2-1m-7 6v-3h3v3M5 21h14',
  apartments: 'M4 21V5l10-2v18M14 10h6v11M2 21h20M7 8h1m2-1h1m-4 5h1m2-1h1m-4 5h1m2-1h1m5-1h1m-1 3h1',
  home: 'M3 11.5 12 4l9 7.5M5.5 10v10h13V10M9.5 20v-6h5v6',
  bedroom: 'M5 20V4h12v16m-14 0h18m-10-8h.01',
  bed: 'M3 18V6m18 12v-6a2 2 0 0 0-2-2H3m0 6h18M6 10V8h5v2',
  bath: 'M3 12h18m-1 0-1 4a3 3 0 0 1-3 2H8a3 3 0 0 1-3-2l-1-4m3 6-1 2m11-2 1 2M6 12V6a2 2 0 0 1 4 0v1',
  map: 'M12 21s6.5-6.3 6.5-11a6.5 6.5 0 1 0-13 0C5.5 14.7 12 21 12 21Zm2-11a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z',
  back: 'M19 12H5m6-6-6 6 6 6',
  forward: 'M5 12h14m-6-6 6 6-6 6',
  calendar: 'M5 6h14a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1Zm3-2v4m8-4v4M4 11h16',
  clock: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Zm0 4v5l3.5 2',
  check: 'm5 12 4 4L19 6',
  ticket: 'M3 7a2 2 0 0 0 0 4v2a2 2 0 0 0 0 4h18a2 2 0 0 0 0-4v-2a2 2 0 0 0 0-4H3Zm9 0v2m0 2v2m0 2v2',
  expand: 'm7 10 5 5 5-5',
  close: 'm6 6 12 12M18 6 6 18',
  stop: 'M7 7h10v10H7z',
  open: 'M14 4h6v6m-1-5-9 9M18 13v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h5',
  share: 'M12 15V3m-4 4 4-4 4 4M7 11H5v9h14v-9h-2',
  ratingBars: 'M4 20h16M6 16v-3m4 3V9m4 7V6m4 10V3',
  priceTag: 'M3 4h7l10 10-6 6L4 10Zm4 3h.01',
  sparkle: 'M10 3l1.8 5.2L17 10l-5.2 1.8L10 17l-1.8-5.2L3 10l5.2-1.8ZM18 13v6m-3-3h6',
  star: 'm12 3 2.7 5.8 6.3.8-4.6 4.4 1.1 6.2-5.5-3-5.5 3 1.1-6.2L3 9.6l6.3-.8Z',
  discover: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Zm3.5 5.5-2 5-5 2 2-5 5-2Z',
  heart: 'M20.8 8.8c0 4.3-8.8 9.5-8.8 9.5s-8.8-5.2-8.8-9.5A4.5 4.5 0 0 1 12 7.6a4.5 4.5 0 0 1 8.8 1.2Z',
  trips: 'M5 7h14a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1Zm4 0V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M8 7v12m8-12v12',
  messages: 'M20 11a7.7 7.7 0 0 1-8 7.4c-1.2 0-2.4-.2-3.4-.7L4 19l1.2-3.7A7 7 0 0 1 4 11a7.7 7.7 0 0 1 8-7.4 7.7 7.7 0 0 1 8 7.4ZM8 11h8',
  person: 'M15.5 8a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0ZM5 19a7 7 0 0 1 14 0',
  wifi: 'M3 9a14 14 0 0 1 18 0M6 12a9 9 0 0 1 12 0m-9 3a4.5 4.5 0 0 1 6 0m-3 3h.01',
  climate: 'M3 5h18v7H3Zm4 4h10M6 15v2m6-2v4m6-4v2',
  kitchen: 'M5 4v6a2 2 0 0 0 4 0V4m-2 0v16m12-16c-3 1-4 4-4 8h4m0-8v16',
  washer: 'M5 3h14v18H5Zm0 5h14M8 5.5h.01M12 11a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7Z',
  screen: 'M3 5h18v12H3Zm5 15h8m-4-3v3',
  chair: 'M6 12V5h12v7m-14 0h16v4H4Zm2 4v4m12-4v4',
  car: 'm4 11 2-5h12l2 5M4 17H3v-6h18v6h-1M5 17v2m14-2v2M5 17h14m-12-3h.01m10 0h.01',
  key: 'M10 14a5 5 0 1 1 4 1l-3 5H7v-3l3-3Zm-.8-5.5h.01',
  water: 'M3 5c2 0 2 2 4 2s2-2 5-2 3 2 5 2 2-2 4-2M3 11c2 0 2 2 4 2s2-2 5-2 3 2 5 2 2-2 4-2M3 17c2 0 2 2 4 2s2-2 5-2 3 2 5 2 2-2 4-2',
  balcony: 'M4 20V5h16v15M4 12h16M8 12v8m4-8v8m4-8v8M3 20h18',
  garden: 'M12 21v-8m0 3c-5 0-7-3-7-7 4 0 7 2 7 7Zm0-3c0-5 3-8 7-8 0 5-2 8-7 8Z',
  grill: 'M4 10h16a8 8 0 0 1-16 0Zm5 7-2 4m8-4 2 4M9 7V4m6 3V4',
  elevator: 'M5 3h14v18H5Zm7 1v16M7 10l2-2 2 2m2 3 2 2 2-2',
  city: 'M3 21h18M5 21V9h5V4h6v8h3v9M7.5 12h.01m5-5h.01m0 4h.01m0 4h.01m4 0h.01',
  menu: 'M4 6h16M4 12h16M4 18h16',
  assistant: 'M12 3l2.4 6.6L21 12l-6.6 2.4L12 21l-2.4-6.6L3 12l6.6-2.4L12 3Z',
};

export const iconNames = Object.keys(icons) as (keyof typeof icons)[];
@Component({
  selector: 'app-icon',
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: '<svg viewBox="0 0 24 24" aria-hidden="true"><path [attr.d]="paths[name()]"/></svg>',
  styles: [':host{display:inline-flex}svg{width:1.35em;height:1.35em;fill:none;stroke:currentColor;stroke-width:var(--icon-stroke,1.6);stroke-linecap:round;stroke-linejoin:round}:host(.filled) svg{fill:currentColor}'],
})
export class Icon {
  readonly name = input.required<keyof typeof icons>();
  protected readonly paths = icons;
}


