/**
 * Encrypted Medical Records Vault View
 * Category filtering, Drag-and-Drop file upload zone (up to 25MB),
 * document table, and built-in modal document viewer.
 */

import { store } from '../store.js';

let activeCategoryFilter = 'All';

export function setRecordCategoryFilter(cat) {
  activeCategoryFilter = cat;
  const container = document.getElementById('app');
  if (container) {
    const mainSlot = container.querySelector('main');
    if (mainSlot) {
      mainSlot.innerHTML = renderRecords();
      if (window.lucide) window.lucide.createIcons();
    }
  }
}

export function renderRecords() {
  const filteredRecords = store.records.filter(r => {
    return activeCategoryFilter === 'All' || r.category === activeCategoryFilter;
  });

  const categories = ['All', 'Lab Reports', 'Prescriptions', 'Discharge Summaries', 'Vaccines'];

  return `
    <div class="space-y-8">
      
      <!-- Top Title Bar -->
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 class="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white tracking-tight">Encrypted Records Vault</h1>
          <p class="text-xs sm:text-sm text-slate-500 dark:text-slate-400 mt-1">
            Store, view, and share HIPAA-compliant medical files (PDF, JPG, PNG up to 25 MB).
          </p>
        </div>
        
        <div class="flex items-center gap-2">
          <span class="px-3.5 py-1.5 rounded-full bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 text-xs font-bold flex items-center gap-1.5 border border-emerald-500/20">
            <i data-lucide="lock" class="w-3.5 h-3.5"></i>
            <span>AES-256 Validated</span>
          </span>
        </div>
      </div>

      <!-- Drag & Drop Upload Zone -->
      <div id="drop-zone" 
        ondragover="window.handleDragOver(event)" 
        ondragleave="window.handleDragLeave(event)" 
        ondrop="window.handleDropFile(event)"
        class="relative border-2 border-dashed border-slate-300 dark:border-slate-700 hover:border-[#18A999] rounded-3xl p-8 sm:p-12 text-center bg-white dark:bg-[#0F1A2E] shadow-xl transition cursor-pointer">
        
        <input type="file" id="record-file-input" class="hidden" accept=".pdf,.jpg,.jpeg,.png" onchange="window.handleFileInput(this.files)">
        
        <div onclick="document.getElementById('record-file-input').click()" class="space-y-4">
          <div class="w-16 h-16 rounded-3xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center mx-auto">
            <i data-lucide="cloud-upload" class="w-8 h-8"></i>
          </div>

          <div>
            <h3 class="text-lg font-bold text-slate-900 dark:text-white">
              Drag & drop medical files here, or <span class="text-[#18A999] underline">browse</span>
            </h3>
            <p class="text-xs text-slate-500 dark:text-slate-400 mt-1">
              Supports PDF, PNG, JPG up to 25 MB per document • Client-side encryption applied before relay
            </p>
          </div>
        </div>

        <!-- Simulated Upload Progress Bar (hidden by default) -->
        <div id="upload-progress-container" class="hidden mt-6 max-w-md mx-auto space-y-2">
          <div class="flex justify-between text-xs font-bold">
            <span id="upload-filename" class="text-slate-700 dark:text-slate-300 truncate">Encrypting file...</span>
            <span id="upload-percent" class="text-[#18A999]">0%</span>
          </div>
          <div class="h-2 w-full bg-slate-200 dark:bg-slate-700 rounded-full overflow-hidden">
            <div id="upload-progress-bar" class="h-full bg-gradient-to-r from-[#1769AA] to-[#18A999] w-0 transition-all duration-200"></div>
          </div>
        </div>

      </div>

      <!-- Category Filter Pills -->
      <div class="flex flex-wrap items-center gap-2">
        <span class="text-xs font-bold text-slate-400 mr-1">Category:</span>
        ${categories.map(cat => `
          <button onclick="window.filterRecordCategory('${cat}')" class="px-4 py-2 rounded-xl text-xs font-bold transition ${activeCategoryFilter === cat ? 'bg-[#1769AA] text-white shadow-sm' : 'bg-white dark:bg-[#0F1A2E] border border-slate-200 dark:border-slate-800 text-slate-600 dark:text-slate-300 hover:border-[#1769AA]'}">
            ${cat}
          </button>
        `).join('')}
      </div>

      <!-- Document Records Table / Cards -->
      <div class="rounded-3xl bg-white dark:bg-[#0F1A2E] border border-slate-200/80 dark:border-slate-800 shadow-xl overflow-hidden">
        
        <div class="overflow-x-auto">
          <table class="w-full text-left text-xs">
            
            <thead class="bg-slate-50 dark:bg-slate-800/60 border-b border-slate-200/80 dark:border-slate-800 text-slate-400 font-bold uppercase tracking-wider">
              <tr>
                <th class="px-6 py-4">Document Title</th>
                <th class="px-6 py-4">Category</th>
                <th class="px-6 py-4">Family Member</th>
                <th class="px-6 py-4">Date</th>
                <th class="px-6 py-4">Size</th>
                <th class="px-6 py-4 text-right">Actions</th>
              </tr>
            </thead>

            <tbody class="divide-y divide-slate-100 dark:divide-slate-800/70">
              ${filteredRecords.map(rec => `
                <tr class="hover:bg-slate-50/70 dark:hover:bg-slate-800/40 transition">
                  
                  <td class="px-6 py-4">
                    <div class="flex items-center gap-3">
                      <div class="w-10 h-10 rounded-xl bg-[#1769AA]/10 text-[#1769AA] dark:text-[#00F5D4] flex items-center justify-center flex-shrink-0">
                        <i data-lucide="file-text" class="w-5 h-5"></i>
                      </div>
                      <div>
                        <div class="font-bold text-sm text-slate-900 dark:text-white">${rec.title}</div>
                        <div class="text-[11px] text-slate-500">${rec.doctor || 'Verified Lab Source'} • ${rec.encryption}</div>
                      </div>
                    </div>
                  </td>

                  <td class="px-6 py-4">
                    <span class="px-2.5 py-1 rounded-full bg-[#18A999]/15 text-[#18A999] dark:text-[#00F5D4] font-bold">
                      ${rec.category}
                    </span>
                  </td>

                  <td class="px-6 py-4 font-semibold text-slate-800 dark:text-slate-200">
                    ${rec.member}
                  </td>

                  <td class="px-6 py-4 text-slate-500">
                    ${rec.date}
                  </td>

                  <td class="px-6 py-4 font-mono text-slate-500">
                    ${rec.fileSize}
                  </td>

                  <td class="px-6 py-4 text-right">
                    <div class="flex items-center justify-end gap-2">
                      <button onclick="window.openDocumentViewer('${rec.id}')" class="px-3 py-1.5 rounded-xl bg-[#1769AA]/10 hover:bg-[#1769AA]/20 text-[#1769AA] dark:text-[#00F5D4] font-bold transition flex items-center gap-1">
                        <i data-lucide="eye" class="w-3.5 h-3.5"></i>
                        <span>View Inline</span>
                      </button>

                      <button onclick="window.downloadRecord('${rec.id}')" title="Download Document" class="p-1.5 rounded-xl border border-slate-300 dark:border-slate-700 hover:text-[#18A999] hover:border-[#18A999] transition">
                        <i data-lucide="download" class="w-4 h-4"></i>
                      </button>

                      <button onclick="window.deleteRecord('${rec.id}')" title="Delete from Vault" class="p-1.5 rounded-xl border border-slate-300 dark:border-slate-700 hover:text-red-500 hover:border-red-500 transition">
                        <i data-lucide="trash-2" class="w-4 h-4"></i>
                      </button>
                    </div>
                  </td>

                </tr>
              `).join('')}
            </tbody>

          </table>
        </div>

      </div>

    </div>
  `;
}
