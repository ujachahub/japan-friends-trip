-- Run once in Supabase SQL Editor. Restaurant voting is independent of expense passwords.
-- Anyone with the public site can view votes and choose one of four names.
-- This is an informal poll: selecting a name does not verify identity.
create table if not exists public.matsu_restaurant_votes (
  food_id text not null check (char_length(food_id) between 1 and 60),
  voter text not null check (voter in ('상크미유자','깜찍이재나','예뿌니혀나','쎅시걸옥진')),
  created_at timestamptz not null default now(),
  primary key (food_id,voter)
);
alter table public.matsu_restaurant_votes enable row level security;
revoke all on public.matsu_restaurant_votes from public,anon,authenticated;

create or replace function public.matsu_votes_public_list()
returns table(food_id text,voter text)
language sql stable security definer set search_path='' as $$
  select v.food_id,v.voter from public.matsu_restaurant_votes v
$$;

create or replace function public.matsu_votes_public_toggle(p_food_id text,p_voter text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_voter is null or p_voter not in ('상크미유자','깜찍이재나','예뿌니혀나','쎅시걸옥진')
     or p_food_id is null or char_length(p_food_id) not between 1 and 60 then
    raise exception '투표 정보가 올바르지 않습니다';
  end if;
  if exists (select 1 from public.matsu_restaurant_votes v where v.food_id=p_food_id and v.voter=p_voter) then
    delete from public.matsu_restaurant_votes v where v.food_id=p_food_id and v.voter=p_voter;
  else
    insert into public.matsu_restaurant_votes(food_id,voter) values(p_food_id,p_voter)
    on conflict (food_id,voter) do nothing;
  end if;
end $$;

revoke all on function public.matsu_votes_public_list(),public.matsu_votes_public_toggle(text,text) from public;
grant execute on function public.matsu_votes_public_list(),public.matsu_votes_public_toggle(text,text) to anon,authenticated;
-- Expense tables and access codes are not changed.
