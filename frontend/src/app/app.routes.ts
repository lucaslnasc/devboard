import { Routes } from '@angular/router';

export const routes: Routes = [
  {
    path: 'health',
    loadComponent: () =>
      import('./features/health/health-status/health-status').then((m) => m.HealthStatus),
  },
  // Provisório: ainda não existe outra tela. Trocar pela lista de quadros na etapa 3.
  { path: '', pathMatch: 'full', redirectTo: 'health' },
];
