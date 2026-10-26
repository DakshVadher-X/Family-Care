/**
 * FamilyCare Central Reactive State Store
 * Synchronizes in-memory state with localStorage and dispatches updates to listeners.
 */

import { api } from './api.js';

class Store {
  constructor() {
    this.listeners = new Set();
    this.loadInitialState();
  }

  loadInitialState() {
    // Theme
    const savedTheme = localStorage.getItem('fc_theme') || 'dark';
    this.theme = savedTheme;

    // User session
    const savedUser = localStorage.getItem('fc_user');
    this.currentUser = savedUser ? JSON.parse(savedUser) : {
      id: 'u-admin',
      name: 'Dr. Sarah Johnson',
      email: 'sarah.johnson@familycare.health',
      role: 'FAMILY_ADMIN',
      avatar: 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=150&auto=format&fit=crop&q=80'
    };

    // Family Members
    const savedMembers = localStorage.getItem('fc_members');
    this.familyMembers = savedMembers ? JSON.parse(savedMembers) : [
      {
        id: 'm-1',
        name: 'Grandma Rose',
        relation: 'Grandmother',
        age: 78,
        bloodType: 'O+',
        allergies: ['Penicillin', 'Sulfa'],
        conditions: ['Hypertension', 'Type-2 Diabetes'],
        assignedCaregiver: 'Dr. Sarah Johnson',
        status: 'Needs Attention',
        statusColor: 'amber',
        vitals: { hr: '72 bpm', bp: '128/82', spo2: '97%' },
        avatar: 'https://images.unsplash.com/photo-1581579438747-1dc8d17bbce4?w=150&auto=format&fit=crop&q=80'
      },
      {
        id: 'm-2',
        name: 'Arthur Johnson',
        relation: 'Spouse',
        age: 46,
        bloodType: 'A+',
        allergies: ['Peanuts'],
        conditions: ['High Cholesterol'],
        assignedCaregiver: 'Self',
        status: 'Optimal',
        statusColor: 'emerald',
        vitals: { hr: '68 bpm', bp: '118/78', spo2: '99%' },
        avatar: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150&auto=format&fit=crop&q=80'
      },
      {
        id: 'm-3',
        name: 'Leo Johnson',
        relation: 'Child',
        age: 12,
        bloodType: 'O+',
        allergies: ['Pollen'],
        conditions: ['Mild Asthma'],
        assignedCaregiver: 'Dr. Sarah Johnson',
        status: 'Optimal',
        statusColor: 'emerald',
        vitals: { hr: '82 bpm', bp: '110/70', spo2: '99%' },
        avatar: 'https://images.unsplash.com/photo-1544717305-2782549b5136?w=150&auto=format&fit=crop&q=80'
      },
      {
        id: 'm-4',
        name: 'Dr. Sarah Johnson',
        relation: 'Self',
        age: 42,
        bloodType: 'B+',
        allergies: ['None'],
        conditions: ['None'],
        assignedCaregiver: 'Primary Caregiver',
        status: 'Optimal',
        statusColor: 'emerald',
        vitals: { hr: '65 bpm', bp: '115/75', spo2: '99%' },
        avatar: 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=150&auto=format&fit=crop&q=80'
      }
    ];

    // Medicines & Prescriptions
    const savedMeds = localStorage.getItem('fc_medicines');
    this.medicines = savedMeds ? JSON.parse(savedMeds) : [
      {
        id: 'med-1',
        name: 'Lisinopril',
        dosage: '10 mg',
        slot: 'Morning',
        time: '08:00 AM',
        forMember: 'Grandma Rose',
        instructions: 'Take with a glass of water after breakfast',
        status: 'TAKEN', // 'TAKEN' | 'PENDING'
        updatedAt: '08:15 AM'
      },
      {
        id: 'med-2',
        name: 'Metformin HCl',
        dosage: '500 mg',
        slot: 'Morning',
        time: '08:00 AM',
        forMember: 'Grandma Rose',
        instructions: 'Take with food to minimize GI discomfort',
        status: 'TAKEN',
        updatedAt: '08:16 AM'
      },
      {
        id: 'med-3',
        name: 'Omega-3 EPA/DHA',
        dosage: '1000 mg',
        slot: 'Afternoon',
        time: '01:00 PM',
        forMember: 'Arthur Johnson',
        instructions: 'Take with lunch',
        status: 'TAKEN',
        updatedAt: '01:20 PM'
      },
      {
        id: 'med-4',
        name: 'Atorvastatin',
        dosage: '20 mg',
        slot: 'Night',
        time: '09:00 PM',
        forMember: 'Grandma Rose',
        instructions: 'Take before bedtime',
        status: 'PENDING',
        updatedAt: null
      },
      {
        id: 'med-5',
        name: 'Ventolin HFA (Albuterol)',
        dosage: '90 mcg (2 puffs)',
        slot: 'Evening',
        time: '06:00 PM',
        forMember: 'Leo Johnson',
        instructions: 'As needed before sports or evening play',
        status: 'PENDING',
        updatedAt: null
      }
    ];

    // Doctor Appointments
    const savedAppts = localStorage.getItem('fc_appointments');
    this.appointments = savedAppts ? JSON.parse(savedAppts) : [
      {
        id: 'appt-1',
        doctorName: 'Dr. Emily Vance',
        specialty: 'Cardiology',
        type: 'Telehealth Video Call',
        date: 'Today',
        time: '04:30 PM',
        forMember: 'Grandma Rose',
        location: 'Virtual Care Room #24',
        status: 'CONFIRMED',
        notes: 'Review 30-day blood pressure telemetry logs'
      },
      {
        id: 'appt-2',
        doctorName: 'Dr. Marcus Brody',
        specialty: 'Pediatrics',
        type: 'In-Clinic Consultation',
        date: 'Tomorrow',
        time: '10:15 AM',
        forMember: 'Leo Johnson',
        location: 'City Care Pavilion, Suite 402',
        status: 'CONFIRMED',
        notes: 'Annual pediatric spirometry and allergy review'
      },
      {
        id: 'appt-3',
        doctorName: 'Dr. Aisha Patel',
        specialty: 'Endocrinology',
        type: 'Telehealth Video Call',
        date: 'Sep 18, 2026',
        time: '02:00 PM',
        forMember: 'Grandma Rose',
        location: 'Virtual Care Room #12',
        status: 'SCHEDULED',
        notes: 'HbA1c routine follow-up'
      }
    ];

    // Encrypted Medical Records Vault
    const savedRecords = localStorage.getItem('fc_records');
    this.records = savedRecords ? JSON.parse(savedRecords) : [
      {
        id: 'rec-1',
        title: 'Comprehensive Metabolic & Lipid Panel',
        category: 'Lab Reports',
        member: 'Grandma Rose',
        doctor: 'Dr. Emily Vance',
        date: 'Sep 05, 2026',
        fileSize: '2.4 MB',
        fileType: 'PDF',
        encryption: 'AES-256 Validated',
        url: '#',
        previewText: 'GLUCOSE: 96 mg/dL (Normal: 70-99)\nCHOLESTEROL TOTAL: 184 mg/dL (Desirable: <200)\nHDL: 54 mg/dL\nLDL: 108 mg/dL\nTRIGLYCERIDES: 110 mg/dL\nHBA1C: 5.8% (Good Control)'
      },
      {
        id: 'rec-2',
        title: '12-Lead Electrocardiogram (ECG) Report',
        category: 'Lab Reports',
        member: 'Arthur Johnson',
        doctor: 'Dr. Emily Vance',
        date: 'Aug 22, 2026',
        fileSize: '4.8 MB',
        fileType: 'PDF',
        encryption: 'AES-256 Validated',
        url: '#',
        previewText: 'SINUS RHYTHM: 68 BPM\nPR INTERVAL: 152 ms\nQRS DURATION: 88 ms\nQT / QTc: 390 / 414 ms\nAXIS: Normal\nINTERPRETATION: Normal resting ECG. No ischemic changes.'
      },
      {
        id: 'rec-3',
        title: 'Pediatric Asthma Management & Vaccine Record',
        category: 'Vaccines',
        member: 'Leo Johnson',
        doctor: 'Dr. Marcus Brody',
        date: 'Aug 10, 2026',
        fileSize: '1.2 MB',
        fileType: 'PDF',
        encryption: 'AES-256 Validated',
        url: '#',
        previewText: 'IMMUNIZATIONS UP TO DATE:\n- MMR: Booster Complete\n- Tdap: Completed 2025\n- Seasonal Influenza: 2025-2026 Administered\nACTION PLAN: Keep Ventolin HFA inhaler available during vigorous physical activity.'
      },
      {
        id: 'rec-4',
        title: 'Post-Op Cardiology Discharge Summary',
        category: 'Discharge Summaries',
        member: 'Grandma Rose',
        doctor: 'St. Jude Heart Institute',
        date: 'Jul 14, 2026',
        fileSize: '8.1 MB',
        fileType: 'PDF',
        encryption: 'AES-256 Validated',
        url: '#',
        previewText: 'DISCHARGE DIAGNOSIS: Stable recovery, post-procedure observation.\nDISCHARGE MEDICATIONS: Lisinopril 10mg daily, Metformin 500mg BID.\nACTIVITY: Walk 20 minutes daily. Low sodium diet.'
      }
    ];

    // Notification Logs
    this.notifications = [
      {
        id: 'notif-1',
        title: 'Grandma Rose Telemetry Sync',
        message: 'Heart rate steady at 72 bpm. Morning BP 128/82 confirmed normal.',
        time: '12 mins ago',
        type: 'info',
        read: false
      },
      {
        id: 'notif-2',
        title: 'Pill Taken Confirmation',
        message: 'Lisinopril 10mg marked as taken via Mobile App sync.',
        time: '42 mins ago',
        type: 'success',
        read: false
      },
      {
        id: 'notif-3',
        title: 'Upcoming Telehealth Consultation',
        message: 'Video call with Dr. Emily Vance starts at 04:30 PM today.',
        time: '2 hours ago',
        type: 'warning',
        read: true
      }
    ];

    // Emergency Profile
    const savedProfile = localStorage.getItem('fc_emergency_profile');
    this.emergencyProfile = savedProfile ? JSON.parse(savedProfile) : {
      primaryMember: 'Grandma Rose',
      bloodType: 'O+',
      organDonor: 'Yes',
      allergies: 'Penicillin, Sulfa drugs',
      chronicConditions: 'Hypertension, Type-2 Diabetes',
      currentMedications: 'Lisinopril 10mg, Metformin 500mg, Atorvastatin 20mg',
      dnrStatus: 'No (Full Resuscitation)',
      primaryPhysician: {
        name: 'Dr. Emily Vance, MD',
        specialty: 'Cardiologist',
        clinic: 'St. Jude Heart Institute',
        phone: '+1 (555) 349-2910'
      },
      preferredHospital: 'Mercy General Hospital - Emergency Trauma Center (Level 1)',
      insurance: {
        provider: 'BlueCross BlueShield Premier Choice',
        policyNumber: 'BCBS-8923-410-FC',
        groupNumber: 'GRP-99812',
        insuredName: 'Dr. Sarah Johnson'
      },
      contacts: [
        { name: 'Dr. Sarah Johnson', relation: 'Daughter / Family Admin', phone: '+1 (555) 234-5678', priority: 'Primary' },
        { name: 'Arthur Johnson', relation: 'Son-in-law', phone: '+1 (555) 876-5432', priority: 'Secondary' },
        { name: 'City EMS & Emergency Dispatch', relation: 'Emergency Services', phone: '911', priority: 'Emergency' }
      ]
    };
  }

  save() {
    localStorage.setItem('fc_theme', this.theme);
    localStorage.setItem('fc_user', JSON.stringify(this.currentUser));
    localStorage.setItem('fc_members', JSON.stringify(this.familyMembers));
    localStorage.setItem('fc_medicines', JSON.stringify(this.medicines));
    localStorage.setItem('fc_appointments', JSON.stringify(this.appointments));
    localStorage.setItem('fc_records', JSON.stringify(this.records));
    localStorage.setItem('fc_emergency_profile', JSON.stringify(this.emergencyProfile));
    this.notify();
  }

  subscribe(listener) {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  notify() {
    this.listeners.forEach(fn => fn(this));
  }

  // Theme Action
  setTheme(newTheme) {
    this.theme = newTheme;
    localStorage.setItem('fc_theme', newTheme);
    if (newTheme === 'dark') {
      document.documentElement.classList.add('dark');
    } else {
      document.documentElement.classList.remove('dark');
    }
    this.notify();
  }

  toggleTheme() {
    this.setTheme(this.theme === 'dark' ? 'light' : 'dark');
  }

  // Auth Actions
  async login(email, password, role = 'FAMILY_ADMIN') {
    const res = await api.request('/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email, password, role })
    });

    this.currentUser = {
      id: res.user?.id || 'u-sarah',
      name: res.user?.name || 'Dr. Sarah Johnson',
      email: email,
      role: role,
      avatar: 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=150&auto=format&fit=crop&q=80'
    };
    api.setToken(res.token);
    this.save();
    return res;
  }

  async register(data) {
    const res = await api.request('/auth/register', {
      method: 'POST',
      body: JSON.stringify(data)
    });

    this.currentUser = {
      id: res.user?.id || 'u-' + Date.now(),
      name: data.fullName,
      email: data.email,
      role: data.role || 'FAMILY_ADMIN',
      avatar: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150&auto=format&fit=crop&q=80'
    };
    api.setToken(res.token);
    this.save();
    return res;
  }

  logout() {
    this.currentUser = null;
    api.setToken(null);
    localStorage.removeItem('fc_user');
    this.notify();
  }

  // Medicine Actions
  toggleMedicine(medId) {
    const med = this.medicines.find(m => m.id === medId);
    if (!med) return null;
    med.status = med.status === 'TAKEN' ? 'PENDING' : 'TAKEN';
    med.updatedAt = med.status === 'TAKEN' ? new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) : null;
    this.save();
    return med;
  }

  addMedicine(newMed) {
    const item = {
      id: 'med-' + Date.now(),
      status: 'PENDING',
      updatedAt: null,
      ...newMed
    };
    this.medicines.unshift(item);
    this.save();
    return item;
  }

  // Family Member Actions
  addFamilyMember(member) {
    const newMember = {
      id: 'm-' + Date.now(),
      status: 'Optimal',
      statusColor: 'emerald',
      vitals: { hr: '72 bpm', bp: '120/80', spo2: '99%' },
      avatar: 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=150&auto=format&fit=crop&q=80',
      ...member
    };
    this.familyMembers.push(newMember);
    this.save();
    return newMember;
  }

  // Appointment Actions
  bookAppointment(appt) {
    const item = {
      id: 'appt-' + Date.now(),
      status: 'CONFIRMED',
      ...appt
    };
    this.appointments.unshift(item);
    this.save();
    return item;
  }

  cancelAppointment(apptId) {
    this.appointments = this.appointments.filter(a => a.id !== apptId);
    this.save();
  }

  // Document Vault Actions
  uploadRecord(record) {
    const item = {
      id: 'rec-' + Date.now(),
      date: 'Today',
      encryption: 'AES-256 Validated',
      ...record
    };
    this.records.unshift(item);
    this.save();
    return item;
  }

  deleteRecord(recordId) {
    this.records = this.records.filter(r => r.id !== recordId);
    this.save();
  }

  // Emergency Profile Actions
  updateEmergencyProfile(updated) {
    this.emergencyProfile = { ...this.emergencyProfile, ...updated };
    this.save();
  }

  addEmergencyContact(contact) {
    this.emergencyProfile.contacts.push(contact);
    this.save();
  }

  deleteEmergencyContact(index) {
    this.emergencyProfile.contacts.splice(index, 1);
    this.save();
  }

  updateCurrentUser(userData) {
    this.currentUser = { ...this.currentUser, ...userData };
    this.save();
  }

  // Calculation helpers
  getAdherenceRate() {
    if (!this.medicines.length) return 0;
    const taken = this.medicines.filter(m => m.status === 'TAKEN').length;
    return Math.round((taken / this.medicines.length) * 100);
  }
}

export const store = new Store();
