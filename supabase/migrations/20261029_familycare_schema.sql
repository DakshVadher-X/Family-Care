-- =============================================================================
-- FamilyCare Platform - Comprehensive Idempotent Supabase Schema Migration
-- Migration Date: 2026-10-29
-- Tables: profiles, households, household_members, family_members, medicines,
--         appointments, health_records, vitals, activity_logs, support_tickets,
--         family_chat, emergency_events, storage.buckets (health_vault)
-- =============================================================================

-- Ensure cryptographic functions are available
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =============================================================================
-- 1. PROFILES & AUTH TRIGGER
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL,
  full_name TEXT,
  role TEXT DEFAULT 'FAMILY_ADMIN',
  avatar_url TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'Profiles: users can view own profile'
  ) THEN
    CREATE POLICY "Profiles: users can view own profile"
      ON public.profiles FOR SELECT TO authenticated
      USING (auth.uid() = id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'Profiles: users can update own profile'
  ) THEN
    CREATE POLICY "Profiles: users can update own profile"
      ON public.profiles FOR UPDATE TO authenticated
      USING (auth.uid() = id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profiles' AND policyname = 'Profiles: users can insert own profile'
  ) THEN
    CREATE POLICY "Profiles: users can insert own profile"
      ON public.profiles FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = id);
  END IF;
END $$;

-- Idempotent Signup Trigger
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, role)
  VALUES (
    new.id,
    new.email,
    COALESCE(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', split_part(new.email, '@', 1)),
    COALESCE(new.raw_user_meta_data->>'role', 'FAMILY_ADMIN')
  )
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email,
    full_name = COALESCE(EXCLUDED.full_name, public.profiles.full_name),
    updated_at = now();
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();

-- =============================================================================
-- 2. MULTI-USER HOUSEHOLD / FAMILY GROUP SHARING
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.households (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  name TEXT NOT NULL,
  owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.household_members (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  household_id TEXT NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'MEMBER', -- 'OWNER' | 'CAREGIVER' | 'MEMBER'
  joined_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE (household_id, user_id)
);

ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_members ENABLE ROW LEVEL SECURITY;

-- Helper security definer function to avoid recursive RLS evaluations
CREATE OR REPLACE FUNCTION public.is_household_member(h_id TEXT)
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.household_members
    WHERE household_id = h_id AND user_id = auth.uid()
  );
$$ LANGUAGE sql SECURITY DEFINER STABLE;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'households' AND policyname = 'Households: members can view'
  ) THEN
    CREATE POLICY "Households: members can view"
      ON public.households FOR SELECT TO authenticated
      USING (owner_id = auth.uid() OR public.is_household_member(id));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'households' AND policyname = 'Households: owners can insert/modify'
  ) THEN
    CREATE POLICY "Households: owners can insert/modify"
      ON public.households FOR ALL TO authenticated
      USING (owner_id = auth.uid())
      WITH CHECK (owner_id = auth.uid());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'household_members' AND policyname = 'Household Members: view allowed'
  ) THEN
    CREATE POLICY "Household Members: view allowed"
      ON public.household_members FOR SELECT TO authenticated
      USING (user_id = auth.uid() OR public.is_household_member(household_id));
  END IF;
END $$;

-- =============================================================================
-- 3. DOMAIN TABLES (PRIMARY KEY TEXT to support UUID & legacy string IDs)
-- =============================================================================

-- 3.1 Family Members
CREATE TABLE IF NOT EXISTS public.family_members (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  relation TEXT,
  age INT DEFAULT 0,
  blood_type TEXT DEFAULT 'O+',
  condition TEXT DEFAULT 'General Wellness',
  allergies JSONB DEFAULT '[]'::jsonb,
  caregiver TEXT DEFAULT 'Family Caregiver',
  status TEXT DEFAULT 'STABLE',
  metric TEXT DEFAULT 'Normal',
  color_value BIGINT DEFAULT 4280656875,
  icon_key TEXT DEFAULT 'person',
  emergency_phone TEXT DEFAULT '+1 (555) 911-2048',
  has_tracker_band BOOLEAN DEFAULT FALSE,
  tracker_band_model TEXT,
  battery_level INT DEFAULT 88,
  last_sync_time TEXT DEFAULT 'Just now',
  steps_today INT DEFAULT 0,
  step_goal INT DEFAULT 6000,
  sleep_hours TEXT DEFAULT '7h',
  mood TEXT DEFAULT 'Good',
  water_cups INT DEFAULT 0,
  today_symptoms JSONB DEFAULT '[]'::jsonb,
  meals_checked JSONB DEFAULT '{"Breakfast": true, "Lunch": true, "Dinner": false}'::jsonb,
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 3.2 Medicines
CREATE TABLE IF NOT EXISTS public.medicines (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  dosage TEXT DEFAULT '1 dose',
  time TEXT DEFAULT '8:00 AM',
  slot TEXT DEFAULT 'Morning',
  for_whom TEXT DEFAULT 'All',
  member_id TEXT,
  instructions TEXT DEFAULT 'Take with water',
  is_taken BOOLEAN DEFAULT FALSE,
  taken_on TEXT,
  remaining_stock INT DEFAULT 30,
  total_stock INT DEFAULT 30,
  color_value BIGINT DEFAULT 4280656875,
  pharmacy_phone TEXT DEFAULT '+1 (555) 742-7629',
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 3.3 Appointments
CREATE TABLE IF NOT EXISTS public.appointments (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  doctor_name TEXT NOT NULL,
  specialty TEXT DEFAULT 'General Medicine',
  date_time TEXT DEFAULT 'TBD',
  clinic_address TEXT DEFAULT 'HealthSphere Clinic',
  status TEXT DEFAULT 'UPCOMING',
  member_target TEXT DEFAULT 'Family Member',
  phone TEXT DEFAULT '+1 (555) 234-5678',
  reminder TEXT DEFAULT '1 day before',
  reminder_channel TEXT DEFAULT 'Notification',
  scheduled_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 3.4 Health Records
CREATE TABLE IF NOT EXISTS public.health_records (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  category TEXT DEFAULT 'Lab Reports',
  date TEXT DEFAULT 'Today',
  file_size TEXT DEFAULT '1.2 MB',
  member_name TEXT DEFAULT 'Family Member',
  doctor_notes TEXT DEFAULT 'Verified document.',
  file_type TEXT DEFAULT 'PDF',
  storage_path TEXT, -- Reference to private storage bucket health_vault
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 3.5 Vitals
CREATE TABLE IF NOT EXISTS public.vitals (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  member_name TEXT NOT NULL,
  blood_pressure_sys INT DEFAULT 120,
  blood_pressure_dia INT DEFAULT 80,
  blood_glucose INT DEFAULT 95,
  glucose_context TEXT DEFAULT 'Fasting',
  heart_rate INT DEFAULT 72,
  spo2 INT DEFAULT 98,
  weight NUMERIC DEFAULT 65.0,
  status TEXT DEFAULT 'NORMAL',
  notes TEXT DEFAULT '',
  timestamp TIMESTAMPTZ DEFAULT now()
);

-- 3.6 Activity Logs
CREATE TABLE IF NOT EXISTS public.activity_logs (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  description TEXT DEFAULT '',
  actor_name TEXT DEFAULT 'FamilyCare Vault',
  target_member TEXT DEFAULT 'All',
  type TEXT DEFAULT 'MEDICINE',
  timestamp TIMESTAMPTZ DEFAULT now()
);

-- 3.7 Support Tickets
CREATE TABLE IF NOT EXISTS public.support_tickets (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_name TEXT DEFAULT 'Family User',
  user_email TEXT DEFAULT '',
  category TEXT DEFAULT 'General Help',
  priority TEXT DEFAULT 'Medium',
  subject TEXT NOT NULL,
  description TEXT DEFAULT '',
  status TEXT DEFAULT 'OPEN',
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 3.8 Family Chat
CREATE TABLE IF NOT EXISTS public.family_chat (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  sender_name TEXT NOT NULL,
  sender_role TEXT DEFAULT 'Member',
  text TEXT NOT NULL,
  quick_tag TEXT,
  timestamp TIMESTAMPTZ DEFAULT now()
);

-- 3.9 Emergency Events
CREATE TABLE IF NOT EXISTS public.emergency_events (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  household_id TEXT REFERENCES public.households(id) ON DELETE SET NULL,
  member_name TEXT,
  trigger_type TEXT,
  contact_name TEXT,
  contact_phone TEXT,
  latitude NUMERIC,
  longitude NUMERIC,
  location_status TEXT,
  sms_composer_opened BOOLEAN DEFAULT FALSE,
  timestamp TIMESTAMPTZ DEFAULT now()
);

-- =============================================================================
-- 4. ROW LEVEL SECURITY (RLS) POLICIES FOR DOMAIN TABLES
-- Strict, restrictive isolation: Accessible only by owner OR confirmed household members.
-- Never public.
-- =============================================================================

ALTER TABLE public.family_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medicines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.appointments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.health_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vitals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.family_chat ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.emergency_events ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  -- Macro loop across household-sharable tables
  FOR t IN SELECT unnest(ARRAY[
    'family_members',
    'medicines',
    'appointments',
    'health_records',
    'vitals',
    'activity_logs',
    'family_chat',
    'emergency_events'
  ]) LOOP
    EXECUTE format('
      DROP POLICY IF EXISTS "%s_select_policy" ON public.%I;
      CREATE POLICY "%s_select_policy" ON public.%I
        FOR SELECT TO authenticated
        USING (user_id = auth.uid() OR (household_id IS NOT NULL AND public.is_household_member(household_id)));

      DROP POLICY IF EXISTS "%s_insert_policy" ON public.%I;
      CREATE POLICY "%s_insert_policy" ON public.%I
        FOR INSERT TO authenticated
        WITH CHECK (user_id = auth.uid());

      DROP POLICY IF EXISTS "%s_update_policy" ON public.%I;
      CREATE POLICY "%s_update_policy" ON public.%I
        FOR UPDATE TO authenticated
        USING (user_id = auth.uid() OR (household_id IS NOT NULL AND public.is_household_member(household_id)))
        WITH CHECK (user_id = auth.uid() OR (household_id IS NOT NULL AND public.is_household_member(household_id)));

      DROP POLICY IF EXISTS "%s_delete_policy" ON public.%I;
      CREATE POLICY "%s_delete_policy" ON public.%I
        FOR DELETE TO authenticated
        USING (user_id = auth.uid());
    ', t, t, t, t, t, t, t, t);
  END LOOP;
END $$;

-- Support Tickets RLS (User private)
DO $$ BEGIN
  DROP POLICY IF EXISTS "support_tickets_select_policy" ON public.support_tickets;
  CREATE POLICY "support_tickets_select_policy" ON public.support_tickets
    FOR SELECT TO authenticated
    USING (user_id = auth.uid());

  DROP POLICY IF EXISTS "support_tickets_insert_policy" ON public.support_tickets;
  CREATE POLICY "support_tickets_insert_policy" ON public.support_tickets
    FOR INSERT TO authenticated
    WITH CHECK (user_id = auth.uid());

  DROP POLICY IF EXISTS "support_tickets_update_policy" ON public.support_tickets;
  CREATE POLICY "support_tickets_update_policy" ON public.support_tickets
    FOR UPDATE TO authenticated
    USING (user_id = auth.uid());
END $$;

-- =============================================================================
-- 5. STORAGE BUCKET: health_vault & RESTRICTIVE STORAGE POLICIES
-- =============================================================================

INSERT INTO storage.buckets (id, name, public)
VALUES ('health_vault', 'health_vault', false)
ON CONFLICT (id) DO UPDATE SET public = false;

DO $$ BEGIN
  DROP POLICY IF EXISTS "health_vault_insert_policy" ON storage.objects;
  CREATE POLICY "health_vault_insert_policy" ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (
      bucket_id = 'health_vault' AND
      (storage.foldername(name))[1] = auth.uid()::text
    );

  DROP POLICY IF EXISTS "health_vault_select_policy" ON storage.objects;
  CREATE POLICY "health_vault_select_policy" ON storage.objects
    FOR SELECT TO authenticated
    USING (
      bucket_id = 'health_vault' AND
      (storage.foldername(name))[1] = auth.uid()::text
    );

  DROP POLICY IF EXISTS "health_vault_delete_policy" ON storage.objects;
  CREATE POLICY "health_vault_delete_policy" ON storage.objects
    FOR DELETE TO authenticated
    USING (
      bucket_id = 'health_vault' AND
      (storage.foldername(name))[1] = auth.uid()::text
    );
END $$;

