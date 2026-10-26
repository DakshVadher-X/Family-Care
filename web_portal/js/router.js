/**
 * FamilyCare SPA Client Router
 * Handles hash-based navigation (#/, #/dashboard, #/medicines, etc.),
 * view rendering, authentication route protection, and Lucide icon re-hydration.
 */

import { store } from './store.js';
import { renderLanding } from './views/landing.js';
import { renderAuth } from './views/auth.js';
import { renderLayout } from './views/layout.js';
import { renderDashboard } from './views/dashboard.js';
import { renderFamily } from './views/family.js';
import { renderMedicines } from './views/medicines.js';
import { renderAppointments } from './views/appointments.js';
import { renderRecords } from './views/records.js';
import { renderProfile } from './views/profile.js';

export class Router {
  constructor() {
    this.appEl = document.getElementById('app');
    window.addEventListener('hashchange', () => this.handleRoute());
  }

  init() {
    this.handleRoute();
  }

  getCurrentHash() {
    let hash = window.location.hash || '#/';
    if (!hash.startsWith('#/')) {
      hash = '#/';
    }
    return hash;
  }

  navigate(hash) {
    window.location.hash = hash;
  }

  handleRoute() {
    const hash = this.getCurrentHash();
    const app = this.appEl;
    if (!app) return;

    // Public Showcase Landing
    if (hash === '#/') {
      app.innerHTML = renderLanding();
      this.afterRender();
      return;
    }

    // Auth routes
    if (hash === '#/login' || hash === '#/register') {
      const activeTab = hash === '#/register' ? 'register' : 'login';
      app.innerHTML = renderAuth(activeTab);
      this.afterRender();
      return;
    }

    // Protected routes - ensure user exists
    if (!store.currentUser) {
      window.location.hash = '#/login';
      return;
    }

    let innerContent = '';
    let currentPath = hash;

    switch (hash) {
      case '#/dashboard':
        innerContent = renderDashboard();
        break;
      case '#/family-members':
        innerContent = renderFamily();
        break;
      case '#/medicines':
        innerContent = renderMedicines();
        break;
      case '#/appointments':
        innerContent = renderAppointments();
        break;
      case '#/records':
        innerContent = renderRecords();
        break;
      case '#/profile':
      case '#/settings':
        innerContent = renderProfile();
        break;
      default:
        innerContent = renderDashboard();
        currentPath = '#/dashboard';
        break;
    }

    app.innerHTML = renderLayout(innerContent, currentPath);
    this.afterRender();
  }

  afterRender() {
    // Re-initialize Lucide Icons across all rendered markup
    if (window.lucide && typeof window.lucide.createIcons === 'function') {
      window.lucide.createIcons();
    }
    window.scrollTo({ top: 0, behavior: 'instant' });
  }
}

export const router = new Router();
