import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { toObservable, toSignal } from '@angular/core/rxjs-interop';
import { catchError, map, of, startWith, switchMap } from 'rxjs';
import { HealthService } from '../../../core/api/health.service';
import { HealthResponse } from '../../../core/api/models/health.model';

type HealthState =
  | { kind: 'loading' }
  | { kind: 'error' }
  | { kind: 'ok'; data: HealthResponse };

@Component({
  selector: 'app-health-status',
  imports: [],
  templateUrl: './health-status.html',
  styleUrl: './health-status.scss',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class HealthStatus {
  private readonly health = inject(HealthService);

  // Cada incremento dispara uma nova chamada (botão "Tentar de novo").
  private readonly attempt = signal(0);

  protected readonly state = toSignal(
    toObservable(this.attempt).pipe(
      switchMap(() =>
        this.health.check().pipe(
          map((data): HealthState => ({ kind: 'ok', data })),
          catchError(() => of<HealthState>({ kind: 'error' })),
          startWith<HealthState>({ kind: 'loading' }),
        ),
      ),
    ),
    { initialValue: { kind: 'loading' } as HealthState },
  );

  protected retry(): void {
    this.attempt.update((n) => n + 1);
  }
}
