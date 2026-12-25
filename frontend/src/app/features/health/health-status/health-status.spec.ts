import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { ComponentFixture, TestBed } from '@angular/core/testing';

import { HealthStatus } from './health-status';

describe('HealthStatus', () => {
  let fixture: ComponentFixture<HealthStatus>;
  let http: HttpTestingController;

  const text = () => (fixture.nativeElement as HTMLElement).textContent ?? '';
  const retryButton = () =>
    (fixture.nativeElement as HTMLElement).querySelector<HTMLButtonElement>('button');

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [HealthStatus],
      providers: [provideHttpClient(), provideHttpClientTesting()],
    }).compileComponents();

    http = TestBed.inject(HttpTestingController);
    fixture = TestBed.createComponent(HealthStatus);
    fixture.detectChanges();
  });

  afterEach(() => http.verify());

  it('mostra "Carregando..." enquanto a API não responde', () => {
    http.expectOne('/api/health');

    expect(text()).toContain('Carregando...');
    expect(retryButton()).toBeNull();
  });

  it('mostra o status devolvido pela API', () => {
    http.expectOne('/api/health').flush({ status: 'API Online', timestamp: '2026-01-01T00:00:00Z' });
    fixture.detectChanges();

    expect(text()).toContain('API Online');
    expect(text()).not.toContain('Carregando...');
  });

  it('mostra o erro e o botão "Tentar de novo" quando a API falha', () => {
    http.expectOne('/api/health').flush(null, { status: 500, statusText: 'Server Error' });
    fixture.detectChanges();

    expect(text()).toContain('Não foi possível conectar à API.');
    expect(retryButton()?.textContent).toContain('Tentar de novo');
  });

  it('refaz a chamada ao clicar em "Tentar de novo"', () => {
    http.expectOne('/api/health').flush(null, { status: 500, statusText: 'Server Error' });
    fixture.detectChanges();

    retryButton()?.click();
    fixture.detectChanges();

    expect(text()).toContain('Carregando...');
    http.expectOne('/api/health').flush({ status: 'API Online', timestamp: '2026-01-01T00:00:00Z' });
    fixture.detectChanges();

    expect(text()).toContain('API Online');
  });
});
