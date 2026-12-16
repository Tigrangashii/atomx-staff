-- J2 invoice layout fields with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_project uuid; v_d jsonb; v_i jsonb; v_msg text; v_state text; v_row public.invoices;
  results jsonb := '[]'::jsonb; v_data jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  v_data := jsonb_build_object('project_id', v_project, 'client_name','[TEST] Diamond Tennis Academy L.L.C.','language','sq','currency','EUR',
    'issue_date','2026-12-04','due_date','2026-12-31','supply_date','2026-12-01','vat_percent',18,'discount',0,
    'payment_method','Transfer bankar','summary','1,100 orë × 40.00 € / orë = 44,000.00 €',
    'client_business_id','811111111','client_phone','+383 44 111 111','client_contact','Emri Mbiemri',
    'lines', jsonb_build_array(
      jsonb_build_object('description','Analizë, arkitekturë dhe dizajn UX/UI','unit','orë','quantity',100,'unit_price',40),
      jsonb_build_object('description','Uebfaqe responsive, SEO dhe dokumente ligjore','unit','orë','quantity',140,'unit_price',40),
      jsonb_build_object('description','Kredi OpenRouter','unit','kredit','quantity',1,'unit_price',50)));
  begin
    set local role service_role;
    results := results || jsonb_build_object('check','sample from the design: subtotal 9650, VAT 1737, total 11387','pass',
      public.invoice_totals(v_data->'lines', 18) = '{"subtotal":9650.00,"discount":0,"net":9650.00,"vat":1737.00,"total":11387.00}'::jsonb,
      'detail', public.invoice_totals(v_data->'lines', 18)::text);
    results := results || jsonb_build_object('check','discount comes off before VAT','pass',
      (public.invoice_totals(v_data->'lines', 18, 650)->>'total')::numeric = 10620.00
      and (public.invoice_totals(v_data->'lines', 18, 650)->>'vat')::numeric = 1620.00,'detail',public.invoice_totals(v_data->'lines', 18, 650)::text);
    begin perform public.invoice_totals(v_data->'lines', 18, 99999); v_msg:='ALLOWED'; exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','discount cannot exceed the lines','pass',v_msg='22023','detail',v_msg);
    begin perform public.invoice_save_draft(v_owner, null, 0, v_data || '{"discount":99999}'); v_msg:='ALLOWED'; exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','draft with too big a discount is refused','pass',v_msg='22023','detail',v_msg);
    v_d := public.invoice_save_draft(v_owner, null, 0, v_data || '{"discount":650}');
    select * into v_row from public.invoices where id=(v_d->>'id')::uuid;
    results := results || jsonb_build_object('check','new fields are stored','pass',
      v_row.supply_date='2026-12-01' and v_row.discount_amount=650 and v_row.payment_method='Transfer bankar'
      and v_row.client_business_id='811111111' and v_row.client_phone is not null and v_row.client_contact='Emri Mbiemri'
      and v_row.lines->0->>'unit'='orë' and v_row.summary like '1,100%','detail',null);
    perform public.invoice_save_issuer(v_owner, '{"legal_name":"[TEST] AtomX","address":"Rruga 1","iban":"XK05000000000000"}');
    v_i := public.invoice_issue(v_owner, (v_d->>'id')::uuid, 0);
    results := results || jsonb_build_object('check','issued totals include the discount','pass',
      (v_i->>'net_amount')::numeric=9000 and (v_i->>'vat_amount')::numeric=1620 and (v_i->>'total_amount')::numeric=10620,'detail',v_i->>'total_amount');
    results := results || jsonb_build_object('check','ledger entry equals the total after discount','pass',
      exists(select 1 from public.finance_entries where id=(v_i->>'entry_id')::uuid and amount=10620),'detail',null);
    v_d := public.invoice_save_draft(v_owner, null, 0, v_data - 'discount' - 'supply_date' - 'payment_method');
    results := results || jsonb_build_object('check','optional fields can be left out','pass',
      (v_d->>'discount_amount')::numeric=0 and v_d->>'supply_date' is null,'detail',null);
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
