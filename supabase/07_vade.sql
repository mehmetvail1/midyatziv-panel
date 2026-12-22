-- =====================================================================
-- Midyatziv Panel 0.9 - vade takibi ve firma bilgileri
-- Önce bu dosya, sonra 02_islemler.sql ve 03_okuma.sql çalıştırılır (hepsi tek işlemde). Veri silmez.
--
-- - cari.vade_gun (varsayılan 30): faturanın vadesi fatura tarihi + bu gün; faturada elle de değiştirilir.
-- - fatura.vade: var olan faturalara tarih + carinin vade günü yazılır.
-- - Vadesi geçen alacak: carinin ödemeleri en eski vadeden başlayarak borçlarından düşülür (FIFO);
--   kalan kısmı vadesi geçmiş olan borçlar "vadesi geçen" sayılır. Faturası olmayan borçlar (Logo
--   devir bakiyesi, borç dekontu) için vade, kayıt tarihi + carinin vade günüdür.
-- - Firma bilgileri (fatura ve ekstre PDF'inin başlığı) ayar tablosunda saklanır; yönetici değiştirir.
-- =====================================================================

-- boş bırakılabilir: eski sürümle alınmış yedekler geri yüklenince boş gelir ve 30 sayılır
alter table cari add column if not exists vade_gun int default 30;
alter table fatura add column if not exists vade date;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'cari_vade_gun_kontrol') then
    alter table cari add constraint cari_vade_gun_kontrol check (vade_gun between 0 and 3650);
  end if;
end $$;

-- Vadesi boş faturalara tarih + carinin vade günü yazılır (yalnızca boş olanlar).
update fatura f set vade = f.tarih + coalesce(c.vade_gun, 30) from cari c where c.id = f.cari_id and f.vade is null;

-- Carinin açık (ödenmemiş) borç kalemleri, en eski vadeden başlayarak.
create or replace function _cari_acik_kalemler(p_cari bigint)
returns table (hareket_id bigint, tarih date, vade date, no text, tur text, fatura_id bigint, tutar numeric, acik numeric)
language sql stable set search_path = public as $$
  with b as (
    select h.id, h.tarih, coalesce(f.vade, h.tarih + coalesce(c.vade_gun, 30)) as vade, h.no, h.tur, h.fatura_id, h.borc
      from cari_hareket h join cari c on c.id = h.cari_id left join fatura f on f.id = h.fatura_id
     where h.cari_id = p_cari and h.borc > 0
  ), k as (
    select *, sum(borc) over (order by vade, tarih, id) as kum from b
  ), o as (
    select coalesce(sum(alacak), 0) as odenen from cari_hareket where cari_id = p_cari
  )
  select k.id, k.tarih, k.vade, k.no, k.tur, k.fatura_id, k.borc,
         greatest(0, least(k.borc, k.kum - o.odenen))
    from k, o
   where k.kum - o.odenen > 0
   order by k.vade, k.tarih, k.id
$$;

-- Bir carinin vade durumu: vadesi geçen, 7 gün içinde dolacak ve açık kalemler.
create or replace function api_cari_vade(p_id bigint) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object(
    'vade_gun', (select coalesce(vade_gun, 30) from cari where id = p_id),
    'gecikmis', coalesce(sum(acik) filter (where vade < current_date), 0),
    'yaklasan', coalesce(sum(acik) filter (where vade between current_date and current_date + 7), 0),
    'acik', coalesce(sum(acik), 0),
    'kalemler', coalesce(jsonb_agg(jsonb_build_object(
        'hareket_id', hareket_id, 'tarih', tarih, 'vade', vade, 'no', no, 'tur', tur, 'fatura_id', fatura_id,
        'tutar', tutar, 'acik', acik, 'gecikme_gun', greatest(0, current_date - vade)) order by vade, tarih), '[]'))
  from _cari_acik_kalemler(p_id)
$$;

-- Vadesi geçen alacağı olan cariler, en çok gecikenden başlayarak.
create or replace function api_vade_ozet() returns jsonb
language sql stable set search_path = public as $$
  with x as (
    select c.id, c.kod, c.ad, c.tel1,
           coalesce(sum(a.acik) filter (where a.vade < current_date), 0) as gecikmis,
           coalesce(sum(a.acik) filter (where a.vade between current_date and current_date + 7), 0) as yaklasan,
           min(a.vade) filter (where a.vade < current_date) as en_eski
      from cari c cross join lateral _cari_acik_kalemler(c.id) a
     group by c.id
  )
  select jsonb_build_object(
    'toplam_gecikmis', coalesce(sum(gecikmis), 0),
    'toplam_yaklasan', coalesce(sum(yaklasan), 0),
    'kayitlar', coalesce(jsonb_agg(jsonb_build_object('ref', id, 'kod', kod, 'ad', ad, 'tel1', tel1,
        'gecikmis', gecikmis, 'yaklasan', yaklasan, 'en_eski_vade', en_eski,
        'gecikme_gun', current_date - en_eski) order by gecikmis desc, ad) filter (where gecikmis > 0), '[]'))
  from x
$$;

-- --------------------------------------------------------- firma bilgileri --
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
  foreach f in array array['_cari_acik_kalemler(bigint)','api_cari_vade(bigint)','api_vade_ozet()',
                           'firma_oku()','firma_kaydet(jsonb)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
