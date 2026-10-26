/**
 * Medicine & Dosage Tracker View
 * Multi-dose schedule filtering, interactive PENDING ↔ TAKEN toggle,
 * household adherence progress bar, and Add Medication modal.
 */

import { store } from '../store.js';

let activeMemberFilter = 'All';
let activeSlotFilter = 'All';

export function setMedicineFilters(member, slot) {
  if (member !== undefined) activeMemberFilter = member;
  if (slot !== undefined) activeSlotFilter = slot;
  const container = document.getElementById('app');
  if (container) {
    const mainSlot = container.querySelector('main');
    if (mainSlot) {
      mainSlot.innerHTML = renderMedicines();
      if (window.lucide) window.lucide.createIcons();
    }
  }
}

export function renderMedicines() {
  const adherence = store.getAdherenceRate();
  const takenCount = store.medicines.filter(m => m.status === 'TAKEN').length;
  const totalMeds = store.medicines.length;

  const filteredMeds = store.medicines.filter(m => {
    const memberMatch = activeMemberFilter === 'All' || m.forMember === activeMemberFilter;
    const slotMatch = activeSlotFilter === 'All' || m.slot === activeSlotFilter;
    return memberMatch && slotMatch;
  });

  const members = ['All', ...new Set(store.medicines.map(m => m.forMember))];
  const slots = ['All', 'Morning', 'Afternoon', 'Evening', 'Night'];

  return `
    <div class="space-y-8">
      
      <!-- Top Title & Action Bar -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 class="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white tracking-tight">Medicine & Dosage Tracker</h1>
          <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
            Track multi-dose schedules, verify caregiver confirmations, and monitor real-time adherence.
          </p>
        </div>
        <button onclick="window.openAddMedicineModal()" class="px-5 py-3 rounded-2xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-xs shadow-lg shadow-[#1769AA]/25 hover:opacity-95 transition flex items-center justify-center gap-2">
          <i data-lucide="plus-circle" class="w-4 h-4"></i>
          <span>Add New Prescription</span>
        </button>
      </div>

      <!-- Household Adherence Summary Card -->
      <div class="p-6 sm:p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl grid md:grid-cols-12 gap-6 items-center">
        
        <div class="md:col-span-8 space-y-3">
          <div class="flex items-center justify-between">
            <div>
              <span class="text-xs font-bold text-slate-400 uppercase tracking-wider">Household Daily Adherence</span>
              <h3 class="text-xl font-bold text-slate-900 dark:text-white mt-0.5">${takenCount} of ${totalMeds} Doses Completed</h3>
            </div>
            <div class="text-3xl font-black text-[#18A999] dark:text-[#00F5D4]">${adherence}%</div>
          </div>
          
          <div class="h-3 w-full bg-slate-100 dark:bg-slate-800 rounded-full overflow-hidden">
            <div class="h-full bg-gradient-to-r from-[#1769AA] to-[#18A999] rounded-full transition-all duration-500" style="width: ${adherence}%"></div>
          </div>

          <div class="text-xs text-slate-500 dark:text-slate-400 flex items-center gap-2">
            <i data-lucide="info" class="w-3.5 h-3.5 text-[#18A999]"></i>
            <span>Adherence reflects all scheduled doses recorded on web & synced with the mobile app today.</span>
          </div>
        </div>

        <div class="md:col-span-4 p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/50 border border-slate-200/60 dark:border-slate-700/60 text-center space-y-1">
          <div class="text-xs font-bold text-slate-800 dark:text-slate-200">Next Scheduled Intake</div>
          <div class="text-lg font-black text-[#1769AA] dark:text-[#00F5D4]">08:30 PM (Evening)</div>
          <div class="text-[11px] text-slate-500">Atorvastatin 20mg • Grandma Rose</div>
        </div>

      </div>

      <!-- Filter Controls -->
      <div class="flex flex-col md:flex-row gap-4 justify-between items-start md:items-center">
        
        <!-- Member Filter Pills -->
        <div class="flex flex-wrap items-center gap-2">
          <span class="text-xs font-bold text-slate-400 mr-1">Member:</span>
          ${members.map(mem => `
            <button onclick="window.filterMedicines('${mem}', undefined)" class="px-3.5 py-1.5 rounded-xl text-xs font-bold transition ${activeMemberFilter === mem ? 'bg-[#1769AA] text-white shadow-sm' : 'bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800 text-slate-600 dark:text-slate-300 hover:border-[#1769AA]'}">
              ${mem}
            </button>
          `).join('')}
        </div>

        <!-- Time Slot Filter Pills -->
        <div class="flex flex-wrap items-center gap-2">
          <span class="text-xs font-bold text-slate-400 mr-1">Time Slot:</span>
          ${slots.map(s => `
            <button onclick="window.filterMedicines(undefined, '${s}')" class="px-3.5 py-1.5 rounded-xl text-xs font-bold transition ${activeSlotFilter === s ? 'bg-[#18A999] text-white shadow-sm' : 'bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800 text-slate-600 dark:text-slate-300 hover:border-[#18A999]'}">
              ${s}
            </button>
          `).join('')}
        </div>

      </div>

      <!-- Medicine Cards Grid -->
      <div class="grid grid-cols-1 md:grid-cols-2 gap-5">
        ${filteredMeds.length ? filteredMeds.map(m => `
          <div class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border ${m.status === 'TAKEN' ? 'border-emerald-500/30' : 'border-slate-200/80 dark:border-slate-800'} shadow-xl flex items-start justify-between gap-4 transition hover:shadow-2xl">
            
            <div class="flex items-start gap-4">
              <!-- Interactive Click Toggle Checkbox -->
              <button onclick="window.togglePillStatus('${m.id}')" class="mt-1 w-9 h-9 rounded-xl flex items-center justify-center transition ${m.status === 'TAKEN' ? 'bg-[#18A999] text-white shadow-md shadow-[#18A999]/30' : 'border-2 border-slate-300 dark:border-slate-600 text-transparent hover:border-[#18A999]'}">
                <i data-lucide="check" class="w-5 h-5"></i>
              </button>

              <div class="space-y-1">
                <div class="flex items-center gap-2">
                  <h4 class="text-base font-bold ${m.status === 'TAKEN' ? 'line-through text-slate-400' : 'text-slate-900 dark:text-white'}">${m.name}</h4>
                  <span class="text-xs px-2 py-0.5 rounded-md bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] font-bold">
                    ${m.dosage}
                  </span>
                </div>

                <div class="text-xs font-medium text-slate-500 dark:text-slate-400 flex items-center gap-2">
                  <span>For: <strong>${m.forMember}</strong></span>
                  <span>•</span>
                  <span>${m.slot} (${m.time})</span>
                </div>

                <div class="text-xs text-slate-600 dark:text-slate-300 pt-1 flex items-center gap-1.5">
                  <i data-lucide="alert-circle" class="w-3.5 h-3.5 text-[#18A999]"></i>
                  <span>${m.instructions}</span>
                </div>

                ${m.updatedAt ? `
                  <div class="text-[10px] text-slate-400 pt-1">
                    Logged at ${m.updatedAt} via Verified Caregiver Sync
                  </div>
                ` : ''}
              </div>
            </div>

            <!-- Status Badge & Action -->
            <div class="flex flex-col items-end gap-3">
              <span class="text-xs font-bold px-3 py-1 rounded-full ${m.status === 'TAKEN' ? 'bg-emerald-500/20 text-emerald-600 dark:text-emerald-400' : 'bg-amber-500/20 text-amber-600 dark:text-amber-400'}">
                ${m.status}
              </span>
              <button onclick="window.togglePillStatus('${m.id}')" class="text-xs font-bold text-slate-400 hover:text-[#18A999] transition">
                ${m.status === 'TAKEN' ? 'Mark Pending' : 'Mark Taken'}
              </button>
            </div>

          </div>
        `).join('') : `
          <div class="col-span-2 text-center py-16 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800">
            <i data-lucide="inbox" class="w-10 h-10 text-slate-400 mx-auto mb-3"></i>
            <h4 class="font-bold text-base text-slate-800 dark:text-white">No Prescriptions Found</h4>
            <p class="text-xs text-slate-500 mt-1">Try adjusting your member or time slot filter.</p>
          </div>
        `}
      </div>

    </div>
  `;
}
