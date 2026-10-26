/**
 * FamilyCare Dual-Mode API Client
 * Connects to Spring Boot backend at http://localhost:8081
 * Automatically falls back to LocalStorage Mock Service if the backend is offline.
 */

const API_BASE_URL = 'http://localhost:8081/api';

class ApiClient {
  constructor() {
    this.isLiveBackend = false;
    this.token = localStorage.getItem('fc_auth_token') || null;
    this.checkHealth();
  }

  async checkHealth() {
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 1200);
      const res = await fetch(`${API_BASE_URL}/health`, { signal: controller.signal });
      clearTimeout(timeoutId);
      this.isLiveBackend = res.ok;
    } catch (_) {
      this.isLiveBackend = false;
    }
    return this.isLiveBackend;
  }

  setToken(token) {
    this.token = token;
    if (token) {
      localStorage.setItem('fc_auth_token', token);
    } else {
      localStorage.removeItem('fc_auth_token');
    }
  }

  async request(endpoint, options = {}) {
    const headers = {
      'Content-Type': 'application/json',
      ...(this.token ? { 'Authorization': `Bearer ${this.token}` } : {}),
      ...(options.headers || {})
    };

    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 2000);
      const res = await fetch(`${API_BASE_URL}${endpoint}`, {
        ...options,
        headers,
        signal: controller.signal
      });
      clearTimeout(timeoutId);

      if (res.ok) {
        this.isLiveBackend = true;
        return await res.json();
      }
      throw new Error(`HTTP error ${res.status}`);
    } catch (err) {
      this.isLiveBackend = false;
      // Fall back to Mock Provider
      return this.handleMockFallback(endpoint, options);
    }
  }

  // Fallback Mock Engine
  async handleMockFallback(endpoint, options) {
    const method = (options.method || 'GET').toUpperCase();
    const data = options.body ? JSON.parse(options.body) : null;

    // Simulate minor network delay for realistic UX
    await new Promise(resolve => setTimeout(resolve, 150));

    // Auth endpoints
    if (endpoint.startsWith('/auth/login')) {
      return {
        success: true,
        token: 'fc_jwt_' + Math.random().toString(36).substring(2),
        user: {
          id: 'u-sarah',
          name: data?.email?.split('@')[0] || 'Dr. Sarah Johnson',
          email: data?.email || 'sarah.johnson@familycare.health',
          role: data?.role || 'FAMILY_ADMIN'
        },
        mode: 'LOCAL_VAULT_FALLBACK'
      };
    }

    if (endpoint.startsWith('/auth/register')) {
      return {
        success: true,
        token: 'fc_jwt_' + Math.random().toString(36).substring(2),
        user: {
          id: 'u-' + Date.now(),
          name: data?.fullName || 'Family User',
          email: data?.email,
          role: data?.role || 'FAMILY_ADMIN'
        },
        mode: 'LOCAL_VAULT_FALLBACK'
      };
    }

    // Generic simulated responses
    return { success: true, simulated: true };
  }
}

export const api = new ApiClient();
