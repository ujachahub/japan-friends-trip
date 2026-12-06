-- Run after expenses-edit-upgrade.sql.
begin;

create or replace function public.matsu_expense_edit_amount(
 p_code text, p_id uuid, p_actor text, p_place text, p_category text, p_note text,
 p_amount integer, p_currency text, p_rate numeric, p_rate_date date
)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 entry public.matsu_expenses%rowtype;
 fx numeric;
 fx_date date;
 amount_jpy integer;
 amount_won integer;
begin
 -- Reuse the metadata edit's validation, ownership check and row lock.
 -- Any failure in the conversion rolls back the metadata edit as well.
 perform public.matsu_expense_edit(p_code,p_id,p_actor,p_place,p_category,p_note);
 select * into strict entry from public.matsu_expenses where id=p_id;

 if p_currency is null or p_currency not in ('JPY','KRW') then
  raise exception '통화 선택이 올바르지 않습니다';
 end if;
 if p_amount is null or p_amount not between 1 and 10000000 then
  raise exception '금액은 1~10,000,000 이내여야 합니다';
 end if;

 if entry.krw_per_jpy is not null and entry.rate_date is not null then
  fx := entry.krw_per_jpy;
  fx_date := entry.rate_date;
 else
  fx := p_rate;
  fx_date := p_rate_date;
 end if;
 if fx is null or fx not between 0.1 and 100 then
  raise exception '적용 환율을 확인해 주세요';
 end if;
 if fx_date is null or fx_date not between entry.expense_date - 10 and entry.expense_date then
  raise exception '적용 환율 날짜를 확인해 주세요';
 end if;
 if p_currency='JPY' then
  amount_jpy := p_amount;
  amount_won := round(p_amount*fx)::integer;
 else
  amount_won := p_amount;
  amount_jpy := round(p_amount/fx)::integer;
 end if;
 if amount_jpy not between 1 and 10000000 or amount_won<1 then
  raise exception '변환 금액 범위를 확인해 주세요';
 end if;

 update public.matsu_expenses
 set original_amount=p_amount,currency=p_currency,amount_yen=amount_jpy,
     amount_krw=amount_won,krw_per_jpy=fx,rate_date=fx_date
 where id=p_id;

 return jsonb_build_object('original_amount',p_amount,'currency',p_currency,
  'amount_yen',amount_jpy,'amount_krw',amount_won,'krw_per_jpy',fx,'rate_date',fx_date);
end $$;

revoke all on function public.matsu_expense_edit_amount(text,uuid,text,text,text,text,integer,text,numeric,date) from public;
grant execute on function public.matsu_expense_edit_amount(text,uuid,text,text,text,text,integer,text,numeric,date) to anon,authenticated;
notify pgrst, 'reload schema';
commit;
