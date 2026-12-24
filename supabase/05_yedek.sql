-- =====================================================================
-- Midyatziv Panel - bilgisayara yedek ve Logo kontrol raporu (0.6.8)
-- 01-04'ten sonra bir kez çalıştırılır; tekrar çalıştırmak zararsızdır. Veri silmez.
--
-- yedek_al()            : bütün verileri tek JSON olarak verir (site bunu şifreleyip indirir)
-- yedek_indirildi()     : son yerel yedeğin zamanını kaydeder
-- yedek_durum()         : son yerel yedeğin (yedek_al) ve son otomatik gece yedeğinin (yedek_gor) zamanı
-- yedek_geri_yukle(p)   : yedek_al() çıktısını geri yükler; mevcut veriler bu yedektekilerle DEĞİŞİR
-- logo_kontrol()        : Logo'dan aktarılan kart sayıları ve açılış toplamları
-- =====================================================================

-- Yedek alma ve geri yükleme yöneticinin işidir. 06_yonetim.sql kurulana kadar her yetkili kullanıcı
-- yönetici sayılır (aynı tanım 02_islemler.sql'de de var; yalnızca yoksa oluşturulur).
do $$
begin
  if to_regprocedure('public.yonetici_mi()') is null then
    execute 'create function public.yonetici_mi() returns boolean language sql stable as $f$ select yetkili_mi() $f$';
  end if;
  if to_regprocedure('public.izin_var(text)') is null then
    execute 'create function public.izin_var(p text) returns boolean language sql stable as $f$ select yetkili_mi() $f$';
  end if;
end $$;

create table if not exists ayar (
  anahtar     text primary key,
  deger       jsonb,
  guncelleme  timestamptz not null default now()
);
alter table ayar enable row level security;
drop policy if exists giris_yapan on ayar;
create policy giris_yapan on ayar for all to authenticated using ((select yetkili_mi())) with check ((select yetkili_mi()));
revoke all on ayar from anon;
grant select, insert, update, delete on ayar to authenticated;

-- Yedeğe giren tablolar; geri yüklemede bu sırayla yazılır, tersiyle silinir (yabancı anahtarlar).
-- Çek tabloları 08_cek.sql ile gelir; veritabanında yoksa yedek onlarsız çalışır.
create or replace function _yedek_tablolari() returns text[]
language sql stable as $$
  select array_agg(t order by i)
    from unnest(array['ambar','urun','urun_birim','fiyat','cari','kasa','fatura','fatura_satir',
                      'stok_hareket','cek','cek_hareket','kasa_hareket','cari_hareket','numara'])
         with ordinality u(t, i)
   where to_regclass('public.' || t) is not null
$$;

-- Yedekte olmayabilecek tablolar (eski sürümle alınmış yedeklerde boş sayılır)
create or replace function _yedek_sonradan_gelen() returns text[]
language sql immutable as $$
  select array['cek','cek_hareket']
$$;

create or replace function yedek_al() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  t text; v jsonb; tablolar jsonb := '{}'; sayilar jsonb := '{}';
begin
  if not izin_var('yedek_al') then raise exception 'Yedek almaya yetkiniz yok'; end if;
  foreach t in array _yedek_tablolari() loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x) order by %s), ''[]'') from %I x',
                   case t when 'ambar' then 'x.no' when 'numara' then 'x.anahtar' else 'x.id' end, t)
      into v;
    tablolar := tablolar || jsonb_build_object(t, v);
    sayilar := sayilar || jsonb_build_object(t, jsonb_array_length(v));
  end loop;
  return jsonb_build_object('bicim', 'midyatziv-yedek', 'surum', 1, 'tarih', now(),
                            'sayilar', sayilar, 'tablolar', tablolar);
end $$;

create or replace function yedek_indirildi() returns timestamptz
language plpgsql security definer set search_path = public as $$
begin
  if not izin_var('yedek_al') then raise exception 'Yetkiniz yok'; end if;
  insert into ayar (anahtar, deger, guncelleme) values ('son_yerel_yedek', to_jsonb(now()), now())
  on conflict (anahtar) do update set deger = excluded.deger, guncelleme = now();
  return now();
end $$;

-- Yerel yedeğin zamanı yedek alma iznine (yedek_al), gece yedeğinin zamanı görme iznine (yedek_gor) bağlıdır.
-- yedek_gor kullanıcıda yazılmamışsa açıktır (06_yonetim.sql izin_var); ikisi de kapalıysa sonuç boştur.
create or replace function yedek_durum() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when izin_var('yedek_al') or izin_var('yedek_gor') then
    jsonb_build_object(
      'son_yerel_yedek', case when izin_var('yedek_al') then (select deger from ayar where anahtar = 'son_yerel_yedek') end,
      -- midyatziv-yedek deposundaki "Gece yedeği" işi her başarılı yedekten sonra yazar
      'son_gece_yedek', case when izin_var('yedek_gor') then (select deger from ayar where anahtar = 'son_gece_yedek') end)
  end
$$;

-- Bütün işlem tek parça çalışır: bir tabloda hata olursa hiçbir şey değişmez.
create or replace function yedek_geri_yukle(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  t text; liste text[] := _yedek_tablolari(); i int; n int; sayilar jsonb := '{}'; v_seq text;
begin
  if not yonetici_mi() then raise exception 'Geri yüklemeye yetkiniz yok'; end if;
  perform set_config('midyatziv.gunluk_kapali', '1', true);  -- satırlar işlem günlüğüne tek tek yazılmaz
  if p->>'bicim' is distinct from 'midyatziv-yedek' or jsonb_typeof(p->'tablolar') is distinct from 'object' then
    raise exception 'Bu bir Midyatziv Panel yedeği değil';
  end if;
  if (p->>'surum')::int > 1 then
    raise exception 'Yedek sitenin daha yeni bir sürümüyle alınmış; önce siteyi güncelleyin';
  end if;
  foreach t in array liste loop
    if p->'tablolar'->t is null and t = any (_yedek_sonradan_gelen()) then
      p := jsonb_set(p, array['tablolar', t], '[]');  -- çeklerden önce alınmış yedek
    end if;
    if jsonb_typeof(p->'tablolar'->t) is distinct from 'array' then
      raise exception 'Yedekte % tablosu eksik', t;
    end if;
  end loop;

  for i in reverse array_length(liste, 1) .. 1 loop
    -- Supabase'deki pg_safeupdate WHERE'siz DELETE'e izin vermez; bütün satırlar bilerek silinir.
    execute format('delete from %I where true', liste[i]);
  end loop;

  foreach t in array liste loop
    execute format('insert into %1$I select * from jsonb_populate_recordset(null::%1$I, $1)', t)
      using p->'tablolar'->t;
    get diagnostics n = row_count;
    sayilar := sayilar || jsonb_build_object(t, n);
    v_seq := case when exists (select 1 from information_schema.columns
                               where table_schema = 'public' and table_name = t and column_name = 'id')
                  then pg_get_serial_sequence(t, 'id') end;
    if v_seq is not null then
      -- numara geriye alınmaz: yedekten sonra açılıp silinen kayıtların numarası (işlem günlüğünde geçer) tekrar kullanılmaz
      execute format('select setval(%L, greatest((select last_value from %s), coalesce((select max(id) from %I), 0)), true)',
                     v_seq, v_seq, t);
    end if;
  end loop;
  if to_regclass('public.islem_gunlugu') is not null then
    execute 'insert into islem_gunlugu (kullanici, eposta, tablo, islem, ozet) values ($1, $2, $3, $4, $5)'
      using auth.uid(), (select email from auth.users where id = auth.uid()), 'yedek', 'geri_yukle',
            'Yedek geri yüklendi (' || coalesce(p->>'tarih', '?') || ')';
  end if;
  return jsonb_build_object('sayilar', sayilar);
end $$;

-- Logo'dan gelen kartların sayısı ve "Logo devir" açılışlarının toplamı. Site bunu LogoAktarim'in
-- Logo'dan okuduğu toplamlarla karşılaştırır.
create or replace function logo_kontrol() returns jsonb
language sql stable set search_path = public as $$
  select case when izin_var('logo_aktar') then jsonb_build_object(
    'urun', (select count(*) from urun where logo_ref is not null),
    'cari', (select count(*) from cari where logo_ref is not null),
    'kasa', (select count(*) from kasa where logo_ref is not null),
    'cari_bakiye', (select coalesce(sum(borc - alacak), 0) from cari_hareket where tur = 'acilis'),
    'kasa_bakiye', (select coalesce(sum(giris - cikis), 0) from kasa_hareket where tur = 'acilis'),
    'stok_miktar', (select coalesce(sum(miktar), 0) from stok_hareket where tur = 'acilis'),
    'barkod', (select count(distinct b.barkod) from urun_birim b join urun u on u.id = b.urun_id
                where u.logo_ref is not null and coalesce(b.barkod, '') <> ''),
    'fiyat', (select count(*) from fiyat f join urun u on u.id = f.urun_id where u.logo_ref is not null)) end
$$;

do $$
declare f text;
begin
  foreach f in array array['yedek_al()','yedek_indirildi()','yedek_durum()','yedek_geri_yukle(jsonb)',
                           'logo_kontrol()','_yedek_tablolari()','_yedek_sonradan_gelen()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
