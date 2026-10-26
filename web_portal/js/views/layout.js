/**
 * Authenticated Layout Component
 * Provides responsive sidebar, top navbar with role badge, theme toggle, and notification bell.
 */

import { store } from '../store.js';
import { api } from '../api.js';

export function renderLayout(contentHtml, activeRoute) {
  const user = store.currentUser || { name: 'Dr. Sarah Johnson', role: 'FAMILY_ADMIN', email: 'sarah@familycare.health' };
  const isDark = store.theme === 'dark';
  const adherence = store.getAdherenceRate();
  const unreadNotifs = store.notifications.filter(n => !n.read).length;

  const navItems = [
    { route: '#/dashboard', label: 'Overview', icon: 'layout-dashboard' },
    { route: '#/family-members', label: 'Family Circle', icon: 'users', count: store.familyMembers.length },
    { route: '#/medicines', label: 'Medications', icon: 'pill', badge: `${adherence}%` },
    { route: '#/appointments', label: 'Appointments', icon: 'calendar', count: store.appointments.length },
    { route: '#/records', label: 'Records Vault', icon: 'file-text', count: store.records.length },
    { route: '#/profile', label: 'Emergency Profile', icon: 'shield-alert' }
  ];

  return `
    <div class="min-h-screen flex bg-[#F5F9FC] dark:bg-[#0A1120] text-[#0F172A] dark:text-[#F8FAFC]">
      
      <!-- Mobile Sidebar Backdrop -->
      <div id="sidebar-backdrop" class="fixed inset-0 bg-black/50 z-40 lg:hidden hidden transition-opacity" onclick="window.toggleMobileSidebar()"></div>

      <!-- Left Navigation Sidebar -->
      <aside id="sidebar" class="fixed inset-y-0 left-0 z-50 w-72 bg-white dark:bg-[#0F1A2E] border-r border-slate-200 dark:border-slate-800 flex flex-col transform -translate-x-full lg:translate-x-0 transition-transform duration-300 ease-in-out">
        
        <!-- Brand Header -->
        <div class="h-20 flex items-center justify-between px-6 border-b border-slate-100 dark:border-slate-800/80">
          <a href="#/" class="flex items-center gap-3">
            <div class="w-11 h-11 rounded-full bg-gradient-to-tr from-[#18A999] via-[#1769AA] to-[#028090] p-[2.5px] shadow-lg shadow-[#18A999]/20 flex items-center justify-center">
              <div class="w-full h-full rounded-full bg-[#0A1120] flex items-center justify-center">
                <i data-lucide="shield" class="w-5 h-5 text-[#00F5D4]"></i>
              </div>
            </div>
            <div>
              <div class="font-extrabold text-lg tracking-tight bg-gradient-to-r from-[#1769AA] to-[#18A999] dark:from-white dark:to-[#00F5D4] bg-clip-text text-transparent">FamilyCare</div>
              <div class="text-[10px] font-semibold text-slate-400 dark:text-slate-500 uppercase tracking-wider">HealthSphere Portal</div>
            </div>
          </a>
          <button class="lg:hidden text-slate-400 hover:text-slate-600 dark:hover:text-white" onclick="window.toggleMobileSidebar()">
            <i data-lucide="x" class="w-6 h-6"></i>
          </button>
        </div>

        <!-- Role Badge Card -->
        <div class="px-6 py-4">
          <div class="p-3 rounded-2xl bg-gradient-to-r from-[#1769AA]/10 to-[#18A999]/10 border border-[#1769AA]/20 flex items-center justify-between">
            <div class="flex items-center gap-2.5">
              <div class="w-2.5 h-2.5 rounded-full bg-[#18A999] animate-pulse"></div>
              <span class="text-xs font-bold text-[#1769AA] dark:text-[#00F5D4] tracking-wide">${user.role}</span>
            </div>
            <span class="text-[10px] px-2 py-0.5 rounded-full bg-[#18A999]/20 text-[#18A999] dark:text-[#00F5D4] font-semibold">256-bit AES</span>
          </div>
        </div>

        <!-- Navigation Menu -->
        <nav class="flex-1 px-4 space-y-1.5 overflow-y-auto">
          ${navItems.map(item => {
            const isActive = activeRoute === item.route;
            return `
              <a href="${item.route}" 
                class="flex items-center justify-between px-4 py-3 rounded-xl text-sm font-semibold transition-all ${
                  isActive 
                    ? 'bg-[#1769AA] text-white shadow-md shadow-[#1769AA]/25' 
                    : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800/60 hover:text-slate-900 dark:hover:text-white'
                }">
                <div class="flex items-center gap-3">
                  <i data-lucide="${item.icon}" class="w-5 h-5 ${isActive ? 'text-white' : 'text-slate-400 dark:text-slate-500'}"></i>
                  <span>${item.label}</span>
                </div>
                ${item.badge ? `
                  <span class="text-xs px-2 py-0.5 rounded-full font-bold ${
                    isActive ? 'bg-white/20 text-white' : 'bg-[#18A999]/15 text-[#18A999] dark:text-[#00F5D4]'
                  }">${item.badge}</span>
                ` : ''}
                ${item.count !== undefined ? `
                  <span class="text-xs font-medium ${isActive ? 'text-white/80' : 'text-slate-400 dark:text-slate-500'}">${item.count}</span>
                ` : ''}
              </a>
            `;
          }).join('')}
        </nav>

        <!-- Mobile App Pairing Banner -->
        <div class="p-4 mx-4 mb-4 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/80 dark:border-slate-800">
          <div class="flex items-center gap-3 mb-2">
            <div class="p-2 rounded-xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4]">
              <i data-lucide="smartphone" class="w-5 h-5"></i>
            </div>
            <div>
              <div class="text-xs font-bold text-slate-800 dark:text-white">Flutter App Sync</div>
              <div class="text-[11px] text-slate-500 dark:text-slate-400">Pair your Android / iOS app</div>
            </div>
          </div>
          <a href="#/" class="block w-full text-center py-2 rounded-lg bg-[#18A999]/15 hover:bg-[#18A999]/25 text-[#18A999] dark:text-[#00F5D4] text-xs font-bold transition">
            Scan Pairing Code
          </a>
        </div>

        <!-- User Footer & Logout -->
        <div class="p-4 border-t border-slate-100 dark:border-slate-800/80 flex items-center justify-between">
          <a href="#/profile" class="flex items-center gap-3 min-w-0">
            <img src="${user.avatar || 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=150&auto=format&fit=crop&q=80'}" class="w-10 h-10 rounded-full object-cover ring-2 ring-[#18A999]/30" alt="Avatar">
            <div class="min-w-0">
              <div class="text-xs font-bold truncate text-slate-900 dark:text-white">${user.name}</div>
              <div class="text-[11px] truncate text-slate-500 dark:text-slate-400">${user.email}</div>
            </div>
          </a>
          <button onclick="window.handleLogout()" title="Log Out" class="p-2 rounded-lg text-slate-400 hover:text-red-500 hover:bg-red-500/10 transition">
            <i data-lucide="log-out" class="w-5 h-5"></i>
          </button>
        </div>
      </aside>

      <!-- Main Layout Container (Offset by sidebar width on desktop) -->
      <div class="flex-1 flex flex-col min-w-0 lg:pl-72">
        
        <!-- Top Navbar -->
        <header class="sticky top-0 z-30 h-20 bg-white/80 dark:bg-[#0F1A2E]/80 backdrop-blur-md border-b border-slate-200/80 dark:border-slate-800 px-6 lg:px-10 flex items-center justify-between">
          
          <div class="flex items-center gap-4">
            <button class="lg:hidden p-2 rounded-lg text-slate-500 hover:bg-slate-100 dark:hover:bg-slate-800" onclick="window.toggleMobileSidebar()">
              <i data-lucide="menu" class="w-6 h-6"></i>
            </button>
            
            <div class="hidden sm:flex items-center gap-2 px-3 py-1.5 rounded-full ${api.isLiveBackend ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20' : 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border border-amber-500/20'}">
              <span class="w-2 h-2 rounded-full ${api.isLiveBackend ? 'bg-emerald-500' : 'bg-amber-500 animate-ping'}"></span>
              <span class="text-xs font-semibold">${api.isLiveBackend ? 'Live Backend (Port 8081)' : 'Offline Vault Mode (Local Sync)'}</span>
            </div>
          </div>

          <!-- Right Action Controls -->
          <div class="flex items-center gap-3">
            
            <!-- Dark / Light Mode Switcher -->
            <button onclick="window.toggleTheme()" class="p-2.5 rounded-xl border border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition" title="Toggle Dark/Light Mode">
              <i data-lucide="${isDark ? 'sun' : 'moon'}" class="w-5 h-5"></i>
            </button>

            <!-- Notifications Dropdown Trigger -->
            <div class="relative">
              <button onclick="window.toggleNotifications()" class="relative p-2.5 rounded-xl border border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition">
                <i data-lucide="bell" class="w-5 h-5"></i>
                ${unreadNotifs > 0 ? `
                  <span class="absolute top-1.5 right-1.5 w-2.5 h-2.5 bg-[#FF6B6B] rounded-full ring-2 ring-white dark:ring-[#0F1A2E]"></span>
                ` : ''}
              </button>

              <!-- Notifications Panel -->
              <div id="notifications-panel" class="hidden absolute right-0 mt-3 w-80 sm:w-96 rounded-2xl bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-700 shadow-2xl z-50 p-4">
                <div class="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-slate-800">
                  <span class="font-bold text-sm">Notifications & Alerts</span>
                  <span class="text-xs font-semibold text-[#18A999]">${store.notifications.length} Total</span>
                </div>
                <div class="divide-y divide-slate-100 dark:divide-slate-800 max-h-80 overflow-y-auto">
                  ${store.notifications.map(n => `
                    <div class="py-3 flex gap-3 items-start">
                      <div class="w-2 h-2 rounded-full mt-1.5 ${n.type === 'warning' ? 'bg-[#FF6B6B]' : (n.type === 'success' ? 'bg-[#18A999]' : 'bg-[#1769AA]')}"></div>
                      <div class="flex-1">
                        <div class="text-xs font-bold text-slate-800 dark:text-white">${n.title}</div>
                        <div class="text-xs text-slate-500 dark:text-slate-400 mt-0.5">${n.message}</div>
                        <div class="text-[10px] text-slate-400 mt-1">${n.time}</div>
                      </div>
                    </div>
                  `).join('')}
                </div>
              </div>
            </div>

            <!-- Emergency Quick SOS Action Button -->
            <button onclick="window.triggerSosModal()" class="px-4 py-2 rounded-xl bg-gradient-to-r from-red-600 to-[#FF6B6B] text-white text-xs font-bold shadow-lg shadow-red-500/20 hover:opacity-90 transition flex items-center gap-1.5">
              <i data-lucide="alert-triangle" class="w-4 h-4"></i>
              <span>SOS Alert</span>
            </button>

          </div>
        </header>

        <!-- Main Workspace Body -->
        <main class="flex-1 p-6 lg:p-10">
          ${contentHtml}
        </main>
      </div>

    </div>
  `;
}
