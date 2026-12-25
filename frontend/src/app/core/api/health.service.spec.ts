import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';

import { HealthService } from './health.service';
import { HealthResponse } from './models/health.model';

describe('HealthService', () => {
  let service: HealthService;
  let http: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
    service = TestBed.inject(HealthService);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => http.verify());

  it('faz GET em /api/health e devolve a resposta', () => {
    const body: HealthResponse = { status: 'API Online', timestamp: '2026-01-01T00:00:00Z' };
    let result: HealthResponse | undefined;

    service.check().subscribe((r) => (result = r));

    const req = http.expectOne('/api/health');
    expect(req.request.method).toBe('GET');
    req.flush(body);

    expect(result).toEqual(body);
  });

  it('propaga o erro HTTP para quem chamou', () => {
    let status: number | undefined;

    service.check().subscribe({ error: (e) => (status = e.status) });

    http.expectOne('/api/health').flush(null, { status: 500, statusText: 'Server Error' });

    expect(status).toBe(500);
  });
});
