-- =====================================================================
-- Midyatziv Panel 0.9 - firma bilgileri (fatura ve ekstre PDF'inin başlığı)
-- Önce bu dosya, sonra 03_okuma.sql çalıştırılır (ikisi tek işlemde). Veri silmez, tablo değiştirmez.
-- Bilgiler ayar tablosunda "firma" anahtarıyla saklanır; yalnızca yönetici değiştirir.
-- =====================================================================

create or replace function firma_oku() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when yetkili_mi() then coalesce((select deger from ayar where anahtar = 'firma'), '{}'::jsonb) end
$$;

create or replace function firma_kaydet(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  if not yonetici_mi() then raise exception 'Firma bilgilerini yalnızca yönetici değiştirir'; end if;
  select coalesce(jsonb_object_agg(k, to_jsonb(left(trim(v2 #>> '{}'), 200))), '{}') into v
    from jsonb_each(coalesce(p, '{}')) e(k, v2)
   where k in ('unvan', 'adres', 'telefon', 'eposta', 'vergi_dairesi', 'vergi_no', 'not')
     and jsonb_typeof(v2) = 'string';
  insert into ayar (anahtar, deger, guncelleme) values ('firma', v, now())
  on conflict (anahtar) do update set deger = excluded.deger, guncelleme = now();
end $$;

do $$
declare f text;
begin
  foreach f in array array['firma_oku()','firma_kaydet(jsonb)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
