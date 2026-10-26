/**
 * Public App Showcase Landing Page
 * Features 3D phone mockup, interactive pill adherence simulator,
 * feature tour cards, and mobile app download section with QR code.
 */

import { store } from '../store.js';

export function renderLanding() {
  const isDark = store.theme === 'dark';

  return `
    <div class="min-h-screen bg-[#F5F9FC] dark:bg-[#0A1120] text-[#0F172A] dark:text-[#F8FAFC]">
      
      <!-- Top Public Navigation Bar -->
      <nav class="sticky top-0 z-40 bg-white/85 dark:bg-[#0A1120]/85 backdrop-blur-md border-b border-slate-200/80 dark:border-slate-800">
        <div class="max-w-7xl mx-auto px-6 h-20 flex items-center justify-between">
          
          <!-- Logo -->
          <a href="#/" class="flex items-center gap-3">
            <div class="w-11 h-11 rounded-full bg-gradient-to-tr from-[#18A999] via-[#1769AA] to-[#028090] p-[2.5px] shadow-lg shadow-[#18A999]/25 flex items-center justify-center">
              <div class="w-full h-full rounded-full bg-[#0A1120] flex items-center justify-center">
                <i data-lucide="shield" class="w-5 h-5 text-[#00F5D4]"></i>
              </div>
            </div>
            <div>
              <div class="font-extrabold text-xl tracking-tight bg-gradient-to-r from-[#1769AA] to-[#18A999] dark:from-white dark:to-[#00F5D4] bg-clip-text text-transparent">FamilyCare</div>
              <div class="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">HealthSphere Platform</div>
            </div>
          </a>

          <!-- Center Links -->
          <div class="hidden md:flex items-center gap-8 text-sm font-semibold text-slate-600 dark:text-slate-300">
            <a href="#features" class="hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">App Features</a>
            <a href="#simulator" class="hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">Sync Simulator</a>
            <a href="#download" class="hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">Mobile App</a>
            <a href="#security" class="hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">HIPAA & Security</a>
          </div>

          <!-- Actions -->
          <div class="flex items-center gap-4">
            <!-- Theme Toggle -->
            <button onclick="window.toggleTheme()" class="p-2.5 rounded-xl border border-slate-200 dark:border-slate-800 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition" title="Toggle Dark/Light Mode">
              <i data-lucide="${isDark ? 'sun' : 'moon'}" class="w-5 h-5"></i>
            </button>

            <!-- Sign In CTA -->
            <a href="#/login" class="hidden sm:inline-flex px-5 py-2.5 rounded-xl border border-slate-300 dark:border-slate-700 text-sm font-bold hover:border-[#1769AA] hover:text-[#1769AA] dark:hover:text-[#00F5D4] transition">
              Sign In
            </a>

            <!-- Launch Web Dashboard CTA -->
            <a href="#/dashboard" class="px-5 py-2.5 rounded-xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white text-sm font-bold shadow-lg shadow-[#1769AA]/25 hover:opacity-95 transition">
              Launch Dashboard
            </a>
          </div>

        </div>
      </nav>

      <!-- Hero Section -->
      <section class="relative overflow-hidden pt-12 pb-24 lg:pt-20 lg:pb-32">
        
        <!-- Ambient Background Glows -->
        <div class="absolute top-1/4 left-1/2 -translate-x-1/2 -translate-y-1/2 w-[700px] h-[400px] bg-gradient-to-tr from-[#1769AA]/15 to-[#18A999]/15 blur-[120px] pointer-events-none -z-10 rounded-full"></div>

        <div class="max-w-7xl mx-auto px-6 grid lg:grid-cols-12 gap-12 lg:gap-8 items-center">
          
          <!-- Left Hero Text Content -->
          <div class="lg:col-span-7 space-y-6 text-center lg:text-left">
            
            <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-[#18A999]/10 border border-[#18A999]/20 text-[#1769AA] dark:text-[#00F5D4] text-xs font-bold uppercase tracking-wider">
              <span class="w-2 h-2 rounded-full bg-[#18A999] animate-ping"></span>
              Synchronized With Flutter Mobile App v1.0.0
            </div>

            <h1 class="text-4xl sm:text-5xl lg:text-6xl font-extrabold tracking-tight leading-[1.12]">
              Smart Family Health Management in Your <span class="bg-gradient-to-r from-[#1769AA] via-[#18A999] to-[#00F5D4] bg-clip-text text-transparent">Pocket & On Desktop</span>
            </h1>

            <p class="text-lg text-slate-600 dark:text-slate-300 max-w-2xl mx-auto lg:mx-0 leading-relaxed">
              FamilyCare connects generations. Monitor live telemetry (ECG, BP, SpO2), track multi-dose daily medications, store HIPAA-encrypted medical vaults, and dispatch emergency SOS with automated caregiver synchronization.
            </p>

            <!-- Dual Action CTAs -->
            <div class="pt-4 flex flex-col sm:flex-row items-center justify-center lg:justify-start gap-4">
              <a href="#download" class="w-full sm:w-auto px-8 py-4 rounded-2xl bg-gradient-to-r from-[#1769AA] to-[#18A999] text-white font-bold text-base shadow-xl shadow-[#1769AA]/25 hover:shadow-[#1769AA]/40 hover:-translate-y-0.5 transition flex items-center justify-center gap-3">
                <i data-lucide="smartphone" class="w-5 h-5"></i>
                <span>Get Flutter App (APK / iOS)</span>
              </a>

              <a href="#/dashboard" class="w-full sm:w-auto px-8 py-4 rounded-2xl bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-700 text-slate-800 dark:text-white font-bold text-base hover:bg-slate-50 dark:hover:bg-slate-800 transition flex items-center justify-center gap-2">
                <i data-lucide="monitor" class="w-5 h-5 text-[#18A999]"></i>
                <span>Open Web Portal</span>
              </a>
            </div>

            <!-- Trust Metrics Strip -->
            <div class="pt-8 border-t border-slate-200/80 dark:border-slate-800 grid grid-cols-3 gap-6 text-center lg:text-left">
              <div>
                <div class="text-2xl font-black text-slate-900 dark:text-white">99.8%</div>
                <div class="text-xs text-slate-500 dark:text-slate-400 font-medium">Pill Adherence Rate</div>
              </div>
              <div>
                <div class="text-2xl font-black text-[#18A999] dark:text-[#00F5D4]">256-Bit</div>
                <div class="text-xs text-slate-500 dark:text-slate-400 font-medium">AES Vault Security</div>
              </div>
              <div>
                <div class="text-2xl font-black text-[#1769AA] dark:text-[#60A5FA]">Zero IDOR</div>
                <div class="text-xs text-slate-500 dark:text-slate-400 font-medium">Owner-Scoped Isolation</div>
              </div>
            </div>

          </div>

          <!-- Right 3D Mobile Phone Mockup -->
          <div class="lg:col-span-5 flex justify-center phone-mockup-wrapper">
            
            <div class="phone-mockup relative w-[320px] sm:w-[350px] h-[670px] bg-[#091322] rounded-[48px] p-4 border-4 border-slate-700 shadow-2xl overflow-hidden flex flex-col justify-between select-none">
              
              <!-- Phone Bezel & Reflection -->
              <div class="phone-island"></div>

              <!-- Phone Screen Content (Mirrors FamilyCare Flutter App) -->
              <div class="pt-8 flex-1 flex flex-col justify-between overflow-hidden">
                
                <!-- Phone Top Bar -->
                <div class="flex items-center justify-between px-2 pt-2 text-white">
                  <div class="flex items-center gap-2">
                    <div class="w-8 h-8 rounded-full bg-gradient-to-tr from-[#00F5D4] to-[#1769AA] flex items-center justify-center p-[2px]">
                      <div class="w-full h-full rounded-full bg-[#0A192F] flex items-center justify-center">
                        <i data-lucide="shield" class="w-4 h-4 text-[#00F5D4]"></i>
                      </div>
                    </div>
                    <div>
                      <div class="text-xs font-bold leading-none">FamilyCare</div>
                      <div class="text-[9px] text-slate-400">Johnson Vault</div>
                    </div>
                  </div>
                  <span class="text-[9px] px-2 py-0.5 rounded-full bg-emerald-500/20 text-emerald-400 font-bold">Sync OK</span>
                </div>

                <!-- Phone Wellness Banner -->
                <div class="mt-4 p-4 rounded-2xl bg-gradient-to-br from-[#00A896] via-[#028090] to-[#05668D] text-white shadow-lg">
                  <div class="flex justify-between items-center">
                    <span class="text-[10px] font-bold tracking-wider bg-white/20 px-2 py-0.5 rounded-full">4 MEMBERS ACTIVE</span>
                    <span class="text-[10px] font-bold text-red-200 flex items-center gap-1">
                      <span class="w-1.5 h-1.5 rounded-full bg-red-400 animate-ping"></span> SOS Active
                    </span>
                  </div>
                  <div class="mt-3 flex items-baseline gap-2">
                    <span class="text-3xl font-black">98%</span>
                    <span class="text-xs text-white/80">Family Wellness</span>
                  </div>
                  <div class="text-[10px] text-white/70 mt-0.5">Updated 2m ago via Cloud Relay</div>
                </div>

                <!-- Phone Live Telemetry Row -->
                <div class="mt-3 grid grid-cols-2 gap-2 text-white">
                  <div class="p-2.5 rounded-xl bg-[#112240] border border-slate-700/50">
                    <div class="flex items-center justify-between text-slate-400 text-[10px]">
                      <span>Grandma HR</span>
                      <i data-lucide="heart" class="w-3.5 h-3.5 text-[#FF6B6B] pulse-heart"></i>
                    </div>
                    <div class="text-base font-bold text-white mt-1">72 <span class="text-[10px] font-normal text-slate-400">BPM</span></div>
                    <div class="text-[9px] text-[#00F5D4] font-medium">Resting Normal</div>
                  </div>
                  <div class="p-2.5 rounded-xl bg-[#112240] border border-slate-700/50">
                    <div class="flex items-center justify-between text-slate-400 text-[10px]">
                      <span>Blood Oxygen</span>
                      <i data-lucide="wind" class="w-3.5 h-3.5 text-[#00F5D4]"></i>
                    </div>
                    <div class="text-base font-bold text-white mt-1">99% <span class="text-[10px] font-normal text-slate-400">SpO2</span></div>
                    <div class="text-[9px] text-[#00F5D4] font-medium">Optimal</div>
                  </div>
                </div>

                <!-- Phone Daily Pill Checklist -->
                <div class="mt-3 flex-1 flex flex-col justify-start">
                  <div class="flex justify-between items-center text-white mb-2">
                    <span class="text-xs font-bold">Today's Pills</span>
                    <span class="text-[10px] text-[#00F5D4] font-semibold">3/4 Taken</span>
                  </div>
                  <div class="space-y-1.5">
                    <div class="p-2 rounded-xl bg-[#112240] flex items-center justify-between text-white border border-slate-700/40">
                      <div class="flex items-center gap-2">
                        <i data-lucide="check-circle-2" class="w-4 h-4 text-[#00F5D4]"></i>
                        <span class="text-xs line-through text-slate-400">Lisinopril 10mg</span>
                      </div>
                      <span class="text-[9px] text-slate-500">8:00 AM</span>
                    </div>
                    <div class="p-2 rounded-xl bg-[#112240] flex items-center justify-between text-white border border-slate-700/40">
                      <div class="flex items-center gap-2">
                        <i data-lucide="check-circle-2" class="w-4 h-4 text-[#00F5D4]"></i>
                        <span class="text-xs line-through text-slate-400">Metformin 500mg</span>
                      </div>
                      <span class="text-[9px] text-slate-500">8:00 AM</span>
                    </div>
                    <div class="p-2 rounded-xl bg-[#112240] flex items-center justify-between text-white border border-slate-700/40">
                      <div class="flex items-center gap-2">
                        <div class="w-4 h-4 rounded-full border border-slate-500"></div>
                        <span class="text-xs font-bold">Atorvastatin 20mg</span>
                      </div>
                      <span class="text-[9px] text-amber-400 font-bold">9:00 PM</span>
                    </div>
                  </div>
                </div>

                <!-- Phone Bottom Nav Mockup -->
                <div class="pt-3 border-t border-slate-800 flex justify-around text-slate-400 pb-2">
                  <div class="flex flex-col items-center gap-0.5 text-[#00F5D4]">
                    <i data-lucide="layout-dashboard" class="w-4 h-4"></i>
                    <span class="text-[8px] font-bold">Home</span>
                  </div>
                  <div class="flex flex-col items-center gap-0.5">
                    <i data-lucide="users" class="w-4 h-4"></i>
                    <span class="text-[8px]">Family</span>
                  </div>
                  <div class="flex flex-col items-center gap-0.5">
                    <i data-lucide="activity" class="w-4 h-4"></i>
                    <span class="text-[8px]">Vitals</span>
                  </div>
                  <div class="flex flex-col items-center gap-0.5">
                    <i data-lucide="pill" class="w-4 h-4"></i>
                    <span class="text-[8px]">Meds</span>
                  </div>
                  <div class="flex flex-col items-center gap-0.5">
                    <i data-lucide="settings" class="w-4 h-4"></i>
                    <span class="text-[8px]">Settings</span>
                  </div>
                </div>

              </div>

            </div>

          </div>

        </div>

      </section>

      <!-- Interactive Web-to-Mobile Simulator Widget -->
      <section id="simulator" class="py-20 bg-slate-100/70 dark:bg-[#0F1A2E]/50 border-y border-slate-200/80 dark:border-slate-800">
        <div class="max-w-6xl mx-auto px-6">
          
          <div class="text-center max-w-2xl mx-auto mb-12">
            <span class="text-xs font-bold uppercase tracking-wider text-[#18A999] dark:text-[#00F5D4]">Real-Time Telemetry & Sync Test</span>
            <h2 class="text-3xl font-extrabold tracking-tight mt-2 text-slate-900 dark:text-white">
              Interactive Web ↔ Mobile Adherence Simulator
            </h2>
            <p class="text-slate-600 dark:text-slate-400 text-sm mt-2">
              Toggle medications below to witness instant adherence score calculation and simulated mobile push notifications across the cloud vault.
            </p>
          </div>

          <!-- Simulator Card -->
          <div class="rounded-3xl bg-white dark:bg-[#112240] border border-slate-200 dark:border-slate-700/80 shadow-2xl p-6 sm:p-10 grid md:grid-cols-12 gap-8 items-center">
            
            <!-- Left: Toggleable Pill Checklist -->
            <div class="md:col-span-7 space-y-3">
              <div class="flex items-center justify-between pb-3 border-b border-slate-100 dark:border-slate-700/60">
                <span class="font-bold text-sm text-slate-900 dark:text-white">Grandma Rose's Prescriptions</span>
                <span id="simulator-badge" class="px-2.5 py-1 rounded-full text-xs font-bold bg-[#18A999]/15 text-[#18A999] dark:text-[#00F5D4]">
                  Cloud Synced
                </span>
              </div>

              ${store.medicines.slice(0, 4).map(m => `
                <div class="p-4 rounded-2xl border ${m.status === 'TAKEN' ? 'bg-emerald-500/5 border-emerald-500/30' : 'bg-slate-50 dark:bg-slate-800/40 border-slate-200 dark:border-slate-700'} flex items-center justify-between transition cursor-pointer" onclick="window.simulatorToggle('${m.id}')">
                  <div class="flex items-center gap-3">
                    <button class="w-7 h-7 rounded-lg flex items-center justify-center ${m.status === 'TAKEN' ? 'bg-[#18A999] text-white' : 'border-2 border-slate-300 dark:border-slate-600 text-transparent'}">
                      <i data-lucide="check" class="w-4 h-4"></i>
                    </button>
                    <div>
                      <div class="text-sm font-bold ${m.status === 'TAKEN' ? 'line-through text-slate-400' : 'text-slate-900 dark:text-white'}">${m.name} ${m.dosage}</div>
                      <div class="text-xs text-slate-500 dark:text-slate-400">${m.slot} • ${m.time}</div>
                    </div>
                  </div>
                  <span class="text-xs font-bold px-2.5 py-1 rounded-full ${m.status === 'TAKEN' ? 'bg-emerald-500/20 text-emerald-600 dark:text-emerald-400' : 'bg-amber-500/20 text-amber-600 dark:text-amber-400'}">
                    ${m.status}
                  </span>
                </div>
              `).join('')}
            </div>

            <!-- Right: Live Synchronized Adherence Gauge -->
            <div class="md:col-span-5 flex flex-col items-center justify-center p-6 rounded-2xl bg-gradient-to-br from-[#1769AA]/10 via-[#18A999]/10 to-transparent border border-[#1769AA]/20 text-center">
              
              <div class="relative w-36 h-36 flex items-center justify-center">
                <svg class="w-full h-full transform -rotate-90" viewBox="0 0 100 100">
                  <circle cx="50" cy="50" r="42" stroke="currentColor" stroke-width="10" class="text-slate-200 dark:text-slate-700" fill="transparent" />
                  <circle id="simulator-circle" cx="50" cy="50" r="42" stroke="currentColor" stroke-width="10" class="text-[#18A999]" fill="transparent"
                    stroke-dasharray="264" stroke-dashoffset="${264 - (264 * store.getAdherenceRate()) / 100}" stroke-linecap="round" />
                </svg>
                <div class="absolute inset-0 flex flex-col items-center justify-center">
                  <span id="simulator-percent" class="text-3xl font-black text-slate-900 dark:text-white">${store.getAdherenceRate()}%</span>
                  <span class="text-[10px] text-slate-500 font-semibold uppercase">Adherence</span>
                </div>
              </div>

              <h4 class="font-bold text-base mt-4 text-slate-900 dark:text-white">Household Medication Score</h4>
              <p class="text-xs text-slate-500 dark:text-slate-400 mt-1 max-w-xs">
                Real-time WebSocket event broadcast to all family mobile devices.
              </p>

              <div class="mt-4 p-3 rounded-xl bg-white dark:bg-[#0A1120] border border-slate-200 dark:border-slate-800 text-[11px] text-slate-600 dark:text-slate-300 w-full text-left flex items-center gap-2">
                <span class="w-2 h-2 rounded-full bg-emerald-500 animate-ping"></span>
                <span>Relay Latency: <strong>34ms</strong> (AES-256 Vault)</span>
              </div>

            </div>

          </div>

        </div>
      </section>

      <!-- Flutter Mobile Feature Tour -->
      <section id="features" class="py-24 max-w-7xl mx-auto px-6">
        
        <div class="text-center max-w-3xl mx-auto mb-16">
          <span class="text-xs font-bold uppercase tracking-wider text-[#1769AA] dark:text-[#00F5D4]">Full Caregiver Ecosystem</span>
          <h2 class="text-3xl sm:text-4xl font-extrabold tracking-tight mt-2 text-slate-900 dark:text-white">
            Built for Families, Built for Reliability
          </h2>
          <p class="text-slate-600 dark:text-slate-400 mt-3 text-base">
            Every feature in FamilyCare was designed around the challenges family caregivers face daily.
          </p>
        </div>

        <div class="grid md:grid-cols-2 lg:grid-cols-4 gap-8">
          
          <!-- Card 1 -->
          <div class="p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition">
            <div class="w-14 h-14 rounded-2xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center mb-6">
              <i data-lucide="users" class="w-7 h-7"></i>
            </div>
            <h3 class="text-xl font-bold text-slate-900 dark:text-white mb-2">Family Health Circle</h3>
            <p class="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
              Create generational profiles for elders, spouses, and kids with emergency contacts, blood type, and allergy alerts.
            </p>
          </div>

          <!-- Card 2 -->
          <div class="p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition">
            <div class="w-14 h-14 rounded-2xl bg-[#18A999]/10 text-[#18A999] dark:text-[#00F5D4] flex items-center justify-center mb-6">
              <i data-lucide="pill" class="w-7 h-7"></i>
            </div>
            <h3 class="text-xl font-bold text-slate-900 dark:text-white mb-2">Smart Pill Reminders</h3>
            <p class="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
              Scheduled checklists for morning, noon, and night with one-touch completion and automated adherence metrics.
            </p>
          </div>

          <!-- Card 3 -->
          <div class="p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition">
            <div class="w-14 h-14 rounded-2xl bg-[#028090]/10 text-[#028090] dark:text-[#00F5D4] flex items-center justify-center mb-6">
              <i data-lucide="file-check" class="w-7 h-7"></i>
            </div>
            <h3 class="text-xl font-bold text-slate-900 dark:text-white mb-2">25MB Medical Vault</h3>
            <p class="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
              Drag-and-drop storage for lab reports, doctor prescriptions, and discharge summaries with instant in-browser PDF viewers.
            </p>
          </div>

          <!-- Card 4 -->
          <div class="p-8 rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl hover:-translate-y-1 transition">
            <div class="w-14 h-14 rounded-2xl bg-[#FF6B6B]/10 text-[#FF6B6B] flex items-center justify-center mb-6">
              <i data-lucide="shield-alert" class="w-7 h-7"></i>
            </div>
            <h3 class="text-xl font-bold text-slate-900 dark:text-white mb-2">Instant SOS Dispatch</h3>
            <p class="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
              One-touch emergency beacon relaying GPS coordinates and patient medical history to designated emergency responders.
            </p>
          </div>

        </div>

      </section>

      <!-- App Download & QR Code Section -->
      <section id="download" class="py-20 bg-gradient-to-br from-[#1769AA]/10 via-[#18A999]/10 to-transparent border-t border-slate-200 dark:border-slate-800">
        <div class="max-w-6xl mx-auto px-6">
          
          <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800 shadow-2xl p-8 sm:p-14 grid lg:grid-cols-12 gap-10 items-center">
            
            <div class="lg:col-span-7 space-y-6">
              <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#1769AA]/15 text-[#1769AA] dark:text-[#00F5D4] text-xs font-bold">
                <i data-lucide="download" class="w-4 h-4"></i> Mobile Release v1.0.0
              </div>
              <h2 class="text-3xl sm:text-4xl font-extrabold text-slate-900 dark:text-white tracking-tight">
                Install the FamilyCare Mobile App on Your Device
              </h2>
              <p class="text-slate-600 dark:text-slate-300 text-sm sm:text-base leading-relaxed">
                Take health management wherever you go. Compatible with Android 10+ and iOS 15+. Includes instant background sync, biometric lock, and offline vault caching.
              </p>

              <!-- App Store Badges -->
              <div class="flex flex-wrap gap-4 pt-2">
                <!-- Google Play Badge -->
                <button onclick="window.mockDownload('Google Play')" class="px-5 py-3 rounded-2xl bg-black text-white flex items-center gap-3 hover:opacity-90 transition shadow-md">
                  <i data-lucide="play" class="w-6 h-6 text-emerald-400 fill-emerald-400"></i>
                  <div class="text-left">
                    <div class="text-[9px] uppercase tracking-wider text-slate-400">Get it on</div>
                    <div class="text-xs font-extrabold">Google Play</div>
                  </div>
                </button>

                <!-- Apple App Store Badge -->
                <button onclick="window.mockDownload('App Store')" class="px-5 py-3 rounded-2xl bg-black text-white flex items-center gap-3 hover:opacity-90 transition shadow-md">
                  <i data-lucide="apple" class="w-6 h-6 text-white fill-white"></i>
                  <div class="text-left">
                    <div class="text-[9px] uppercase tracking-wider text-slate-400">Download on the</div>
                    <div class="text-xs font-extrabold">App Store</div>
                  </div>
                </button>

                <!-- Direct APK Download Card -->
                <button onclick="window.mockDownload('Direct APK')" class="px-5 py-3 rounded-2xl border border-slate-300 dark:border-slate-700 hover:border-[#18A999] flex items-center gap-3 transition">
                  <i data-lucide="file-down" class="w-6 h-6 text-[#18A999]"></i>
                  <div class="text-left">
                    <div class="text-[9px] uppercase tracking-wider text-slate-400">Direct APK (Android)</div>
                    <div class="text-xs font-extrabold text-slate-900 dark:text-white">v1.0.0 (18.4 MB)</div>
                  </div>
                </button>
              </div>

              <div class="text-xs text-slate-400 flex items-center gap-2 pt-2">
                <i data-lucide="shield-check" class="w-4 h-4 text-emerald-500"></i>
                <span>MD5: <code>9f8a84b130e9d57a2c74e11</code> • SHA-256 Verified Safe</span>
              </div>
            </div>

            <!-- QR Code Card -->
            <div class="lg:col-span-5 flex flex-col items-center p-8 rounded-3xl bg-slate-50 dark:bg-[#112240] border border-slate-200 dark:border-slate-700 text-center">
              
              <!-- Clean SVG QR Code -->
              <div class="p-4 bg-white rounded-2xl shadow-md">
                <svg class="w-44 h-44 text-slate-900" viewBox="0 0 100 100" fill="currentColor">
                  <!-- QR Pattern Mockup -->
                  <rect x="0" y="0" width="30" height="30" rx="4" />
                  <rect x="5" y="5" width="20" height="20" fill="white" />
                  <rect x="10" y="10" width="10" height="10" />

                  <rect x="70" y="0" width="30" height="30" rx="4" />
                  <rect x="75" y="5" width="20" height="20" fill="white" />
                  <rect x="80" y="10" width="10" height="10" />

                  <rect x="0" y="70" width="30" height="30" rx="4" />
                  <rect x="5" y="75" width="20" height="20" fill="white" />
                  <rect x="10" y="80" width="10" height="10" />

                  <!-- Random Data Dots -->
                  <rect x="40" y="10" width="8" height="8" />
                  <rect x="52" y="10" width="8" height="8" />
                  <rect x="40" y="22" width="8" height="8" />
                  <rect x="52" y="34" width="8" height="8" />
                  <rect x="10" y="45" width="8" height="8" />
                  <rect x="25" y="45" width="8" height="8" />
                  <rect x="40" y="45" width="16" height="8" />
                  <rect x="65" y="45" width="8" height="8" />
                  <rect x="80" y="45" width="8" height="8" />
                  <rect x="40" y="65" width="8" height="8" />
                  <rect x="52" y="75" width="8" height="8" />
                  <rect x="70" y="75" width="14" height="8" />
                  <rect x="75" y="65" width="8" height="8" />
                  <rect x="40" y="85" width="16" height="8" />
                </svg>
              </div>

              <div class="mt-4">
                <div class="font-bold text-sm text-slate-900 dark:text-white">Scan with Camera</div>
                <div class="text-xs text-slate-500 dark:text-slate-400 mt-1">Instant App Pair & APK Install</div>
              </div>

            </div>

          </div>

        </div>
      </section>

      <!-- Security & HIPAA Compliance Banner -->
      <section id="security" class="py-16 bg-[#0A1120] text-white">
        <div class="max-w-7xl mx-auto px-6 grid md:grid-cols-3 gap-8 items-center">
          
          <div class="flex items-center gap-4">
            <div class="p-3 rounded-2xl bg-[#1769AA]/20 text-[#00F5D4]">
              <i data-lucide="lock" class="w-8 h-8"></i>
            </div>
            <div>
              <div class="font-bold text-base">Owner-Scoped IDOR Shield</div>
              <div class="text-xs text-slate-400">Strict zero-trust data segregation for all family units.</div>
            </div>
          </div>

          <div class="flex items-center gap-4">
            <div class="p-3 rounded-2xl bg-[#18A999]/20 text-[#00F5D4]">
              <i data-lucide="shield-check" class="w-8 h-8"></i>
            </div>
            <div>
              <div class="font-bold text-base">HIPAA & GDPR Standards</div>
              <div class="text-xs text-slate-400">Compliant telemetry encryption at rest and in transit.</div>
            </div>
          </div>

          <div class="flex items-center gap-4">
            <div class="p-3 rounded-2xl bg-amber-500/20 text-amber-400">
              <i data-lucide="key" class="w-8 h-8"></i>
            </div>
            <div>
              <div class="font-bold text-base">Client-Side Biometric Keys</div>
              <div class="text-xs text-slate-400">No passwords or private health logs stored unencrypted.</div>
            </div>
          </div>

        </div>
      </section>

      <!-- Public Footer -->
      <footer class="bg-white dark:bg-[#070D18] border-t border-slate-200 dark:border-slate-800/80 py-12">
        <div class="max-w-7xl mx-auto px-6 flex flex-col md:flex-row items-center justify-between gap-6 text-xs text-slate-500">
          
          <div class="flex items-center gap-3">
            <div class="w-8 h-8 rounded-full bg-gradient-to-tr from-[#18A999] to-[#1769AA] flex items-center justify-center p-[1.5px]">
              <div class="w-full h-full rounded-full bg-[#0A1120] flex items-center justify-center">
                <i data-lucide="shield" class="w-4 h-4 text-[#00F5D4]"></i>
              </div>
            </div>
            <span>FamilyCare HealthSphere Platform • Synchronized with Flutter App v1.0.0</span>
          </div>

          <div class="flex items-center gap-6">
            <a href="#features" class="hover:text-slate-900 dark:hover:text-white transition">Features</a>
            <a href="#simulator" class="hover:text-slate-900 dark:hover:text-white transition">Sync Engine</a>
            <a href="#security" class="hover:text-slate-900 dark:hover:text-white transition">HIPAA Policy</a>
            <a href="#/login" class="hover:text-slate-900 dark:hover:text-white transition">Sign In</a>
          </div>

          <div>
            &copy; 2026 FamilyCare Systems Inc. All rights reserved.
          </div>

        </div>
      </footer>

    </div>
  `;
}
