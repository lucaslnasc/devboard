import { Component } from '@angular/core';
import { RouterOutlet } from '@angular/router';
import { Toolbar } from './core/layout/toolbar/toolbar';

@Component({
  selector: 'app-root',
  imports: [RouterOutlet, Toolbar],
  templateUrl: './app.html',
  styleUrl: './app.scss',
})
export class App {}
