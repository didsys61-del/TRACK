-- Merge the company-manager profile visibility rule into the existing self-read policy.
-- This avoids stacking permissive SELECT policies while keeping row visibility company-scoped.
drop policy if exists profiles_select_company_managers on public.profiles;
drop policy if exists profiles_select_self on public.profiles;
create policy profiles_select_self
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or exists (
    select 1
    from public.company_members mine
    join public.company_members target on target.company_id = mine.company_id
    where mine.user_id = (select auth.uid())
      and mine.is_active
      and mine.role in ('owner','admin','dispatcher')
      and target.user_id = profiles.id
      and target.is_active
  )
);
