import { ComponentFixture, TestBed } from '@angular/core/testing';

import { Toolbar } from './toolbar';

describe('Toolbar', () => {
  let fixture: ComponentFixture<Toolbar>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({ imports: [Toolbar] }).compileComponents();

    fixture = TestBed.createComponent(Toolbar);
    await fixture.whenStable();
  });

  it('mostra o nome do app', () => {
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('DevBoard');
  });
});
