/**
 * Authentication View: Login & Registration
 * Includes Role Selection, Real-Time Password Strength Meter,
 * Spring Boot API connectivity, and 1-Click Demo Logins.
 */

import { store } from '../store.js';
import { api } from '../api.js';

export function renderAuth(isRegister = false) {
  const isDark = store.theme === 'dark';

  return `
    <div class="min-h-screen bg-[#F5F9FC] dark:bg-[#0A1120] text-[#0F172A] dark:text-[#F8FAFC] flex flex-col justify-center py-12 px-6 lg:px-8">
      
      <!-- Top Bar Back to Showcase -->
      <div class="max-w-md w-full mx-auto mb-6 flex justify-between items-center">
        <a href="#/" class="inline-flex items-center gap-2 text-xs font-bold text-slate-500 dark:text-slate-400 hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">
          <i data-lucide="arrow-left" class="w-4 h-4"></i>
          <span>Back to FamilyCare Showcase</span>
        </a>

        <!-- Theme Toggle -->
        <button onclick="window.toggleTheme()" class="p-2 rounded-xl border border-slate-200 dark:border-slate-800 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition">
          <i data-lucide="${isDark ? 'sun' : 'moon'}" class="w-4 h-4"></i>
        </button>
      </div>

      <div class="max-w-md w-full mx-auto bg-white dark:bg-[#0F1A2E] rounded-3xl border border-slate-200/80 dark:border-slate-800 shadow-2xl p-8 sm:p-10">
        
        <!-- Brand Logo Header -->
        <div class="text-center mb-8">
          <div class="w-14 h-14 mx-auto rounded-full bg-gradient-to-tr from-[#18A999] via-[#1769AA] to-[#028090] p-[2.5px] shadow-lg shadow-[#18A999]/25 flex items-center justify-center">
            <div class="w-full h-full rounded-full bg-[#0A1120] flex items-center justify-center">
              <i data-lucide="shield" class="w-7 h-7 text-[#00F5D4]"></i>
            </div>
          </div>
          <h2 class="text-2xl font-extrabold tracking-tight mt-4 text-slate-900 dark:text-white">
            ${isRegister ? 'Create Family Vault' : 'Welcome to FamilyCare'}
          </h2>
          <p class="text-xs text-slate-500 dark:text-slate-400 mt-1">
            ${isRegister ? 'Set up cloud sync for your entire family' : 'Access your encrypted medical records & vitals'}
          </p>
        </div>

        <!-- Tab Toggle: Sign In vs Sign Up -->
        <div class="flex p-1 bg-slate-100 dark:bg-slate-800/80 rounded-2xl mb-6">
          <button onclick="window.location.hash='#/login'" class="flex-1 py-2 rounded-xl text-xs font-bold transition ${!isRegister ? 'bg-white dark:bg-[#112240] text-slate-900 dark:text-white shadow-sm' : 'text-slate-500 dark:text-slate-400 hover:text-slate-900'}">
            Sign In
          </button>
          <button onclick="window.location.hash='#/register'" class="flex-1 py-2 rounded-xl text-xs font-bold transition ${isRegister ? 'bg-white dark:bg-[#112240] text-slate-900 dark:text-white shadow-sm' : 'text-slate-500 dark:text-slate-400 hover:text-slate-900'}">
            Create Account
          </button>
        </div>

        <!-- Auth Form -->
        <form id="auth-form" onsubmit="window.handleAuthSubmit(event, ${isRegister})" class="space-y-4">
          
          ${isRegister ? `
            <!-- Full Name -->
            <div>
              <label class="block text-xs font-bold text-slate-700 dark:text-slate-300 mb-1">Full Name</label>
              <div class="relative">
                <i data-lucide="user" class="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2"></i>
                <input id="auth-name" type="text" required placeholder="Dr. Sarah Johnson" 
                  class="w-full pl-10 pr-4 py-3 rounded-xl bg-slate-50 dark:bg-slate-800/50 border border-slate-200 dark:border-slate-700 text-sm focus:outline-none focus:border-[#18A999] dark:focus:border-[#00F5D4] transition text-slate-900 dark:text-white">
              </div>
            </div>
          ` : ''}

          <!-- Email Address -->
          <div>
            <label class="block text-xs font-bold text-slate-700 dark:text-slate-300 mb-1">Email Address</label>
            <div class="relative">
              <i data-lucide="mail" class="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2"></i>
              <input id="auth-email" type="email" required value="sarah.johnson@familycare.health" 
                class="w-full pl-10 pr-4 py-3 rounded-xl bg-slate-50 dark:bg-slate-800/50 border border-slate-200 dark:border-slate-700 text-sm focus:outline-none focus:border-[#18A999] dark:focus:border-[#00F5D4] transition text-slate-900 dark:text-white">
            </div>
          </div>

          <!-- Role Selection -->
          <div>
            <label class="block text-xs font-bold text-slate-700 dark:text-slate-300 mb-1">User Role</label>
            <select id="auth-role" class="w-full px-4 py-3 rounded-xl bg-slate-50 dark:bg-slate-800/50 border border-slate-200 dark:border-slate-700 text-sm focus:outline-none focus:border-[#18A999] dark:focus:border-[#00F5D4] transition text-slate-900 dark:text-white font-medium">
              <option value="FAMILY_ADMIN" selected>Family Admin (Full Access & Vault Owner)</option>
              <option value="CAREGIVER">Caregiver (Assigned Patient Monitoring)</option>
              <option value="FAMILY_MEMBER">Family Member (Personal Vitals Only)</option>
            </select>
          </div>

          <!-- Password Field -->
          <div>
            <div class="flex justify-between items-center mb-1">
              <label class="text-xs font-bold text-slate-700 dark:text-slate-300">Password</label>
              ${!isRegister ? `
                <a href="javascript:void(0)" onclick="window.showToast('Password reset relay sent to registered email.', 'info')" class="text-[11px] font-semibold text-[#18A999] dark:text-[#00F5D4] hover:underline">
                  Forgot Password?
                </a>
              ` : ''}
            </div>
            <div class="relative">
              <i data-lucide="lock" class="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2"></i>
              <input id="auth-password" type="password" required value="Password123!" oninput="window.evaluatePasswordStrength(this.value)"
                class="w-full pl-10 pr-4 py-3 rounded-xl bg-slate-50 dark:bg-slate-800/50 border border-slate-200 dark:border-slate-700 text-sm focus:outline-none focus:border-[#18A999] dark:focus:border-[#00F5D4] transition text-slate-900 dark:text-white">
            </div>
            
            <!-- Password Strength Meter -->
            <div id="password-meter-container" class="mt-2 space-y-1">
              <div class="flex justify-between text-[11px]">
                <span class="text-slate-400">Security Strength:</span>
                <span id="password-strength-label" class="font-bold text-emerald-500">Strong</span>
              </div>
              <div class="h-1.5 w-full bg-slate-200 dark:bg-slate-700 rounded-full overflow-hidden">
                <div id="password-strength-bar" class="h-full bg-emerald-500 w-4/5 transition-all duration-300"></div>
              </div>
              <p class="text-[10px] text-slate-400">Min. 8 chars with mixed case, numbers & symbols.</p>
            </div>
          </div>

          <!-- Remember Me Checkbox -->
          <div class="flex items-center gap-2 pt-1">
            <input type="checkbox" id="auth-remember" checked class="rounded border-slate-300 dark:border-slate-700 text-[#18A999] focus:ring-[#18A999]">
            <label for="auth-remember" class="text-xs text-slate-600 dark:text-slate-400 select-none">Remember this browser session</label>
          </div>

          <!-- Submit Button -->
          <button id="auth-submit-btn" type="submit" class="w-full py-3.5 rounded-2xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-sm shadow-xl shadow-[#1769AA]/25 hover:opacity-95 transition flex items-center justify-center gap-2">
            <span id="auth-btn-text">${isRegister ? 'Create Secure Account' : 'Sign In to HealthSphere'}</span>
            <i data-lucide="arrow-right" class="w-4 h-4"></i>
          </button>

        </form>

        <!-- 1-Click Demo Credentials Quick Logins -->
        <div class="mt-8 pt-6 border-t border-slate-100 dark:border-slate-800">
          <div class="text-center text-xs font-bold text-slate-400 uppercase tracking-wider mb-3">
            Quick 1-Click Demo Access
          </div>
          <div class="grid grid-cols-2 gap-2">
            <button onclick="window.quickDemoLogin('FAMILY_ADMIN')" class="p-2.5 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-bold text-slate-700 dark:text-slate-300 hover:border-[#1769AA] hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition text-center">
              👤 Family Admin
            </button>
            <button onclick="window.quickDemoLogin('CAREGIVER')" class="p-2.5 rounded-xl border border-slate-200 dark:border-slate-700 text-xs font-bold text-slate-700 dark:text-slate-300 hover:border-[#18A999] hover:text-[#18A999] dark:hover:text-[#00F5D4] transition text-center">
              🩺 Caregiver
            </button>
          </div>
        </div>

      </div>

    </div>
  `;
}
