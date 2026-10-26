/**
 * Doctor Consultations & Appointments View
 * Calendar & List view toggle, appointment cards with specialties,
 * and Book Consultation modal.
 */

import { store } from '../store.js';

let activeViewMode = 'list'; // 'list' | 'calendar'

export function setAppointmentViewMode(mode) {
  activeViewMode = mode;
  const container = document.getElementById('app');
  if (container) {
    const mainSlot = container.querySelector('main');
    if (mainSlot) {
      mainSlot.innerHTML = renderAppointments();
      if (window.lucide) window.lucide.createIcons();
    }
  }
}

export function renderAppointments() {
  return `
    <div class="space-y-8">
      
      <!-- Top Title & Action Bar -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 class="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white tracking-tight">Doctor Consultations</h1>
          <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
            Manage upcoming Telehealth video rooms and clinic appointments for your family members.
          </p>
        </div>
        
        <div class="flex items-center gap-3">
          <!-- List / Calendar View Toggle -->
          <div class="flex p-1 bg-slate-200/80 dark:bg-slate-800 rounded-xl">
            <button onclick="window.setApptView('list')" class="px-3 py-1.5 rounded-lg text-xs font-bold transition ${activeViewMode === 'list' ? 'bg-white dark:bg-[#112240] text-slate-900 dark:text-white shadow-sm' : 'text-slate-500 hover:text-slate-900'}">
              List View
            </button>
            <button onclick="window.setApptView('calendar')" class="px-3 py-1.5 rounded-lg text-xs font-bold transition ${activeViewMode === 'calendar' ? 'bg-white dark:bg-[#112240] text-slate-900 dark:text-white shadow-sm' : 'text-slate-500 hover:text-slate-900'}">
              Calendar
            </button>
          </div>

          <button onclick="window.openBookAppointmentModal()" class="px-5 py-2.5 rounded-2xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-xs shadow-lg shadow-[#1769AA]/25 hover:opacity-95 transition flex items-center gap-2">
            <i data-lucide="calendar-plus" class="w-4 h-4"></i>
            <span>Book Appointment</span>
          </button>
        </div>
      </div>

      ${activeViewMode === 'list' ? `
        <!-- List View Cards -->
        <div class="space-y-4">
          ${store.appointments.map(appt => `
            <div class="p-6 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl flex flex-col md:flex-row md:items-center justify-between gap-6 hover:border-[#18A999]/40 transition">
              
              <div class="flex items-start gap-4">
                <div class="w-14 h-14 rounded-2xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center flex-shrink-0">
                  <i data-lucide="${appt.type.includes('Video') ? 'video' : 'building-2'}" class="w-7 h-7"></i>
                </div>

                <div class="space-y-1">
                  <div class="flex items-center gap-2.5 flex-wrap">
                    <h3 class="text-lg font-bold text-slate-900 dark:text-white">${appt.doctorName}</h3>
                    <span class="text-xs px-2.5 py-0.5 rounded-full bg-[#18A999]/15 text-[#18A999] dark:text-[#00F5D4] font-bold">
                      ${appt.specialty}
                    </span>
                    <span class="text-xs px-2.5 py-0.5 rounded-full bg-slate-100 dark:bg-slate-800 text-slate-600 dark:text-slate-300 font-semibold">
                      ${appt.type}
                    </span>
                  </div>

                  <div class="text-xs text-slate-500 dark:text-slate-400">
                    Patient: <strong class="text-slate-800 dark:text-slate-200">${appt.forMember}</strong> • Date: <strong>${appt.date}</strong> at <strong>${appt.time}</strong>
                  </div>

                  <div class="text-xs text-slate-600 dark:text-slate-300 flex items-center gap-1.5 pt-1">
                    <i data-lucide="map-pin" class="w-3.5 h-3.5 text-[#1769AA]"></i>
                    <span>${appt.location}</span>
                  </div>

                  ${appt.notes ? `
                    <div class="text-xs text-slate-400 italic pt-1">
                      Note: "${appt.notes}"
                    </div>
                  ` : ''}
                </div>
              </div>

              <!-- Action Controls -->
              <div class="flex items-center gap-3 self-end md:self-center">
                ${appt.type.includes('Video') ? `
                  <button onclick="window.showToast('Launching secure video room with ${appt.doctorName}...', 'info')" class="px-4 py-2.5 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-xs shadow-md shadow-[#1769AA]/20 hover:opacity-95 transition flex items-center gap-1.5">
                    <i data-lucide="video" class="w-4 h-4"></i>
                    <span>Join Call</span>
                  </button>
                ` : ''}
                <button onclick="window.showToast('Reschedule notice dispatched to ${appt.doctorName}\\'s clinical scheduler.', 'info')" class="px-3.5 py-2 rounded-xl border border-slate-300 dark:border-slate-700 hover:border-[#1769AA] text-xs font-bold transition">
                  Reschedule
                </button>
                <button onclick="window.cancelAppointment('${appt.id}')" class="px-3 py-2 rounded-xl border border-slate-300 dark:border-slate-700 hover:border-red-500 text-red-500 text-xs font-bold transition">
                  Cancel
                </button>
              </div>

            </div>
          `).join('')}
        </div>
      ` : `
        <!-- Calendar View (September 2026) -->
        <div class="p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl space-y-6">
          <div class="flex items-center justify-between">
            <h3 class="font-bold text-lg text-slate-900 dark:text-white">September 2026 Schedule</h3>
            <div class="flex items-center gap-2">
              <span class="w-3 h-3 rounded-full bg-[#18A999]"></span>
              <span class="text-xs text-slate-500 font-semibold">Active Appointment Days</span>
            </div>
          </div>

          <div class="grid grid-cols-7 gap-2 text-center text-xs font-bold text-slate-400 pb-2 border-b border-slate-100 dark:border-slate-800">
            <div>SUN</div><div>MON</div><div>TUE</div><div>WED</div><div>THU</div><div>FRI</div><div>SAT</div>
          </div>

          <div class="grid grid-cols-7 gap-2 text-center text-sm">
            ${Array.from({ length: 30 }, (_, i) => {
              const day = i + 1;
              const hasAppt = day === 13 || day === 14 || day === 18;
              return `
                <div class="h-20 p-1.5 rounded-2xl border ${hasAppt ? 'border-[#18A999] bg-[#18A999]/5 font-bold' : 'border-slate-100 dark:border-slate-800/80'} flex flex-col justify-between">
                  <span class="${hasAppt ? 'text-[#18A999] font-black' : 'text-slate-500'}">${day}</span>
                  ${hasAppt ? `
                    <div class="text-[9px] truncate px-1 py-0.5 rounded bg-[#18A999]/20 text-[#18A999] font-semibold">
                      ${day === 13 ? 'Dr. Vance' : (day === 14 ? 'Dr. Brody' : 'Dr. Patel')}
                    </div>
                  ` : ''}
                </div>
              `;
            }).join('')}
          </div>
        </div>
      `}

    </div>
  `;
}
