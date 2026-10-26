/**
 * FamilyCare Main Application Entrypoint & Global Interaction Handlers
 * Connects Store, Router, Modals, Toasts, Drag & Drop Uploads, and Event Handlers.
 */

import { store } from './store.js';
import { router } from './router.js';

// Initialize Theme
if (store.theme === 'dark') {
  document.documentElement.classList.add('dark');
} else {
  document.documentElement.classList.remove('dark');
}

// Reactively re-render active route when store changes
store.subscribe(() => {
  router.handleRoute();
});

// Initialize router once DOM is ready
document.addEventListener('DOMContentLoaded', () => {
  router.init();
});

/* ==========================================================================
   Toast Notification System
   ========================================================================== */
window.showToast = function(message, type = 'info') {
  const toastRoot = document.getElementById('toast-root');
  if (!toastRoot) return;

  const toast = document.createElement('div');
  const typeStyles = {
    success: 'border-emerald-500/30 bg-emerald-50 text-emerald-800 dark:bg-emerald-950/80 dark:text-emerald-300 dark:border-emerald-700/50',
    warning: 'border-amber-500/30 bg-amber-50 text-amber-800 dark:bg-amber-950/80 dark:text-amber-300 dark:border-amber-700/50',
    error: 'border-rose-500/30 bg-rose-50 text-rose-800 dark:bg-rose-950/80 dark:text-rose-300 dark:border-rose-700/50',
    info: 'border-[#1769AA]/30 bg-blue-50 text-blue-900 dark:bg-[#112240] dark:text-[#00F5D4] dark:border-blue-700/50'
  };

  const icons = {
    success: 'check-circle-2',
    warning: 'alert-triangle',
    error: 'alert-circle',
    info: 'info'
  };

  toast.className = `flex items-center gap-3 px-4 py-3 rounded-2xl border shadow-xl backdrop-blur-md text-xs font-semibold transform transition-all duration-300 translate-y-4 opacity-0 ${typeStyles[type] || typeStyles.info}`;
  toast.innerHTML = `
    <i data-lucide="${icons[type] || 'info'}" class="w-4 h-4 shrink-0"></i>
    <span class="flex-1 leading-snug">${message}</span>
  `;

  toastRoot.appendChild(toast);
  if (window.lucide) window.lucide.createIcons();

  // Animate in
  requestAnimationFrame(() => {
    toast.classList.remove('translate-y-4', 'opacity-0');
  });

  // Auto remove after 3.8 seconds
  setTimeout(() => {
    toast.classList.add('opacity-0', '-translate-y-2');
    setTimeout(() => toast.remove(), 300);
  }, 3800);
};

/* ==========================================================================
   Theme & Global Layout Controls
   ========================================================================== */
window.toggleTheme = function() {
  store.toggleTheme();
};

window.toggleMobileSidebar = function() {
  const sidebar = document.getElementById('mobile-sidebar');
  const backdrop = document.getElementById('sidebar-backdrop');
  if (!sidebar) return;

  const isClosed = sidebar.classList.contains('-translate-x-full');
  if (isClosed) {
    sidebar.classList.remove('-translate-x-full');
    backdrop?.classList.remove('hidden');
  } else {
    sidebar.classList.add('-translate-x-full');
    backdrop?.classList.add('hidden');
  }
};

window.toggleNotifications = function() {
  const dropdown = document.getElementById('notifications-dropdown');
  if (dropdown) {
    dropdown.classList.toggle('hidden');
  }
};

window.handleLogout = function() {
  store.logout();
  window.showToast('Logged out successfully. See you soon!', 'info');
  window.location.hash = '#/login';
};

/* ==========================================================================
   Modal Framework
   ========================================================================== */
window.closeModal = function() {
  const modalRoot = document.getElementById('modal-root');
  if (modalRoot) {
    modalRoot.innerHTML = '';
  }
  if (window._sosTimer) {
    clearInterval(window._sosTimer);
    window._sosTimer = null;
  }
};

window.renderModalShell = function(contentHtml, maxWidth = 'max-w-lg') {
  const modalRoot = document.getElementById('modal-root');
  if (!modalRoot) return;

  modalRoot.innerHTML = `
    <div class="fixed inset-0 z-50 flex items-center justify-center p-4">
      <!-- Backdrop -->
      <div class="fixed inset-0 bg-slate-950/70 backdrop-blur-sm transition-opacity" onclick="window.closeModal()"></div>
      
      <!-- Modal Content Window -->
      <div class="relative w-full ${maxWidth} rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800 shadow-2xl overflow-hidden z-10 animate-in fade-in zoom-in-95 duration-200">
        ${contentHtml}
      </div>
    </div>
  `;

  if (window.lucide) window.lucide.createIcons();
};

/* ==========================================================================
   SOS Safety Emergency Countdown Modal
   ========================================================================== */
window.triggerSosModal = function() {
  let countdown = 5;

  const modalHtml = `
    <div class="p-6 sm:p-8 text-center space-y-6">
      <!-- Flashing Siren Graphic -->
      <div class="relative w-20 h-20 mx-auto">
        <div class="absolute inset-0 rounded-full bg-rose-600/30 animate-ping"></div>
        <div class="relative w-20 h-20 rounded-full bg-rose-600 text-white flex items-center justify-center shadow-lg shadow-rose-600/40">
          <i data-lucide="alert-octagon" class="w-10 h-10 animate-bounce"></i>
        </div>
      </div>

      <div>
        <span class="px-3 py-1 rounded-full bg-rose-500/10 text-rose-600 dark:text-rose-400 border border-rose-500/20 text-xs font-black uppercase tracking-wider">
          EMERGENCY SOS TRIGGERED
        </span>
        <h2 class="text-2xl font-black text-slate-900 dark:text-white mt-2">
          Dispatching Emergency Protocol
        </h2>
        <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
          Automated GPS location, vital telemetry, and patient medical profile will be dispatched to <strong>Mercy Hospital Trauma Care & 3 Family Guardians</strong>.
        </p>
      </div>

      <!-- Live Countdown Dial -->
      <div class="p-4 rounded-2xl bg-rose-50 dark:bg-rose-950/40 border border-rose-500/30 text-rose-700 dark:text-rose-300">
        <div class="text-[11px] font-bold uppercase tracking-wider text-rose-500">Auto-Dispatch in</div>
        <div id="sos-timer-count" class="text-4xl font-black font-mono my-1">00:0${countdown}</div>
        <div class="text-[11px] text-slate-400">If this was triggered accidentally, click cancel below.</div>
      </div>

      <!-- Action Buttons -->
      <div class="flex flex-col sm:flex-row gap-3">
        <button onclick="window.closeModal(); window.showToast('SOS Alert canceled. No emergency services were dispatched.', 'info')" class="flex-1 py-3.5 rounded-2xl bg-slate-100 hover:bg-slate-200 dark:bg-slate-800 dark:hover:bg-slate-700 text-slate-700 dark:text-slate-200 font-bold text-xs transition">
          I'M SAFE • CANCEL SOS
        </button>

        <button onclick="window.confirmSosDispatchNow()" class="flex-1 py-3.5 rounded-2xl bg-rose-600 hover:bg-rose-700 text-white font-extrabold text-xs shadow-lg shadow-rose-600/30 transition flex items-center justify-center gap-2">
          <i data-lucide="send" class="w-4 h-4"></i>
          <span>DISPATCH NOW</span>
        </button>
      </div>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');

  // Interval Countdown
  window._sosTimer = setInterval(() => {
    countdown -= 1;
    const countEl = document.getElementById('sos-timer-count');
    if (countEl) {
      countEl.innerText = `00:0${countdown}`;
    }

    if (countdown <= 0) {
      clearInterval(window._sosTimer);
      window._sosTimer = null;
      window.confirmSosDispatchNow();
    }
  }, 1000);
};

window.confirmSosDispatchNow = function() {
  if (window._sosTimer) {
    clearInterval(window._sosTimer);
    window._sosTimer = null;
  }
  window.closeModal();
  window.showToast('🚨 SOS Dispatched! Emergency responders and guardians notified with live telemetry.', 'error');
};

/* ==========================================================================
   Authentication Handlers
   ========================================================================== */
window.handleAuthSubmit = async function(event, isRegister) {
  event.preventDefault();
  const form = event.target;
  const email = form.querySelector('#auth-email')?.value || 'admin@familycare.health';
  const password = form.querySelector('#auth-password')?.value || 'Password123!';
  const role = form.querySelector('#auth-role')?.value || 'FAMILY_ADMIN';
  const fullName = form.querySelector('#auth-name')?.value || 'Dr. Sarah Johnson';

  try {
    if (isRegister) {
      await store.register({ fullName, email, password, role });
      window.showToast(`Account created successfully! Welcome to FamilyCare, ${fullName}.`, 'success');
    } else {
      await store.login(email, password, role);
      window.showToast(`Signed in successfully as ${role.replace('_', ' ')}!`, 'success');
    }
    window.location.hash = '#/dashboard';
  } catch (err) {
    window.showToast('Authentication failed: ' + (err.message || 'Check credentials'), 'error');
  }
};

window.quickDemoLogin = async function(role) {
  const email = role === 'FAMILY_ADMIN' ? 'admin@familycare.health' : 'caregiver@familycare.health';
  await store.login(email, 'DemoPass2026!', role);
  window.showToast(`Logged in with 1-Click Demo as ${role.replace('_', ' ')}!`, 'success');
  window.location.hash = '#/dashboard';
};

window.evaluatePasswordStrength = function(pass) {
  const bar = document.getElementById('pass-strength-bar');
  const txt = document.getElementById('pass-strength-text');
  if (!bar || !txt) return;

  let score = 0;
  if (pass.length >= 8) score += 25;
  if (/[A-Z]/.test(pass)) score += 25;
  if (/[0-9]/.test(pass)) score += 25;
  if (/[^A-Za-z0-9]/.test(pass)) score += 25;

  bar.style.width = score + '%';
  if (score < 50) {
    bar.className = 'h-full bg-rose-500 rounded-full transition-all duration-300';
    txt.innerText = 'Weak';
    txt.className = 'text-[11px] font-bold text-rose-500';
  } else if (score < 100) {
    bar.className = 'h-full bg-amber-500 rounded-full transition-all duration-300';
    txt.innerText = 'Good';
    txt.className = 'text-[11px] font-bold text-amber-500';
  } else {
    bar.className = 'h-full bg-emerald-500 rounded-full transition-all duration-300';
    txt.innerText = 'Strong';
    txt.className = 'text-[11px] font-bold text-emerald-500';
  }
};

/* ==========================================================================
   Medicine Tracker Actions
   ========================================================================== */
window.togglePillStatus = function(medId) {
  const updated = store.toggleMedicine(medId);
  if (updated) {
    const isTaken = updated.status === 'TAKEN';
    window.showToast(
      isTaken ? `Marked ${updated.name} as TAKEN for ${updated.forMember}` : `Marked ${updated.name} as PENDING`,
      isTaken ? 'success' : 'info'
    );
  }
};

window.openAddMedicineModal = function() {
  const memberOptions = store.familyMembers.map(m => `<option value="${m.name}">${m.name} (${m.relation})</option>`).join('');

  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-2.5">
          <div class="w-10 h-10 rounded-xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center">
            <i data-lucide="pill" class="w-5 h-5"></i>
          </div>
          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">Add New Prescription</h3>
            <p class="text-xs text-slate-400">Configure dosage schedule and member assignment</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <form onsubmit="window.submitAddMedicine(event)" class="space-y-4 text-xs">
        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Medication Name</label>
          <input required id="med-name" placeholder="e.g., Amlodipine Besylate" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Dosage</label>
            <input required id="med-dosage" placeholder="e.g., 5 mg" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Schedule Slot</label>
            <select id="med-slot" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              <option value="Morning">Morning</option>
              <option value="Afternoon">Afternoon</option>
              <option value="Evening">Evening</option>
              <option value="Night">Night</option>
            </select>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Scheduled Time</label>
            <input required id="med-time" type="time" value="08:00" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Family Member</label>
            <select id="med-member" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              ${memberOptions}
            </select>
          </div>
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Instructions / Notes</label>
          <input id="med-instructions" placeholder="Take with plenty of water after food" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="flex justify-end gap-2.5 pt-3 border-t border-slate-200 dark:border-slate-800">
          <button type="button" onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold">Cancel</button>
          <button type="submit" class="px-5 py-2 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold shadow-md shadow-[#1769AA]/25 hover:opacity-95">Save Prescription</button>
        </div>
      </form>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');
};

window.submitAddMedicine = function(event) {
  event.preventDefault();
  const form = event.target;
  const name = form.querySelector('#med-name').value;
  const dosage = form.querySelector('#med-dosage').value;
  const slot = form.querySelector('#med-slot').value;
  const rawTime = form.querySelector('#med-time').value;
  const forMember = form.querySelector('#med-member').value;
  const instructions = form.querySelector('#med-instructions').value;

  // Format time to 12h
  const [h, m] = rawTime.split(':');
  const hour = parseInt(h, 10);
  const ampm = hour >= 12 ? 'PM' : 'AM';
  const formattedHour = hour % 12 || 12;
  const time = `${formattedHour}:${m} ${ampm}`;

  store.addMedicine({ name, dosage, slot, time, forMember, instructions });
  window.closeModal();
  window.showToast(`Prescription for ${name} added successfully!`, 'success');
};

/* ==========================================================================
   Family Member Actions
   ========================================================================== */
window.openAddMemberModal = function() {
  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-2.5">
          <div class="w-10 h-10 rounded-xl bg-[#18A999]/10 text-[#18A999] flex items-center justify-center">
            <i data-lucide="user-plus" class="w-5 h-5"></i>
          </div>
          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">Add Family Member</h3>
            <p class="text-xs text-slate-400">Enroll new family profile into the health circle</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <form onsubmit="window.submitAddMember(event)" class="space-y-4 text-xs">
        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Full Legal Name</label>
          <input required id="mem-name" placeholder="e.g., Eleanor Vance" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="grid grid-cols-3 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Relation</label>
            <select id="mem-relation" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              <option value="Parent">Parent</option>
              <option value="Grandmother">Grandmother</option>
              <option value="Grandfather">Grandfather</option>
              <option value="Spouse">Spouse</option>
              <option value="Child">Child</option>
              <option value="Sibling">Sibling</option>
            </select>
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Age</label>
            <input required id="mem-age" type="number" value="65" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Blood Type</label>
            <select id="mem-blood" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              <option value="O+">O+</option>
              <option value="O-">O-</option>
              <option value="A+">A+</option>
              <option value="A-">A-</option>
              <option value="B+">B+</option>
              <option value="B-">B-</option>
              <option value="AB+">AB+</option>
              <option value="AB-">AB-</option>
            </select>
          </div>
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Allergies (comma-separated)</label>
          <input id="mem-allergies" placeholder="e.g., Penicillin, Latex, Peanuts" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Chronic Conditions (comma-separated)</label>
          <input id="mem-conditions" placeholder="e.g., Hypertension, Arthritis" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="flex justify-end gap-2.5 pt-3 border-t border-slate-200 dark:border-slate-800">
          <button type="button" onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold">Cancel</button>
          <button type="submit" class="px-5 py-2 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold shadow-md shadow-[#1769AA]/25 hover:opacity-95">Enroll Member</button>
        </div>
      </form>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');
};

window.submitAddMember = function(event) {
  event.preventDefault();
  const form = event.target;
  const name = form.querySelector('#mem-name').value;
  const relation = form.querySelector('#mem-relation').value;
  const age = parseInt(form.querySelector('#mem-age').value, 10);
  const bloodType = form.querySelector('#mem-blood').value;
  const allergies = form.querySelector('#mem-allergies').value.split(',').map(s => s.trim()).filter(Boolean);
  const conditions = form.querySelector('#mem-conditions').value.split(',').map(s => s.trim()).filter(Boolean);

  store.addFamilyMember({
    name,
    relation,
    age,
    bloodType,
    allergies: allergies.length ? allergies : ['None'],
    conditions: conditions.length ? conditions : ['None'],
    assignedCaregiver: store.currentUser ? store.currentUser.name : 'Primary Caregiver'
  });

  window.closeModal();
  window.showToast(`${name} enrolled in Family Health Circle!`, 'success');
};

/* ==========================================================================
   Appointments Actions
   ========================================================================== */
window.openBookAppointmentModal = function() {
  const memberOptions = store.familyMembers.map(m => `<option value="${m.name}">${m.name} (${m.relation})</option>`).join('');

  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-2.5">
          <div class="w-10 h-10 rounded-xl bg-[#1769AA]/10 text-[#1769AA] flex items-center justify-center">
            <i data-lucide="calendar-plus" class="w-5 h-5"></i>
          </div>
          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">Book Doctor Consultation</h3>
            <p class="text-xs text-slate-400">Schedule Telehealth video call or in-clinic visit</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <form onsubmit="window.submitBookAppointment(event)" class="space-y-4 text-xs">
        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Doctor Name</label>
            <input required id="appt-doctor" placeholder="e.g., Dr. Emily Vance" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Medical Specialty</label>
            <input required id="appt-specialty" placeholder="e.g., Cardiology" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Consultation Mode</label>
            <select id="appt-type" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              <option value="Telehealth Video Call">Telehealth Video Call</option>
              <option value="In-Clinic Consultation">In-Clinic Consultation</option>
            </select>
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Family Patient</label>
            <select id="appt-member" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              ${memberOptions}
            </select>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Date</label>
            <input required id="appt-date" type="date" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Time</label>
            <input required id="appt-time" type="time" value="10:30" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Reason / Symptoms Notes</label>
          <input id="appt-notes" placeholder="Follow-up on 30-day medication titration" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="flex justify-end gap-2.5 pt-3 border-t border-slate-200 dark:border-slate-800">
          <button type="button" onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold">Cancel</button>
          <button type="submit" class="px-5 py-2 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold shadow-md shadow-[#1769AA]/25 hover:opacity-95">Confirm Appointment</button>
        </div>
      </form>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');
};

window.submitBookAppointment = function(event) {
  event.preventDefault();
  const form = event.target;
  const doctorName = form.querySelector('#appt-doctor').value;
  const specialty = form.querySelector('#appt-specialty').value;
  const type = form.querySelector('#appt-type').value;
  const forMember = form.querySelector('#appt-member').value;
  const date = form.querySelector('#appt-date').value;
  const rawTime = form.querySelector('#appt-time').value;
  const notes = form.querySelector('#appt-notes').value;

  const [h, m] = rawTime.split(':');
  const hour = parseInt(h, 10);
  const ampm = hour >= 12 ? 'PM' : 'AM';
  const formattedHour = hour % 12 || 12;
  const time = `${formattedHour}:${m} ${ampm}`;

  store.bookAppointment({
    doctorName,
    specialty,
    type,
    forMember,
    date,
    time,
    location: type === 'Telehealth Video Call' ? 'Virtual Care Room #24' : 'City Health Pavilion, Suite 300',
    notes
  });

  window.closeModal();
  window.showToast(`Appointment booked with ${doctorName} for ${forMember}!`, 'success');
};

window.cancelAppointment = function(apptId) {
  if (confirm('Are you sure you want to cancel this consultation?')) {
    store.cancelAppointment(apptId);
    window.showToast('Appointment canceled and slot released.', 'info');
  }
};

/* ==========================================================================
   Encrypted Vault & Document Viewer Actions
   ========================================================================== */
window.handleDragOver = function(e) {
  e.preventDefault();
  e.currentTarget.classList.add('border-[#18A999]', 'bg-[#18A999]/5');
};

window.handleDragLeave = function(e) {
  e.preventDefault();
  e.currentTarget.classList.remove('border-[#18A999]', 'bg-[#18A999]/5');
};

window.handleDropFile = function(e) {
  e.preventDefault();
  e.currentTarget.classList.remove('border-[#18A999]', 'bg-[#18A999]/5');
  if (e.dataTransfer.files && e.dataTransfer.files.length) {
    window.processVaultUpload(e.dataTransfer.files[0]);
  }
};

window.handleFileInput = function(files) {
  if (files && files.length) {
    window.processVaultUpload(files[0]);
  }
};

window.processVaultUpload = function(file) {
  const modalHtml = `
    <div class="p-6 sm:p-7 text-center space-y-5">
      <div class="w-16 h-16 rounded-2xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center mx-auto">
        <i data-lucide="shield-check" class="w-8 h-8 animate-pulse"></i>
      </div>
      <div>
        <h3 class="text-lg font-bold text-slate-900 dark:text-white">Encrypting & Vaulting Document</h3>
        <p class="text-xs text-slate-400 mt-1 font-mono">${file.name} (${(file.size / (1024 * 1024)).toFixed(1)} MB)</p>
      </div>
      <div class="w-full bg-slate-100 dark:bg-slate-800 rounded-full h-3 overflow-hidden">
        <div id="upload-progress-bar" class="h-full bg-gradient-to-r from-[#1769AA] to-[#18A999] transition-all duration-300" style="width: 15%"></div>
      </div>
      <div id="upload-step-text" class="text-[11px] font-mono text-[#18A999]">Applying AES-256 GCM client-side cipher...</div>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-sm');

  setTimeout(() => {
    const bar = document.getElementById('upload-progress-bar');
    const txt = document.getElementById('upload-step-text');
    if (bar) bar.style.width = '65%';
    if (txt) txt.innerText = 'Calculating SHA-256 tamper checksum...';
  }, 600);

  setTimeout(() => {
    const bar = document.getElementById('upload-progress-bar');
    const txt = document.getElementById('upload-step-text');
    if (bar) bar.style.width = '100%';
    if (txt) txt.innerText = 'Syncing encrypted payload to HIPAA cloud vault...';
  }, 1100);

  setTimeout(() => {
    window.closeModal();
    store.uploadRecord({
      title: file.name.replace(/\.[^/.]+$/, ""),
      category: 'Lab Reports',
      member: store.familyMembers[0]?.name || 'Grandma Rose',
      doctor: 'Dr. Emily Vance',
      fileSize: `${(file.size / (1024 * 1024)).toFixed(1)} MB`,
      fileType: file.name.endsWith('.pdf') ? 'PDF' : 'IMG',
      url: '#',
      previewText: `AUTOMATED OCR EXTRACTION FOR: ${file.name}\n- Status: AES-256 Vaulted\n- Checksum: Validated\n- HIPAA Compliant Storage Complete.`
    });
    window.showToast(`Document "${file.name}" encrypted and securely vaulted!`, 'success');
  }, 1600);
};

window.openDocumentViewer = function(recId) {
  const rec = store.records.find(r => r.id === recId);
  if (!rec) return;

  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-3">
          <div class="w-10 h-10 rounded-xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center font-bold text-xs">
            ${rec.fileType}
          </div>
          <div>
            <h3 class="text-base font-bold text-slate-900 dark:text-white line-clamp-1">${rec.title}</h3>
            <p class="text-xs text-slate-400 font-mono">${rec.category} • ${rec.member} • ${rec.date}</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <!-- Security Strip -->
      <div class="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/20 flex items-center justify-between text-xs">
        <div class="flex items-center gap-2 text-emerald-700 dark:text-emerald-400 font-bold">
          <i data-lucide="lock" class="w-3.5 h-3.5"></i>
          <span>${rec.encryption}</span>
        </div>
        <span class="text-slate-400 font-mono text-[11px]">${rec.fileSize}</span>
      </div>

      <!-- Document Content Preview -->
      <div class="rounded-2xl bg-slate-900 text-slate-100 p-4 sm:p-5 font-mono text-xs leading-relaxed max-h-72 overflow-y-auto border border-slate-800">
        <div class="text-[10px] uppercase font-bold text-slate-400 mb-2 border-b border-slate-800 pb-1">
          CONFIDENTIAL HEALTH RECORD • DR. EMILY VANCE CLINICAL AUDIT
        </div>
        <pre class="whitespace-pre-wrap font-sans text-xs sm:text-sm text-slate-200">${rec.previewText || 'Clinical diagnostics telemetry verified.'}</pre>
      </div>

      <div class="flex items-center justify-between pt-3 border-t border-slate-200 dark:border-slate-800">
        <div class="text-[11px] text-slate-400">Digital Physician Signature Verified</div>
        <div class="flex gap-2">
          <button onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold text-xs">Close</button>
          <button onclick="window.downloadRecord('${rec.id}')" class="px-5 py-2 rounded-xl bg-[#1769AA] hover:bg-[#0F5389] text-white font-bold text-xs shadow-md transition flex items-center gap-1.5">
            <i data-lucide="download" class="w-3.5 h-3.5"></i>
            <span>Download Decrypted File</span>
          </button>
        </div>
      </div>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-xl');
};

window.downloadRecord = function(recId) {
  const rec = store.records.find(r => r.id === recId);
  window.showToast(`Decrypting and downloading ${rec?.title || 'record'}...`, 'info');
};

window.deleteRecord = function(recId) {
  if (confirm('Delete this health document from your encrypted vault?')) {
    store.deleteRecord(recId);
    window.showToast('Document securely expunged from vault.', 'info');
  }
};

/* ==========================================================================
   Profile & Emergency Medical ID Actions
   ========================================================================== */
window.openEditProfileModal = function() {
  const p = store.emergencyProfile;
  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-2.5">
          <div class="w-10 h-10 rounded-xl bg-rose-500/10 text-rose-500 flex items-center justify-center">
            <i data-lucide="shield-alert" class="w-5 h-5"></i>
          </div>
          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">Edit Emergency Medical Profile</h3>
            <p class="text-xs text-slate-400">Update medical ID card specs and hospital preferences</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <form onsubmit="window.submitEditProfile(event)" class="space-y-4 text-xs">
        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Blood Type</label>
            <input id="prof-blood" value="${p.bloodType}" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white font-bold">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Organ Donor</label>
            <select id="prof-donor" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
              <option value="Yes" ${p.organDonor === 'Yes' ? 'selected' : ''}>Yes</option>
              <option value="No" ${p.organDonor === 'No' ? 'selected' : ''}>No</option>
            </select>
          </div>
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Severe Allergies</label>
          <input id="prof-allergies" value="${p.allergies}" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Diagnosed Chronic Conditions</label>
          <input id="prof-conditions" value="${p.chronicConditions}" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Active Daily Medications</label>
          <input id="prof-meds" value="${p.currentMedications}" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Preferred Trauma Center / Hospital</label>
          <input id="prof-hospital" value="${p.preferredHospital}" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="flex justify-end gap-2.5 pt-3 border-t border-slate-200 dark:border-slate-800">
          <button type="button" onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold">Cancel</button>
          <button type="submit" class="px-5 py-2 rounded-xl bg-rose-600 hover:bg-rose-700 text-white font-bold shadow-md">Update Emergency Card</button>
        </div>
      </form>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');
};

window.submitEditProfile = function(event) {
  event.preventDefault();
  const form = event.target;
  const bloodType = form.querySelector('#prof-blood').value;
  const organDonor = form.querySelector('#prof-donor').value;
  const allergies = form.querySelector('#prof-allergies').value;
  const chronicConditions = form.querySelector('#prof-conditions').value;
  const currentMedications = form.querySelector('#prof-meds').value;
  const preferredHospital = form.querySelector('#prof-hospital').value;

  store.updateEmergencyProfile({
    bloodType,
    organDonor,
    allergies,
    chronicConditions,
    currentMedications,
    preferredHospital
  });

  window.closeModal();
  window.showToast('Emergency Medical ID card specifications updated!', 'success');
};

window.openAddContactModal = function() {
  const modalHtml = `
    <div class="p-6 sm:p-7 space-y-5">
      <div class="flex items-center justify-between border-b border-slate-200 dark:border-slate-800 pb-4">
        <div class="flex items-center gap-2.5">
          <div class="w-10 h-10 rounded-xl bg-rose-500/10 text-rose-500 flex items-center justify-center">
            <i data-lucide="phone-plus" class="w-5 h-5"></i>
          </div>
          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">Add Emergency Contact</h3>
            <p class="text-xs text-slate-400">Notified immediately upon emergency triggers</p>
          </div>
        </div>
        <button onclick="window.closeModal()" class="text-slate-400 hover:text-slate-600 dark:hover:text-white">
          <i data-lucide="x" class="w-5 h-5"></i>
        </button>
      </div>

      <form onsubmit="window.submitAddContact(event)" class="space-y-4 text-xs">
        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Contact Name</label>
          <input required id="cont-name" placeholder="e.g., Arthur Johnson" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Relationship</label>
            <input required id="cont-relation" placeholder="e.g., Son / Spouse" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
          </div>
          <div>
            <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Phone Number</label>
            <input required id="cont-phone" type="tel" placeholder="+1 (555) 000-0000" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white font-mono">
          </div>
        </div>

        <div>
          <label class="block font-bold text-slate-700 dark:text-slate-300 mb-1">Dispatch Priority</label>
          <select id="cont-priority" class="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-900 text-slate-900 dark:text-white">
            <option value="Primary">Primary Guardian</option>
            <option value="Secondary">Secondary Guardian</option>
            <option value="Emergency">Emergency Line</option>
          </select>
        </div>

        <div class="flex justify-end gap-2.5 pt-3 border-t border-slate-200 dark:border-slate-800">
          <button type="button" onclick="window.closeModal()" class="px-4 py-2 rounded-xl bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 font-bold">Cancel</button>
          <button type="submit" class="px-5 py-2 rounded-xl bg-[#1769AA] text-white font-bold">Save Contact</button>
        </div>
      </form>
    </div>
  `;

  window.renderModalShell(modalHtml, 'max-w-md');
};

window.submitAddContact = function(event) {
  event.preventDefault();
  const form = event.target;
  const name = form.querySelector('#cont-name').value;
  const relation = form.querySelector('#cont-relation').value;
  const phone = form.querySelector('#cont-phone').value;
  const priority = form.querySelector('#cont-priority').value;

  store.addEmergencyContact({ name, relation, phone, priority });
  window.closeModal();
  window.showToast(`Emergency contact ${name} saved!`, 'success');
};

window.removeContact = function(index) {
  if (confirm('Remove this contact from your emergency dispatch hierarchy?')) {
    store.deleteEmergencyContact(index);
    window.showToast('Contact removed from emergency registry.', 'info');
  }
};

/* ==========================================================================
   Landing Page Interactive Simulator & Downloads
   ========================================================================== */
window.simulatorToggle = function(medId) {
  const med = store.toggleMedicine(medId);
  if (med) {
    window.showToast(`Interactive Simulator: Marked ${med.name} as ${med.status}`, 'info');
  }
};

window.mockDownload = function(platform) {
  window.showToast(`Starting FamilyCare Mobile Companion installation for ${platform}...`, 'success');
};
