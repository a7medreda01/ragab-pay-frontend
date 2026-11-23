import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideZonelessChangeDetection } from '@angular/core';
import { CatalogService } from './catalog.service';

describe('CatalogService', () => {
  let service: CatalogService;
  let http: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [provideZonelessChangeDetection(), provideHttpClient(), provideHttpClientTesting()]
    });
    service = TestBed.inject(CatalogService);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => http.verify());

  it('requests the versioned paged catalog with search filters', () => {
    service.list({ destination: 'north-coast', category: 'chalet', guests: 4, checkIn: '2026-12-01', checkOut: '2026-12-04', page: 2, language: 'en' }).subscribe(response => {
      expect(response.totalItems).toBe(1);
      expect(response.items[0].id).toBe('dev-north-coast-chalet');
    });

    const request = http.expectOne(candidate => candidate.url === '/api/v1/listings');
    expect(request.request.method).toBe('GET');
    expect(request.request.params.get('destination')).toBe('north-coast');
    expect(request.request.params.get('category')).toBe('chalet');
    expect(request.request.params.get('guests')).toBe('4');
    expect(request.request.params.get('checkIn')).toBe('2026-12-01');
    expect(request.request.params.get('checkOut')).toBe('2026-12-04');
    expect(request.request.params.get('page')).toBe('2');
    expect(request.request.params.get('pageSize')).toBe('24');
    expect(request.request.params.get('language')).toBe('en');
    request.flush({
      items: [{ id: 'dev-north-coast-chalet', name: 'Sea-view chalet', location: 'North Coast', category: 'chalet', description: 'A stay', nightlyRate: 6800, guests: 6, imageUrl: '/image.jpg' }],
      page: 2,
      pageSize: 24,
      totalItems: 1,
      totalPages: 1
    });
  });
});
