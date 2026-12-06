-- Run after expenses-currency-upgrade.sql.
begin;

alter table public.matsu_expenses
 add column if not exists is_payback boolean not null default false,
 add column if not exists note text;

alter table public.matsu_expenses
 drop constraint if exists matsu_expenses_category_check,
 add constraint matsu_expenses_category_check
 check (category in ('식비','교통','숙소','관광','쇼핑','기타'));

create or replace function public.matsu_expense_list_details(p_code text)
returns table(
 id uuid, place text, amount_yen integer, amount_krw integer,
 original_amount integer, currency text, krw_per_jpy numeric, rate_date date,
 category text, created_by text, created_at timestamptz, expense_date date, is_payback boolean, note text
)
language plpgsql security definer set search_path='' as $$
begin
 if not public.matsu_code_ok(p_code) then raise exception '접근 코드가 올바르지 않습니다'; end if;
 return query
 select e.id,e.place,e.amount_yen,e.amount_krw,e.original_amount,e.currency,e.krw_per_jpy,e.rate_date,
 e.category,e.created_by,e.created_at,e.expense_date,e.is_payback,e.note
 from public.matsu_expenses e order by e.expense_date desc,e.created_at desc limit 1000;
end $$;

create or replace function public.matsu_expense_add_details(
 p_code text, p_place text, p_amount integer, p_currency text,
 p_category text, p_actor text, p_date date,
 p_rate numeric, p_rate_date date, p_is_payback boolean, p_note text
)
returns void language plpgsql security definer set search_path='' as $$
declare v_yen integer; v_krw integer;
begin
 if not public.matsu_code_ok(p_code) then raise exception '접근 코드가 올바르지 않습니다'; end if;
 if p_date is null or p_date < date '2020-01-01' or p_date > date '2100-12-31'
 then raise exception '결제 날짜가 올바르지 않습니다'; end if;
 if p_currency not in ('JPY','KRW') or p_currency is null
 then raise exception '통화 선택이 올바르지 않습니다'; end if;
 if p_amount is null or p_amount < 1 or p_amount > 10000000
 then raise exception '금액은 1~10,000,000 이내여야 합니다'; end if;
 if p_rate is null or p_rate < 0.1 or p_rate > 100
 then raise exception '적용 환율을 확인해 주세요'; end if;
 if p_rate_date is null or p_rate_date > p_date or p_rate_date < (p_date - 10)
 then raise exception '적용 환율 날짜를 확인해 주세요'; end if;
 if char_length(trim(coalesce(p_place,''))) not between 1 and 80
 then raise exception '사용처를 입력해 주세요'; end if;
 if p_category not in ('식비','교통','숙소','관광','쇼핑','기타') then raise exception '분류가 올바르지 않습니다'; end if;
 if char_length(trim(coalesce(p_actor,''))) not between 1 and 20 then raise exception '작성자를 선택해 주세요'; end if;

 if char_length(trim(coalesce(p_note,''))) > 200 then raise exception '비고는 200자까지 입력할 수 있습니다'; end if;

 if p_currency='JPY' then
   v_yen := p_amount;
   v_krw := round(p_amount * p_rate)::integer;
 else
   v_krw := p_amount;
   v_yen := round(p_amount / p_rate)::integer;
 end if;
 if v_yen < 1 or v_yen > 10000000 or v_krw < 1 then
   raise exception '변환 금액 범위를 확인해 주세요';
 end if;
 insert into public.matsu_expenses
 (place,amount_yen,amount_krw,original_amount,currency,krw_per_jpy,rate_date,category,created_by,expense_date,is_payback,note)
 values(trim(p_place),v_yen,v_krw,p_amount,p_currency,p_rate,p_rate_date,p_category,trim(p_actor),p_date,coalesce(p_is_payback,false),nullif(trim(p_note),''));
end $$;

revoke all on function public.matsu_expense_list_details(text),
 public.matsu_expense_add_details(text,text,integer,text,text,text,date,numeric,date,boolean,text) from public;
grant execute on function public.matsu_expense_list_details(text),
 public.matsu_expense_add_details(text,text,integer,text,text,text,date,numeric,date,boolean,text) to anon,authenticated;

notify pgrst, 'reload schema';
commit;
