begin;

create or replace function public.matsu_expense_edit(
 p_code text, p_id uuid, p_actor text, p_place text, p_category text, p_note text
)
returns void language plpgsql security definer set search_path='' as $$
begin
 if public.matsu_code_ok(p_code) is distinct from true then raise exception '접근 코드가 올바르지 않습니다'; end if;
 if char_length(trim(coalesce(p_place,''))) not between 1 and 80 then raise exception '사용처를 입력해 주세요'; end if;
 if char_length(trim(coalesce(p_note,''))) > 200 then raise exception '비고는 200자까지 입력할 수 있습니다'; end if;
 if p_category is null then raise exception '분류를 선택해 주세요'; end if;

 update public.matsu_expenses
 set place=trim(p_place), category=p_category, note=nullif(trim(p_note),'')
 where id=p_id and created_by=p_actor;
 if not found then raise exception '본인이 입력한 내역만 수정할 수 있습니다'; end if;
end $$;

create or replace function public.matsu_expense_reclassify(
 p_code text, p_ids uuid[], p_actor text, p_category text
)
returns void language plpgsql security definer set search_path='' as $$
declare changed integer;
begin
 if public.matsu_code_ok(p_code) is distinct from true then raise exception '접근 코드가 올바르지 않습니다'; end if;
 if coalesce(cardinality(p_ids),0) not between 1 and 1000 then raise exception '옮길 내역을 선택해 주세요'; end if;
 if p_category is null then raise exception '분류를 선택해 주세요'; end if;

 update public.matsu_expenses set category=p_category
 where id=any(p_ids) and created_by=p_actor;
 get diagnostics changed = row_count;
 if changed <> cardinality(p_ids) then raise exception '선택한 내역 중 수정할 수 없는 항목이 있습니다'; end if;
end $$;

revoke all on function public.matsu_expense_edit(text,uuid,text,text,text,text),
 public.matsu_expense_reclassify(text,uuid[],text,text) from public;
grant execute on function public.matsu_expense_edit(text,uuid,text,text,text,text),
 public.matsu_expense_reclassify(text,uuid[],text,text) to anon,authenticated;
notify pgrst, 'reload schema';
commit;
