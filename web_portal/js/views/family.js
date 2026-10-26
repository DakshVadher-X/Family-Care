/**
 * Family Health Circle View
 * Manage multi-generational family profiles, emergency contacts,
 * blood groups, allergies, and caregiver assignments.
 */

import { store } from '../store.js';

export function renderFamily() {
  return `
    <div class="space-y-8">
      
      <!-- Top Title & Action Bar -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 class="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white tracking-tight">Family Health Circle</h1>
          <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
            Manage multi-generational dependents, blood groups, chronic allergies, and assigned caregivers.
          </p>
        </div>
        <button onclick="window.openAddMemberModal()" class="px-5 py-3 rounded-2xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-xs shadow-lg shadow-[#1769AA]/25 hover:opacity-95 transition flex items-center justify-center gap-2">
          <i data-lucide="user-plus" class="w-4 h-4"></i>
          <span>Add Family Member</span>
        </button>
      </div>

      <!-- Member Cards Grid -->
      <div class="grid grid-cols-1 md:grid-cols-2 gap-6">
        ${store.familyMembers.map(member => `
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 sm:p-7 space-y-6 hover:border-[#18A999]/40 transition">
            
            <!-- Member Header -->
            <div class="flex items-start justify-between gap-4">
              <div class="flex items-center gap-4">
                <img src="${member.avatar}" class="w-16 h-16 rounded-2xl object-cover ring-2 ring-[#18A999]/30" alt="Avatar">
                <div>
                  <div class="flex items-center gap-2">
                    <h3 class="text-lg font-bold text-slate-900 dark:text-white">${member.name}</h3>
                    <span class="text-xs px-2 py-0.5 rounded-full bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] font-bold">
                      ${member.relation}
                    </span>
                  </div>
                  <div class="text-xs text-slate-500 dark:text-slate-400 mt-1">
                    Age: <strong class="text-slate-800 dark:text-slate-200">${member.age} yrs</strong> • Blood: <strong class="text-[#FF6B6B]">${member.bloodType}</strong>
                  </div>
                </div>
              </div>

              <span class="text-xs font-bold px-3 py-1 rounded-full ${member.statusColor === 'emerald' ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400' : 'bg-amber-500/15 text-amber-600 dark:text-amber-400'}">
                ${member.status}
              </span>
            </div>

            <!-- Health Snapshot Strip -->
            <div class="p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/60 dark:border-slate-700/60 grid grid-cols-3 gap-2 text-center">
              <div>
                <div class="text-[10px] uppercase font-semibold text-slate-400">Heart Rate</div>
                <div class="text-sm font-bold text-slate-800 dark:text-white mt-0.5">${member.vitals.hr}</div>
              </div>
              <div>
                <div class="text-[10px] uppercase font-semibold text-slate-400">Blood Pressure</div>
                <div class="text-sm font-bold text-slate-800 dark:text-white mt-0.5">${member.vitals.bp}</div>
              </div>
              <div>
                <div class="text-[10px] uppercase font-semibold text-slate-400">Oxygen (SpO2)</div>
                <div class="text-sm font-bold text-[#18A999] dark:text-[#00F5D4] mt-0.5">${member.vitals.spo2}</div>
              </div>
            </div>

            <!-- Allergies & Chronic Conditions -->
            <div class="space-y-3">
              <div>
                <div class="text-[11px] font-bold text-slate-500 dark:text-slate-400 uppercase tracking-wider mb-1.5">Allergies</div>
                <div class="flex flex-wrap gap-1.5">
                  ${member.allergies.map(a => `
                    <span class="text-xs px-2.5 py-0.5 rounded-lg bg-red-500/10 text-red-600 dark:text-red-400 font-medium">
                      ${a}
                    </span>
                  `).join('')}
                </div>
              </div>

              <div>
                <div class="text-[11px] font-bold text-slate-500 dark:text-slate-400 uppercase tracking-wider mb-1.5">Chronic Conditions</div>
                <div class="flex flex-wrap gap-1.5">
                  ${member.conditions.map(c => `
                    <span class="text-xs px-2.5 py-0.5 rounded-lg bg-slate-200 dark:bg-slate-700 text-slate-700 dark:text-slate-300 font-medium">
                      ${c}
                    </span>
                  `).join('')}
                </div>
              </div>
            </div>

            <!-- Assigned Caregiver & Action Footer -->
            <div class="pt-4 border-t border-slate-100 dark:border-slate-800 flex items-center justify-between text-xs">
              <div>
                <span class="text-slate-400">Caregiver: </span>
                <span class="font-bold text-slate-800 dark:text-slate-200">${member.assignedCaregiver}</span>
              </div>

              <div class="flex items-center gap-2">
                <button onclick="window.showToast('Calling primary emergency contact for ${member.name}...', 'info')" class="px-3 py-1.5 rounded-xl border border-slate-300 dark:border-slate-700 hover:border-[#18A999] hover:text-[#18A999] font-bold transition flex items-center gap-1.5">
                  <i data-lucide="phone" class="w-3.5 h-3.5"></i>
                  <span>Call Contact</span>
                </button>
                <a href="#/records" class="px-3 py-1.5 rounded-xl bg-[#1769AA]/10 hover:bg-[#1769AA]/20 text-[#1769AA] dark:text-[#00F5D4] font-bold transition flex items-center gap-1.5">
                  <i data-lucide="file-text" class="w-3.5 h-3.5"></i>
                  <span>Vault</span>
                </a>
              </div>
            </div>

          </div>
        `).join('')}
      </div>

    </div>
  `;
}
