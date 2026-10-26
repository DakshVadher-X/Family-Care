/**
 * Emergency Medical Profile & Caregiver Pass View
 * Features a printable Emergency Medical Card (window.print()),
 * emergency contact list, hospital/insurance credentials, and mobile telemetry sync.
 */

import { store } from '../store.js';

export function renderProfile() {
  const p = store.emergencyProfile;
  const user = store.currentUser || { name: 'Dr. Sarah Johnson', role: 'FAMILY_ADMIN', email: 'sarah.johnson@familycare.health' };
  const member = store.familyMembers.find(m => m.name === p.primaryMember) || store.familyMembers[0];

  return `
    <div class="space-y-8">
      
      <!-- Header Banner & Action Bar (Hidden on Print) -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 no-print">
        <div>
          <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-rose-500/10 text-[#FF6B6B] border border-rose-500/20 text-xs font-bold mb-2">
            <i data-lucide="shield-alert" class="w-3.5 h-3.5"></i>
            <span>EMT & First Responder Medical ID</span>
          </div>
          <h1 class="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white tracking-tight">Emergency Profile & Medical ID</h1>
          <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
            Standardized emergency card for wallet, printable for caregivers, synchronized with your mobile app.
          </p>
        </div>
        
        <div class="flex flex-wrap items-center gap-3">
          <button onclick="window.triggerSosModal()" class="px-4 py-2.5 rounded-xl bg-rose-600/15 hover:bg-rose-600/25 text-rose-600 dark:text-rose-400 font-bold text-xs transition flex items-center gap-2 border border-rose-500/30">
            <i data-lucide="alert-triangle" class="w-4 h-4 text-rose-500 animate-pulse"></i>
            <span>Test SOS Dispatch</span>
          </button>

          <button onclick="window.openEditProfileModal()" class="px-4 py-2.5 rounded-xl bg-slate-100 hover:bg-slate-200 dark:bg-slate-800 dark:hover:bg-slate-700 text-slate-700 dark:text-slate-200 font-bold text-xs transition flex items-center gap-2">
            <i data-lucide="edit-3" class="w-4 h-4"></i>
            <span>Edit Profile</span>
          </button>

          <button onclick="window.print()" class="px-5 py-2.5 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] hover:opacity-95 text-white font-bold text-xs shadow-lg shadow-[#1769AA]/25 transition flex items-center gap-2">
            <i data-lucide="printer" class="w-4 h-4"></i>
            <span>Print Medical ID</span>
          </button>
        </div>
      </div>

      <!-- PRINTABLE EMERGENCY MEDICAL CARD -->
      <div class="relative">
        <div class="flex items-center justify-between mb-3 no-print">
          <div class="text-xs font-bold uppercase tracking-wider text-slate-400 dark:text-slate-500 flex items-center gap-2">
            <i data-lucide="credit-card" class="w-4 h-4 text-[#18A999]"></i>
            <span>Universal Emergency Card Preview (Print Optimized)</span>
          </div>
          <span class="text-xs text-slate-400">Standard Wallet / Lanyard Spec (CR80)</span>
        </div>

        <div id="emergency-card-print" class="rounded-3xl bg-gradient-to-br from-white via-slate-50 to-rose-50/20 dark:from-[#0F1A2E] dark:via-[#111C33] dark:to-[#1a1226] border-2 border-rose-500/40 dark:border-rose-500/30 shadow-2xl p-6 sm:p-8 relative overflow-hidden transition">
          
          <!-- Background Watermark Medical Cross -->
          <div class="absolute -right-12 -bottom-12 opacity-5 dark:opacity-10 pointer-events-none select-none text-rose-600">
            <svg class="w-72 h-72" fill="currentColor" viewBox="0 0 24 24">
              <path d="M19 10.5h-5.5V5c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v5.5H5c-.83 0-1.5.67-1.5 1.5s.67 1.5 1.5 1.5h5.5V19c0 .83.67 1.5 1.5 1.5s1.5-.67 1.5-1.5v-5.5H19c.83 0 1.5-.67 1.5-1.5s-.67-1.5-1.5-1.5z"/>
            </svg>
          </div>

          <!-- Top Strip / Hospital Header -->
          <div class="flex flex-col sm:flex-row sm:items-center justify-between pb-6 border-b border-rose-500/20 gap-4">
            <div class="flex items-center gap-3">
              <div class="w-12 h-12 rounded-2xl bg-gradient-to-tr from-rose-600 to-red-500 text-white flex items-center justify-center shadow-lg shadow-rose-600/30">
                <i data-lucide="cross" class="w-7 h-7"></i>
              </div>
              <div>
                <div class="text-[10px] uppercase font-extrabold tracking-widest text-rose-600 dark:text-rose-400">
                  CRITICAL CARE REGISTRY • EMT ACCESS
                </div>
                <h2 class="text-xl sm:text-2xl font-black text-slate-900 dark:text-white tracking-tight">
                  EMERGENCY MEDICAL ID CARD
                </h2>
              </div>
            </div>

            <div class="flex items-center gap-3">
              <div class="text-right hidden sm:block">
                <div class="text-[10px] uppercase text-slate-400 font-bold">Registry ID</div>
                <div class="text-xs font-mono font-bold text-slate-700 dark:text-slate-300">FC-EMG-90214-USA</div>
              </div>
              <div class="px-3.5 py-1.5 rounded-xl bg-rose-600 text-white font-black text-sm tracking-wider flex items-center gap-1.5 shadow-md shadow-rose-600/20">
                <span>BLOOD:</span>
                <span class="text-base font-extrabold text-amber-200">${p.bloodType}</span>
              </div>
            </div>
          </div>

          <!-- Patient Identity & Badges Grid -->
          <div class="grid grid-cols-1 lg:grid-cols-3 gap-6 py-6 border-b border-slate-200/80 dark:border-slate-800">
            <!-- Col 1: Photo & Core Bio -->
            <div class="flex items-center gap-4">
              <img src="${member ? member.avatar : 'https://images.unsplash.com/photo-1581579438747-1dc8d17bbce4?w=150&auto=format&fit=crop&q=80'}" class="w-20 h-20 rounded-2xl object-cover ring-2 ring-rose-500/40 shadow-md" alt="Patient">
              <div>
                <div class="text-xs text-rose-600 dark:text-rose-400 font-bold uppercase tracking-wider">Primary Patient</div>
                <h3 class="text-xl font-black text-slate-900 dark:text-white">${p.primaryMember}</h3>
                <div class="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Age: <strong class="text-slate-800 dark:text-slate-200">${member ? member.age : 78} yrs</strong> • Donor: <strong class="text-emerald-500 font-bold">${p.organDonor}</strong>
                </div>
                <div class="text-[11px] text-slate-400 mt-1 font-mono">DNR: ${p.dnrStatus}</div>
              </div>
            </div>

            <!-- Col 2: Allergies & Chronic Conditions -->
            <div class="space-y-3">
              <div>
                <div class="text-[10px] uppercase font-bold text-rose-600 dark:text-rose-400 flex items-center gap-1">
                  <i data-lucide="alert-octagon" class="w-3 h-3"></i>
                  <span>Severe Known Allergies</span>
                </div>
                <div class="flex flex-wrap gap-1.5 mt-1.5">
                  ${p.allergies.split(',').map(a => `
                    <span class="px-2.5 py-1 rounded-lg bg-rose-500/15 border border-rose-500/30 text-rose-700 dark:text-rose-300 font-bold text-xs">
                      ${a.trim()}
                    </span>
                  `).join('')}
                </div>
              </div>

              <div>
                <div class="text-[10px] uppercase font-bold text-slate-500 dark:text-slate-400">
                  Diagnosed Chronic Conditions
                </div>
                <div class="text-xs font-semibold text-slate-800 dark:text-slate-200 mt-1">
                  ${p.chronicConditions}
                </div>
              </div>
            </div>

            <!-- Col 3: Active Medications -->
            <div>
              <div class="text-[10px] uppercase font-bold text-[#1769AA] dark:text-[#00F5D4] flex items-center gap-1">
                <i data-lucide="pill" class="w-3 h-3"></i>
                <span>Active Daily Medications</span>
              </div>
              <div class="text-xs font-medium text-slate-700 dark:text-slate-300 mt-1.5 leading-relaxed bg-slate-100 dark:bg-slate-800/60 p-3 rounded-xl border border-slate-200/60 dark:border-slate-700/60">
                ${p.currentMedications}
              </div>
            </div>
          </div>

          <!-- Bottom Columns: Contacts, Hospital, QR Code -->
          <div class="grid grid-cols-1 md:grid-cols-3 gap-6 pt-6 items-center">
            
            <!-- Immediate Contacts -->
            <div class="space-y-2">
              <div class="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                Emergency Guardian Contacts
              </div>
              ${p.contacts.slice(0, 2).map(c => `
                <div class="flex items-center justify-between text-xs p-2 rounded-xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/50 dark:border-slate-700/50">
                  <div>
                    <span class="font-bold text-slate-900 dark:text-white">${c.name}</span>
                    <span class="text-[10px] text-slate-400 block">(${c.relation})</span>
                  </div>
                  <a href="tel:${c.phone}" class="font-bold text-[#1769AA] dark:text-[#00F5D4] hover:underline">${c.phone}</a>
                </div>
              `).join('')}
            </div>

            <!-- Preferred Trauma Center -->
            <div class="space-y-1.5">
              <div class="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                Preferred Trauma Center
              </div>
              <div class="text-xs font-bold text-slate-800 dark:text-slate-200 flex items-start gap-1.5">
                <i data-lucide="building-2" class="w-4 h-4 text-rose-500 shrink-0 mt-0.5"></i>
                <span>${p.preferredHospital}</span>
              </div>
              <div class="text-xs text-slate-500 dark:text-slate-400 pt-1">
                Primary: <strong class="text-slate-700 dark:text-slate-300">${p.primaryPhysician.name}</strong> • ${p.primaryPhysician.phone}
              </div>
            </div>

            <!-- EMT Digital EHR Fast Scan QR -->
            <div class="flex items-center justify-end gap-3.5">
              <div class="text-right">
                <div class="text-[10px] font-bold text-slate-400 uppercase tracking-widest">EMT DIGITAL PASS</div>
                <div class="text-[11px] font-semibold text-slate-600 dark:text-slate-300">Scan for live vitals</div>
                <div class="text-[9px] text-[#18A999] font-mono">HIPAA SECURE QR</div>
              </div>
              
              <!-- Clean SVG QR Code -->
              <div class="w-16 h-16 bg-white p-1.5 rounded-xl shadow-md border border-slate-200 flex items-center justify-center">
                <svg class="w-full h-full text-slate-900" viewBox="0 0 100 100" fill="currentColor">
                  <path d="M0,0 h30 v30 h-30 z M10,10 v10 h10 v-10 z M70,0 h30 v30 h-30 z M80,10 v10 h10 v-10 z M0,70 h30 v30 h-30 z M10,80 v10 h10 v-10 z M40,10 h10 v10 h-10 z M50,20 h10 v20 h-10 z M10,40 h20 v10 h-20 z M40,40 h20 v20 h-20 z M70,40 h10 v10 h-10 z M80,50 h20 v20 h-20 z M40,70 h20 v10 h-20 z M70,70 h10 v20 h-10 z M80,80 h20 v10 h-20 z M50,80 h10 v20 h-10 z" />
                </svg>
              </div>
            </div>

          </div>

        </div>
      </div>

      <!-- LOWER DASHBOARD PANELS (Hidden on Print) -->
      <div class="grid grid-cols-1 lg:grid-cols-3 gap-8 no-print">
        
        <!-- Emergency Contacts Management (2 cols) -->
        <div class="lg:col-span-2 space-y-6">
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 sm:p-7 space-y-6">
            <div class="flex items-center justify-between">
              <div>
                <h3 class="text-lg font-bold text-slate-900 dark:text-white flex items-center gap-2">
                  <i data-lucide="phone-call" class="w-5 h-5 text-rose-500"></i>
                  <span>Emergency Dispatch Contacts</span>
                </h3>
                <p class="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Ordered hierarchy of guardians notified during automated SOS triggers.
                </p>
              </div>
              <button onclick="window.openAddContactModal()" class="px-3.5 py-2 rounded-xl bg-[#1769AA]/10 hover:bg-[#1769AA]/20 text-[#1769AA] dark:text-[#00F5D4] font-bold text-xs transition flex items-center gap-1.5">
                <i data-lucide="plus" class="w-3.5 h-3.5"></i>
                <span>Add Contact</span>
              </button>
            </div>

            <!-- Contacts Cards Grid -->
            <div class="space-y-3">
              ${p.contacts.map((contact, index) => `
                <div class="p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/60 dark:border-slate-700/60 flex items-center justify-between gap-4">
                  <div class="flex items-center gap-3.5">
                    <div class="w-10 h-10 rounded-xl ${contact.priority === 'Emergency' ? 'bg-rose-500/20 text-rose-500' : 'bg-[#18A999]/15 text-[#18A999]'} flex items-center justify-center font-bold text-sm">
                      ${index + 1}
                    </div>
                    <div>
                      <div class="flex items-center gap-2">
                        <h4 class="font-bold text-slate-900 dark:text-white text-sm">${contact.name}</h4>
                        <span class="text-[10px] px-2 py-0.5 rounded-full font-bold ${contact.priority === 'Primary' ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400' : contact.priority === 'Emergency' ? 'bg-rose-500/15 text-rose-600 dark:text-rose-400' : 'bg-slate-200 dark:bg-slate-700 text-slate-600 dark:text-slate-300'}">
                          ${contact.priority}
                        </span>
                      </div>
                      <div class="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                        ${contact.relation} • <span class="font-mono text-slate-700 dark:text-slate-300">${contact.phone}</span>
                      </div>
                    </div>
                  </div>

                  <div class="flex items-center gap-2">
                    <a href="tel:${contact.phone}" class="p-2.5 rounded-xl bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 transition" title="Direct Call">
                      <i data-lucide="phone" class="w-4 h-4"></i>
                    </a>
                    ${index > 1 ? `
                      <button onclick="window.removeContact(${index})" class="p-2.5 rounded-xl hover:bg-rose-500/10 text-slate-400 hover:text-rose-500 transition" title="Remove Contact">
                        <i data-lucide="trash-2" class="w-4 h-4"></i>
                      </button>
                    ` : ''}
                  </div>
                </div>
              `).join('')}
            </div>
          </div>

          <!-- Health Insurance & Coverage -->
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 sm:p-7 space-y-4">
            <h3 class="text-lg font-bold text-slate-900 dark:text-white flex items-center gap-2">
              <i data-lucide="shield-check" class="w-5 h-5 text-[#18A999]"></i>
              <span>Health Insurance & Hospital Pre-Authorization</span>
            </h3>
            
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div class="p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/60 dark:border-slate-700/60 space-y-1">
                <div class="text-[10px] uppercase font-bold text-slate-400">Insurance Provider</div>
                <div class="text-sm font-bold text-slate-900 dark:text-white">${p.insurance.provider}</div>
                <div class="text-xs text-slate-500">Primary Insured: ${p.insurance.insuredName}</div>
              </div>

              <div class="p-4 rounded-2xl bg-slate-50 dark:bg-slate-800/40 border border-slate-200/60 dark:border-slate-700/60 space-y-1">
                <div class="text-[10px] uppercase font-bold text-slate-400">Policy & Group Number</div>
                <div class="text-sm font-mono font-bold text-[#1769AA] dark:text-[#00F5D4]">${p.insurance.policyNumber}</div>
                <div class="text-xs font-mono text-slate-500">Group ID: ${p.insurance.groupNumber}</div>
              </div>
            </div>
          </div>
        </div>

        <!-- Right Column: Settings & App Sync Telemetry -->
        <div class="space-y-6">
          
          <!-- Mobile Telemetry & Sync Status -->
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 space-y-5">
            <h3 class="text-base font-bold text-slate-900 dark:text-white flex items-center gap-2">
              <i data-lucide="smartphone" class="w-5 h-5 text-[#1769AA]"></i>
              <span>Mobile App Sync Live Status</span>
            </h3>

            <div class="space-y-3">
              <div class="flex items-center justify-between p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/20 text-xs text-emerald-700 dark:text-emerald-400 font-semibold">
                <div class="flex items-center gap-2">
                  <span class="w-2.5 h-2.5 rounded-full bg-emerald-500 animate-ping"></span>
                  <span>Cloud Gateway Synced</span>
                </div>
                <span class="font-mono text-[11px]">Just now</span>
              </div>

              <div class="text-xs space-y-2 text-slate-600 dark:text-slate-400">
                <div class="flex justify-between py-1 border-b border-slate-100 dark:border-slate-800">
                  <span>Linked Phone:</span>
                  <span class="font-bold text-slate-800 dark:text-white">Samsung Galaxy S24 Ultra</span>
                </div>
                <div class="flex justify-between py-1 border-b border-slate-100 dark:border-slate-800">
                  <span>Fall Detection:</span>
                  <span class="text-emerald-500 font-bold">Enabled (High Sensitivity)</span>
                </div>
                <div class="flex justify-between py-1 border-b border-slate-100 dark:border-slate-800">
                  <span>Heart Rate Alert:</span>
                  <span class="font-bold text-slate-800 dark:text-white">&lt;50 or &gt;110 bpm</span>
                </div>
                <div class="flex justify-between py-1">
                  <span>Geofence Safety:</span>
                  <span class="text-emerald-500 font-bold">Within Safe Zone (Home)</span>
                </div>
              </div>
            </div>

            <button onclick="window.showToast('Synchronized with mobile device', 'success')" class="w-full py-2.5 rounded-xl bg-slate-100 hover:bg-slate-200 dark:bg-slate-800 dark:hover:bg-slate-700 text-slate-800 dark:text-slate-200 font-bold text-xs transition flex items-center justify-center gap-2">
              <i data-lucide="refresh-cw" class="w-3.5 h-3.5"></i>
              <span>Force Mobile Sync Now</span>
            </button>
          </div>

          <!-- Account & Preference Controls -->
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl p-6 space-y-5">
            <h3 class="text-base font-bold text-slate-900 dark:text-white flex items-center gap-2">
              <i data-lucide="sliders" class="w-5 h-5 text-[#18A999]"></i>
              <span>User & Display Preferences</span>
            </h3>

            <div class="space-y-4">
              <!-- Dark / Light toggle row -->
              <div class="flex items-center justify-between">
                <div>
                  <div class="text-xs font-bold text-slate-900 dark:text-white">Dark / Light Interface</div>
                  <div class="text-[11px] text-slate-400">Toggle high-contrast medical theme</div>
                </div>
                <button onclick="window.toggleTheme()" class="px-3.5 py-1.5 rounded-xl bg-slate-100 dark:bg-slate-800 hover:bg-slate-200 dark:hover:bg-slate-700 text-xs font-bold text-slate-700 dark:text-slate-200 transition flex items-center gap-2">
                  <i data-lucide="${store.theme === 'dark' ? 'sun' : 'moon'}" class="w-3.5 h-3.5 text-amber-500"></i>
                  <span>${store.theme === 'dark' ? 'Light Mode' : 'Dark Mode'}</span>
                </button>
              </div>

              <!-- Push Alerts toggle -->
              <div class="flex items-center justify-between pt-3 border-t border-slate-100 dark:border-slate-800">
                <div>
                  <div class="text-xs font-bold text-slate-900 dark:text-white">Missed Pill SMS Notification</div>
                  <div class="text-[11px] text-slate-400">Send SMS if dosage delayed &gt; 30m</div>
                </div>
                <input type="checkbox" checked class="w-4 h-4 rounded text-[#1769AA] accent-[#1769AA]">
              </div>

              <!-- HIPAA Audit Log Download -->
              <div class="pt-3 border-t border-slate-100 dark:border-slate-800">
                <button onclick="window.showToast('HIPAA Audit Log exported to PDF', 'info')" class="w-full py-2.5 rounded-xl border border-slate-200 dark:border-slate-700 hover:border-[#1769AA] text-slate-700 dark:text-slate-300 font-bold text-xs transition flex items-center justify-center gap-2">
                  <i data-lucide="download" class="w-3.5 h-3.5"></i>
                  <span>Download HIPAA Access Logs</span>
                </button>
              </div>
            </div>
          </div>

        </div>

      </div>

    </div>
  `;
}
