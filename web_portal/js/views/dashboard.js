/**
 * Dashboard Overview View
 * Displays high-level stats, wellness status, live vitals summary,
 * interactive SOS emergency beacon, and today's pill checklist.
 */

import { store } from '../store.js';

export function renderDashboard() {
  const adherence = store.getAdherenceRate();
  const takenCount = store.medicines.filter(m => m.status === 'TAKEN').length;
  const totalMeds = store.medicines.length;

  return `
    <div class="space-y-8">
      
      <!-- Top Welcome Banner & Emergency SOS -->
      <div class="relative overflow-hidden rounded-3xl bg-gradient-to-r from-[#00A896] via-[#1769AA] to-[#028090] text-white p-8 sm:p-10 shadow-2xl shadow-[#1769AA]/20">
        
        <!-- Ambient decorative shapes -->
        <div class="absolute -right-10 -bottom-10 w-64 h-64 rounded-full bg-white/10 blur-2xl pointer-events-none"></div>

        <div class="relative z-10 flex flex-col md:flex-row md:items-center justify-between gap-6">
          <div class="space-y-2">
            <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-white/20 text-xs font-bold tracking-wider uppercase">
              <span class="w-2 h-2 rounded-full bg-[#00F5D4] animate-ping"></span>
              Family Health Vault Connected
            </div>
            <h1 class="text-2xl sm:text-4xl font-extrabold tracking-tight">
              Johnson Family Health Circle
            </h1>
            <p class="text-sm text-white/80 max-w-xl">
              All 4 member telemetry monitors are currently active. Real-time encryption validated with Flutter mobile clients.
            </p>
          </div>

          <!-- Emergency SOS Trigger Button -->
          <div class="flex items-center gap-3">
            <button onclick="window.triggerSosModal()" class="px-6 py-4 rounded-2xl bg-[#FF6B6B] hover:bg-red-600 text-white font-black text-sm shadow-xl shadow-red-900/30 flex items-center gap-3 transition transform hover:scale-105 active:scale-95">
              <i data-lucide="alert-octagon" class="w-6 h-6 animate-bounce"></i>
              <span>TRIGGER SOS HELP</span>
            </button>
          </div>
        </div>

        <!-- Mini Stats Ribbon -->
        <div class="mt-8 pt-6 border-t border-white/15 grid grid-cols-2 sm:grid-cols-4 gap-4">
          <div>
            <div class="text-xs text-white/70">Family Wellness</div>
            <div class="text-2xl font-black mt-0.5">98% <span class="text-xs font-normal text-[#00F5D4]">Optimal</span></div>
          </div>
          <div>
            <div class="text-xs text-white/70">Pill Adherence</div>
            <div class="text-2xl font-black mt-0.5">${adherence}% <span class="text-xs font-normal text-white/70">Today</span></div>
          </div>
          <div>
            <div class="text-xs text-white/70">Upcoming Visit</div>
            <div class="text-2xl font-black mt-0.5">Today <span class="text-xs font-normal text-white/70">4:30 PM</span></div>
          </div>
          <div>
            <div class="text-xs text-white/70">Vault Storage</div>
            <div class="text-2xl font-black mt-0.5">16.6 MB <span class="text-xs font-normal text-[#00F5D4]">Encrypted</span></div>
          </div>
        </div>

      </div>

      <!-- 4 Primary Stat Cards Grid -->
      <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-6">
        
        <!-- Card 1: Family Members -->
        <a href="#/family-members" class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition flex flex-col justify-between">
          <div class="flex items-center justify-between">
            <div class="w-12 h-12 rounded-2xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center">
              <i data-lucide="users" class="w-6 h-6"></i>
            </div>
            <span class="text-xs font-bold px-2.5 py-1 rounded-full bg-emerald-500/10 text-emerald-600 dark:text-emerald-400">All Synced</span>
          </div>
          <div class="mt-4">
            <div class="text-3xl font-black text-slate-900 dark:text-white">${store.familyMembers.length}</div>
            <div class="text-xs text-slate-500 dark:text-slate-400 mt-1 font-semibold">Active Family Members</div>
          </div>
        </a>

        <!-- Card 2: Medicines Today -->
        <a href="#/medicines" class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition flex flex-col justify-between">
          <div class="flex items-center justify-between">
            <div class="w-12 h-12 rounded-2xl bg-[#18A999]/10 text-[#18A999] dark:text-[#00F5D4] flex items-center justify-center">
              <i data-lucide="pill" class="w-6 h-6"></i>
            </div>
            <span class="text-xs font-bold px-2.5 py-1 rounded-full bg-[#18A999]/10 text-[#18A999] dark:text-[#00F5D4]">${adherence}%</span>
          </div>
          <div class="mt-4">
            <div class="text-3xl font-black text-slate-900 dark:text-white">${takenCount} / ${totalMeds}</div>
            <div class="text-xs text-slate-500 dark:text-slate-400 mt-1 font-semibold">Daily Doses Taken</div>
          </div>
        </a>

        <!-- Card 3: Appointments -->
        <a href="#/appointments" class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition flex flex-col justify-between">
          <div class="flex items-center justify-between">
            <div class="w-12 h-12 rounded-2xl bg-[#028090]/10 text-[#028090] dark:text-[#00F5D4] flex items-center justify-center">
              <i data-lucide="calendar" class="w-6 h-6"></i>
            </div>
            <span class="text-xs font-bold px-2.5 py-1 rounded-full bg-blue-500/10 text-blue-600 dark:text-blue-400">Next: 4:30 PM</span>
          </div>
          <div class="mt-4">
            <div class="text-3xl font-black text-slate-900 dark:text-white">${store.appointments.length}</div>
            <div class="text-xs text-slate-500 dark:text-slate-400 mt-1 font-semibold">Scheduled Consultations</div>
          </div>
        </a>

        <!-- Card 4: Stored Records -->
        <a href="#/records" class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition flex flex-col justify-between">
          <div class="flex items-center justify-between">
            <div class="w-12 h-12 rounded-2xl bg-indigo-500/10 text-indigo-500 flex items-center justify-center">
              <i data-lucide="file-check" class="w-6 h-6"></i>
            </div>
            <span class="text-xs font-bold px-2.5 py-1 rounded-full bg-indigo-500/10 text-indigo-500">AES-256</span>
          </div>
          <div class="mt-4">
            <div class="text-3xl font-black text-slate-900 dark:text-white">${store.records.length}</div>
            <div class="text-xs text-slate-500 dark:text-slate-400 mt-1 font-semibold">Encrypted Vault Files</div>
          </div>
        </a>

      </div>

      <!-- Main Workspace Split: Today's Med Checklist & Family Telemetry -->
      <div class="grid lg:grid-cols-12 gap-8">
        
        <!-- Left: Today's Pill Schedule with 1-Click Toggle -->
        <div class="lg:col-span-7 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 sm:p-8">
          <div class="flex items-center justify-between mb-6">
            <div>
              <h3 class="text-lg font-bold text-slate-900 dark:text-white">Today's Medication Tracker</h3>
              <p class="text-xs text-slate-500 dark:text-slate-400">Click checkboxes to mark doses as completed in real time</p>
            </div>
            <a href="#/medicines" class="text-xs font-bold text-[#18A999] dark:text-[#00F5D4] hover:underline flex items-center gap-1">
              <span>View All</span>
              <i data-lucide="chevron-right" class="w-4 h-4"></i>
            </a>
          </div>

          <!-- Progress Bar -->
          <div class="mb-6 space-y-2">
            <div class="flex justify-between text-xs font-semibold">
              <span class="text-slate-500">Household Adherence</span>
              <span class="text-[#18A999] dark:text-[#00F5D4]">${adherence}%</span>
            </div>
            <div class="h-2.5 w-full bg-slate-100 dark:bg-slate-800 rounded-full overflow-hidden">
              <div class="h-full bg-gradient-to-r from-[#1769AA] to-[#18A999] rounded-full transition-all duration-500" style="width: ${adherence}%"></div>
            </div>
          </div>

          <!-- Pills List -->
          <div class="space-y-3">
            ${store.medicines.map(m => `
              <div class="p-4 rounded-2xl border ${m.status === 'TAKEN' ? 'bg-emerald-500/5 border-emerald-500/30' : 'bg-slate-50 dark:bg-slate-800/40 border-slate-200 dark:border-slate-700/80'} flex items-center justify-between transition hover:shadow-md">
                <div class="flex items-center gap-3.5">
                  <button onclick="window.togglePillStatus('${m.id}')" class="w-8 h-8 rounded-xl flex items-center justify-center transition ${m.status === 'TAKEN' ? 'bg-[#18A999] text-white shadow-sm' : 'border-2 border-slate-300 dark:border-slate-600 text-transparent hover:border-[#18A999]'}">
                    <i data-lucide="check" class="w-5 h-5"></i>
                  </button>
                  <div>
                    <div class="text-sm font-bold ${m.status === 'TAKEN' ? 'line-through text-slate-400' : 'text-slate-900 dark:text-white'}">
                      ${m.name} <span class="text-xs font-normal text-slate-500">(${m.dosage})</span>
                    </div>
                    <div class="text-xs text-slate-500 dark:text-slate-400">
                      ${m.forMember} • ${m.slot} (${m.time}) • <span class="italic text-slate-400">${m.instructions}</span>
                    </div>
                  </div>
                </div>
                <div class="text-right">
                  <span class="text-xs font-bold px-2.5 py-1 rounded-full ${m.status === 'TAKEN' ? 'bg-emerald-500/20 text-emerald-600 dark:text-emerald-400' : 'bg-amber-500/20 text-amber-600 dark:text-amber-400'}">
                    ${m.status}
                  </span>
                  ${m.updatedAt ? `<div class="text-[10px] text-slate-400 mt-1">Logged ${m.updatedAt}</div>` : ''}
                </div>
              </div>
            `).join('')}
          </div>
        </div>

        <!-- Right: Family Telemetry & Telehealth Notice -->
        <div class="lg:col-span-5 space-y-8">
          
          <!-- Upcoming Telehealth Card -->
          <div class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl space-y-4">
            <div class="flex items-center justify-between">
              <span class="text-xs font-bold uppercase tracking-wider text-[#1769AA] dark:text-[#00F5D4]">Next Consultation</span>
              <span class="text-xs font-bold px-2.5 py-0.5 rounded-full bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">Ready</span>
            </div>

            <div class="flex items-center gap-4">
              <div class="w-14 h-14 rounded-2xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center">
                <i data-lucide="video" class="w-7 h-7"></i>
              </div>
              <div>
                <h4 class="font-bold text-base text-slate-900 dark:text-white">Dr. Emily Vance</h4>
                <p class="text-xs text-slate-500 dark:text-slate-400">Cardiology Specialist • Today at 04:30 PM</p>
                <span class="text-xs font-semibold text-[#18A999] dark:text-[#00F5D4]">For: Grandma Rose (BP review)</span>
              </div>
            </div>

            <button onclick="window.showToast('Starting secure HIPAA-compliant video session with Dr. Vance...', 'info')" class="w-full py-3 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-sm shadow-md shadow-[#1769AA]/20 hover:opacity-95 transition flex items-center justify-center gap-2">
              <i data-lucide="video" class="w-4 h-4"></i>
              <span>Enter Telehealth Room #24</span>
            </button>
          </div>

          <!-- Family Health Glance -->
          <div class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl space-y-4">
            <div class="flex items-center justify-between">
              <h3 class="font-bold text-base text-slate-900 dark:text-white">Family Vitals Glance</h3>
              <a href="#/family-members" class="text-xs font-bold text-[#18A999] dark:text-[#00F5D4] hover:underline">Manage</a>
            </div>

            <div class="space-y-3">
              ${store.familyMembers.map(member => `
                <div class="p-3 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/70 dark:border-slate-700/60 flex items-center justify-between">
                  <div class="flex items-center gap-3">
                    <img src="${member.avatar}" class="w-10 h-10 rounded-full object-cover ring-1 ring-[#18A999]/30" alt="Avatar">
                    <div>
                      <div class="text-xs font-bold text-slate-900 dark:text-white flex items-center gap-1.5">
                        <span>${member.name}</span>
                        <span class="text-[10px] font-normal text-slate-400">(${member.relation})</span>
                      </div>
                      <div class="text-[11px] text-slate-500 dark:text-slate-400">
                        HR: ${member.vitals.hr} • BP: ${member.vitals.bp}
                      </div>
                    </div>
                  </div>
                  <span class="text-[10px] font-bold px-2 py-0.5 rounded-full ${member.statusColor === 'emerald' ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400' : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'}">
                    ${member.status}
                  </span>
                </div>
              `).join('')}
            </div>
          </div>

        </div>

      </div>

    </div>
  `;
}
