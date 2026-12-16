-- J1 invoices with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_d jsonb; v_i jsonb; v_id uuid; v_msg text; v_state text; v_n int;
  v_i2 jsonb; results jsonb := '[]'::jsonb; v_data jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  v_data := jsonb_build_object('project_id', v_project, 'client_name','[TEST] Klienti AG','language','de','currency','CHF',
    'issue_date','2026-12-15','due_date','2027-01-14','vat_percent',8.1,
    'lines', jsonb_build_array(jsonb_build_object('description','Zhvillim','quantity',3,'unit_price',100.10),
                                jsonb_build_object('description','Hosting','quantity',1.5,'unit_price',33.33)));
  begin
    set local role service_role;
    begin perform public.invoice_save_draft(v_manager, null, 0, v_data); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot create invoices','pass',v_msg='42501','detail',v_msg);
    begin perform public.invoice_save_draft(v_owner, null, 0, v_data || '{"lines":[]}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','needs at least one line','pass',v_msg='22023','detail',v_msg);
    begin perform public.invoice_save_draft(v_owner, null, 0, v_data || '{"due_date":"2026-12-01"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','due date not before issue date','pass',v_msg='22023','detail',v_msg);
    begin perform public.invoice_save_draft(v_owner, null, 0, v_data || jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('description','x y','quantity',1,'unit_price',1.005)))); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','price with 3 decimals rejected','pass',v_msg='22023','detail',v_msg);
    v_d := public.invoice_save_draft(v_owner, null, 0, v_data); v_id := (v_d->>'id')::uuid;
    results := results || jsonb_build_object('check','draft has no number','pass',v_d->>'number' is null and v_d->>'status'='draft','detail',null);
    results := results || jsonb_build_object('check','totals: net 350.30, VAT 28.37, total 378.67','pass',
      (public.invoice_totals(v_d->'lines', 8.1) - 'subtotal' - 'discount') = '{"net":350.30,"vat":28.37,"total":378.67}'::jsonb,'detail',public.invoice_totals(v_d->'lines', 8.1)::text);

    update public.invoice_settings set legal_name=null, address=null, iban=null where id=1;
    begin perform public.invoice_issue(v_owner, v_id, 0); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot issue without company details','pass',v_msg='22023','detail',v_msg);
    perform public.invoice_save_issuer(v_owner, '{"legal_name":"[TEST] AtomX","address":"Rruga 1, Prishtinë","iban":"XK05000000000000","number_prefix":"ax"}');
    begin perform public.invoice_issue(v_owner, v_id, 5); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);
    v_i := public.invoice_issue(v_owner, v_id, 0);
    results := results || jsonb_build_object('check','issued gets AX-year-001 style number','pass',v_i->>'number' ~ '^AX-2026-\d{3}$','detail',v_i->>'number');
    results := results || jsonb_build_object('check','ledger entry is created as invoiced revenue with the same total','pass',
      exists(select 1 from public.finance_entries e where e.id=(v_i->>'entry_id')::uuid and e.kind='revenue' and e.stage='invoiced'
        and e.amount=378.67 and e.currency='CHF' and e.invoice_number=v_i->>'number' and e.project_id=v_project),'detail',null);
    results := results || jsonb_build_object('check','issuer details are kept on the invoice','pass',v_i->'issuer'->>'legal_name'='[TEST] AtomX','detail',null);
    begin perform public.invoice_save_draft(v_owner, v_id, 1, v_data); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','issued invoice is locked','pass',v_msg='22023','detail',v_msg);
    begin perform public.invoice_issue(v_owner, v_id, 1); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot issue twice','pass',v_msg='22023','detail',v_msg);
    v_i2 := public.invoice_issue(v_owner, (public.invoice_save_draft(v_owner, null, 0, v_data)->>'id')::uuid, 0);
    results := results || jsonb_build_object('check','next invoice gets the next number','pass',
      (right(v_i2->>'number',3))::int = (right(v_i->>'number',3))::int + 1,'detail',v_i2->>'number');
    begin perform public.invoice_delete_draft(v_owner, v_id); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','issued invoice cannot be deleted','pass',v_msg='22023','detail',v_msg);

    perform public.finance_add_payment(v_owner, (v_i->>'entry_id')::uuid, 0, 100, current_date, null);
    begin perform public.invoice_cancel(v_owner, v_id, 'gabim'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','invoice with payments cannot be cancelled','pass',v_msg='22023','detail',v_msg);
    begin perform public.invoice_cancel(v_owner, (v_i2->>'id')::uuid, ''); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cancelling needs a reason','pass',v_msg='22023','detail',v_msg);
    perform public.invoice_cancel(v_owner, (v_i2->>'id')::uuid, 'u lëshua gabim');
    results := results || jsonb_build_object('check','cancel voids the ledger entry but keeps the number','pass',
      (select status='cancelled' and number is not null from public.invoices where id=(v_i2->>'id')::uuid)
      and (select stage='void' from public.finance_entries where id=(v_i2->>'entry_id')::uuid),'detail',null);
    v_d := public.invoice_save_draft(v_owner, null, 0, v_data);
    perform public.invoice_delete_draft(v_owner, (v_d->>'id')::uuid);
    results := results || jsonb_build_object('check','a draft can be deleted','pass',not exists(select 1 from public.invoices where id=(v_d->>'id')::uuid),'detail',null);

    reset role;
    set local role authenticated;
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_n from public.invoices;
    results := results || jsonb_build_object('check','employee sees no invoices','pass',v_n=0,'detail',v_n);
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    select count(*) into v_n from public.invoice_settings;
    results := results || jsonb_build_object('check','HR does not see the company bank details','pass',v_n=0,'detail',v_n);
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    select count(*) into v_n from public.invoices;
    results := results || jsonb_build_object('check','Director sees them','pass',v_n=2,'detail',v_n);
    reset role;
    raise exception 'ROLLBACK_TEST';
  exception when others then v_state := sqlerrm;
  end;
  if v_state <> 'ROLLBACK_TEST' then
    results := results || jsonb_build_object('check','no unexpected error','pass',false,'detail',v_state);
  end if;
  perform set_config('atomx.test_results', results::text, false);
end
$test$;
select r->>'check' as "check", (r->>'pass')::boolean as pass, r->>'detail' as detail
from jsonb_array_elements(current_setting('atomx.test_results')::jsonb) r;
