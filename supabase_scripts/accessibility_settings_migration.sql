-- Accessibility preferences, kept separately per child and per adult.
--
--   children.settings  — the child's display + audio preferences
--     { "text_scale": 1.0, "color_theme": "light" | "dark" | "pastel" | "highContrast",
--       "font_family": "OpenDyslexic", "music_volume": 0.5, "sfx_volume": 0.75,
--       "reading_speed": 0.5 }
--   profiles.settings  — the parent/teacher/admin's own display preferences
--     { "text_scale": 1.0, "color_theme": "light", "font_family": "Nunito" }
--
-- Safe to run more than once.

alter table public.children
  add column if not exists settings jsonb not null default '{}'::jsonb;

alter table public.profiles
  add column if not exists settings jsonb not null default '{}'::jsonb;

-- The app updates these rows directly, so the signed-in user needs UPDATE
-- on their own profile and on their own children. Skip these if equivalent
-- policies already exist.
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'profiles'
      and policyname = 'profiles_update_own_settings'
  ) then
    create policy profiles_update_own_settings on public.profiles
      for update using (auth.uid() = id) with check (auth.uid() = id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'children'
      and policyname = 'children_update_by_parent'
  ) then
    create policy children_update_by_parent on public.children
      for update using (auth.uid() in (parent_id, id))
      with check (auth.uid() in (parent_id, id));
  end if;
end $$;
