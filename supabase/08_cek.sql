-- =====================================================================
-- Midyatziv Panel - çek giriş ve çıkışı (0.10.0)
-- 01-07'den sonra çalıştırılır; tekrar çalıştırmak zararsızdır. Mevcut kayıtları değiştirmez:
-- iki yeni tablo açar, kasa ve cari hareketlerine boş bir "hangi çek işleminden geldi" sütunu ekler.
--
-- Müşteri çeki (tur 1): giriş -> portföy; portföyden tedarikçiye ciro, kasaya tahsil, karşılıksız
--   ya da müşteriye iade. Ciro edilen çek tedarikçiden geri gelirse tekrar portföye döner.
-- Kendi çekimiz (tur 2): tedarikçiye verilir -> ödenecek; vadesinde kasadan ödenir ya da geri alınır.
-- Cari etkisi: giriş müşteriyi alacaklandırır, ciro ve kendi çekimiz tedarikçiyi borçlandırır;
--   karşılıksız / iade / geri gelme bu kayıtların tersini yazar.
-- =====================================================================

create table if not exists cek (
  id               bigserial primary key,
  no               text not null unique,           -- portföy numarası (CK00000001)
  tur              smallint not null check (tur in (1, 2)),  -- 1 müşteri çeki, 2 kendi çekimiz
  cek_no           text,                           -- çekin üzerindeki seri numarası
  banka            text,
  kesideci         text,                           -- çeki yazan (müşteri çekinde)
  vade             date not null,
  tutar            numeric(18,2) not null check (tutar > 0),
  cari_id          bigint not null references cari,  -- müşteri çekinde alındığı, kendi çekimizde verildiği cari
  ciro_cari_id     bigint references cari,           -- müşteri çeki ciro edildiyse kime
  durum            text not null check (durum in ('portfoy', 'ciro', 'tahsil', 'karsiliksiz', 'iade',
                                                   'odenecek', 'odendi')),
  aciklama         text,
  olusturma        timestamptz not null default now(),
  guncelleme       timestamptz not null default now()
);
create index if not exists cek_vade on cek (vade);
create index if not exists cek_cari on cek (cari_id);

create table if not exists cek_hareket (
  id               bigserial primary key,
  cek_id           bigint not null references cek on delete cascade,
  tarih            date not null,
  islem            text not null check (islem in ('giris', 'cikis', 'ciro', 'tahsil', 'odendi', 'karsiliksiz',
                                                    'iade', 'geri_geldi')),
  cari_id          bigint references cari,
  kasa_id          bigint references kasa,
  onceki_durum     text,                           -- son işlem geri alınınca çek bu duruma döner
  onceki_ciro      bigint,
  aciklama         text,
  olusturma        timestamptz not null default now()
);
create index if not exists cek_hareket_cek on cek_hareket (cek_id, id);

alter table kasa_hareket add column if not exists cek_hareket_id bigint references cek_hareket on delete cascade;
alter table cari_hareket add column if not exists cek_hareket_id bigint references cek_hareket on delete cascade;

do $$
declare t text;
begin
  foreach t in array array['cek', 'cek_hareket'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists giris_yapan on %I', t);
    execute format('create policy giris_yapan on %I for all to authenticated using ((select yetkili_mi())) with check ((select yetkili_mi()))', t);
    execute format('revoke all on %I from anon', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
  end loop;
end $$;
grant usage, select on all sequences in schema public to authenticated;

-- Çekten gelen kasa satırı kasa ekranından değiştirilemez ya da silinemez (çek kaydıyla bağı bozulur).
create or replace function _cek_kasa_koru() returns trigger
language plpgsql as $$
begin
  if old.cek_hareket_id is not null
     and coalesce(current_setting('midyatziv.cek', true), '') <> '1'
     and coalesce(current_setting('midyatziv.gunluk_kapali', true), '') <> '1' then  -- yedek geri yükleme
    raise exception 'Bu kasa işlemi bir çekten geliyor; Çekler ekranından değiştirilir';
  end if;
  return old;
end $$;
drop trigger if exists cek_koru on kasa_hareket;
create trigger cek_koru before delete on kasa_hareket for each row execute function _cek_kasa_koru();

-- ----------------------------------------------------------------- yardımcılar --
create or replace function _cek_hareket_yaz(p_cek bigint, p_tarih date, p_islem text, p_cari bigint, p_kasa bigint,
    p_onceki text, p_onceki_ciro bigint, p_aciklama text,
    p_cari_borc numeric, p_cari_alacak numeric, p_kasa_giris numeric, p_kasa_cikis numeric)
returns bigint language plpgsql as $$
declare
  v_h bigint; c cek%rowtype;
  v_tur text := 'cek_' || p_islem;
begin
  select * into c from cek where id = p_cek;
  insert into cek_hareket (cek_id, tarih, islem, cari_id, kasa_id, onceki_durum, onceki_ciro, aciklama)
  values (p_cek, p_tarih, p_islem, p_cari, p_kasa, p_onceki, p_onceki_ciro, p_aciklama)
  returning id into v_h;
  if p_cari is not null and (p_cari_borc > 0 or p_cari_alacak > 0) then
    insert into cari_hareket (tarih, cari_id, tur, borc, alacak, no, aciklama, cek_hareket_id)
    values (p_tarih, p_cari, v_tur, p_cari_borc, p_cari_alacak, c.no,
            coalesce(p_aciklama, concat_ws(' ', 'Çek', c.cek_no, c.banka, 'vade ' || to_char(c.vade, 'DD.MM.YYYY'))), v_h);
  end if;
  if p_kasa is not null and (p_kasa_giris > 0 or p_kasa_cikis > 0) then
    insert into kasa_hareket (no, tarih, kasa_id, tur, giris, cikis, cari_id, aciklama, cek_hareket_id)
    values (c.no, p_tarih, p_kasa, v_tur, p_kasa_giris, p_kasa_cikis, c.cari_id,
            coalesce(p_aciklama, concat_ws(' ', 'Çek', c.cek_no, c.banka)), v_h);
  end if;
  return v_h;
end $$;

create or replace function _cek_temel(p jsonb, out v_tarih date, out v_cari bigint, out v_acik text)
language plpgsql as $$
begin
  v_tarih := coalesce(nullif(p->>'tarih', '')::date, current_date);
  v_cari := nullif(p->>'cari_id', '')::bigint;
  v_acik := nullif(trim(p->>'aciklama'), '');
end $$;

-- ---------------------------------------------------------------- yeni çek --
-- Müşteri çeki girişi: p {tarih, cari_id, cek_no, banka, kesideci, vade, tutar, aciklama}
-- Kendi çekimiz çıkışı: aynı alanlar, tur = 2 (cari = çekin verildiği tedarikçi)
create or replace function cek_ekle(p jsonb) returns bigint
language plpgsql as $$
declare
  v_tur   smallint := coalesce(nullif(p->>'tur', '')::smallint, 1);
  v_vade  date     := nullif(p->>'vade', '')::date;
  v_tutar numeric  := round(nullif(p->>'tutar', '')::numeric, 2);
  t record; v_id bigint;
begin
  t := _cek_temel(p);
  if v_tur not in (1, 2) then raise exception 'Çek türü geçersiz'; end if;
  if t.v_cari is null or not exists (select 1 from cari where id = t.v_cari) then raise exception 'Cari hesap seçilmedi'; end if;
  if v_vade is null then raise exception 'Vade tarihi zorunlu'; end if;
  if v_tutar is null or v_tutar <= 0 then raise exception 'Tutar sıfırdan büyük olmalı'; end if;

  insert into cek (no, tur, cek_no, banka, kesideci, vade, tutar, cari_id, durum, aciklama)
  values (yeni_no('CK'), v_tur, nullif(trim(p->>'cek_no'), ''), nullif(trim(p->>'banka'), ''),
          nullif(trim(p->>'kesideci'), ''), v_vade, v_tutar, t.v_cari,
          case when v_tur = 1 then 'portfoy' else 'odenecek' end, t.v_acik)
  returning id into v_id;

  if v_tur = 1 then  -- müşteri borcundan düşer
    perform _cek_hareket_yaz(v_id, t.v_tarih, 'giris', t.v_cari, null, null, null, t.v_acik, 0, v_tutar, 0, 0);
  else               -- tedarikçiye borcumuzdan düşer
    perform _cek_hareket_yaz(v_id, t.v_tarih, 'cikis', t.v_cari, null, null, null, t.v_acik, v_tutar, 0, 0, 0);
  end if;
  return v_id;
end $$;

-- ------------------------------------------------------------ çek işlemleri --
-- p {cek_id, islem, tarih, cari_id (ciro), kasa_id (tahsil, odendi), aciklama}
--   ciro        : portföydeki müşteri çeki tedarikçiye verilir (tedarikçi borçlanır)
--   tahsil      : portföydeki müşteri çeki kasaya tahsil edilir
--   karsiliksiz : portföydeki müşteri çeki karşılıksız çıktı (müşteri tekrar borçlanır)
--   iade        : portföydeki çek müşteriye geri verildi (müşteri borçlanır) ya da
--                 kendi çekimiz tedarikçiden geri alındı (tedarikçi alacaklanır)
--   geri_geldi  : ciro edilen çek tedarikçiden geri geldi (tedarikçi alacaklanır, çek portföye döner)
--   odendi      : kendi çekimizin vadesinde parası kasadan ödendi
create or replace function cek_islem(p jsonb) returns bigint
language plpgsql as $$
declare
  v_id    bigint := nullif(p->>'cek_id', '')::bigint;
  v_islem text   := p->>'islem';
  v_kasa  bigint := nullif(p->>'kasa_id', '')::bigint;
  c cek%rowtype; t record; v_yeni text;
begin
  t := _cek_temel(p);
  select * into c from cek where id = v_id for update;
  if not found then raise exception 'Çek bulunamadı'; end if;
  if v_islem in ('tahsil', 'odendi') and (v_kasa is null or not exists (select 1 from kasa where id = v_kasa)) then
    raise exception 'Kasa seçilmedi';
  end if;

  if v_islem = 'ciro' and c.tur = 1 and c.durum = 'portfoy' then
    if t.v_cari is null or not exists (select 1 from cari where id = t.v_cari) then raise exception 'Cari hesap seçilmedi'; end if;
    if t.v_cari = c.cari_id then raise exception 'Çek, alındığı cariye ciro edilemez; iade seçin'; end if;
    perform _cek_hareket_yaz(c.id, t.v_tarih, 'ciro', t.v_cari, null, c.durum, c.ciro_cari_id, t.v_acik, c.tutar, 0, 0, 0);
    update cek set durum = 'ciro', ciro_cari_id = t.v_cari, guncelleme = now() where id = c.id;
  elsif v_islem = 'tahsil' and c.tur = 1 and c.durum = 'portfoy' then
    perform _cek_hareket_yaz(c.id, t.v_tarih, 'tahsil', null, v_kasa, c.durum, c.ciro_cari_id, t.v_acik, 0, 0, c.tutar, 0);
    update cek set durum = 'tahsil', guncelleme = now() where id = c.id;
  elsif v_islem in ('karsiliksiz', 'iade') and c.tur = 1 and c.durum = 'portfoy' then
    perform _cek_hareket_yaz(c.id, t.v_tarih, v_islem, c.cari_id, null, c.durum, c.ciro_cari_id, t.v_acik, c.tutar, 0, 0, 0);
    update cek set durum = v_islem, guncelleme = now() where id = c.id;
  elsif v_islem = 'geri_geldi' and c.tur = 1 and c.durum = 'ciro' then
    perform _cek_hareket_yaz(c.id, t.v_tarih, 'geri_geldi', c.ciro_cari_id, null, c.durum, c.ciro_cari_id, t.v_acik, 0, c.tutar, 0, 0);
    update cek set durum = 'portfoy', ciro_cari_id = null, guncelleme = now() where id = c.id;
  elsif v_islem = 'odendi' and c.tur = 2 and c.durum = 'odenecek' then
    perform _cek_hareket_yaz(c.id, t.v_tarih, 'odendi', null, v_kasa, c.durum, c.ciro_cari_id, t.v_acik, 0, 0, 0, c.tutar);
    update cek set durum = 'odendi', guncelleme = now() where id = c.id;
  elsif v_islem = 'iade' and c.tur = 2 and c.durum = 'odenecek' then
    perform _cek_hareket_yaz(c.id, t.v_tarih, 'iade', c.cari_id, null, c.durum, c.ciro_cari_id, t.v_acik, 0, c.tutar, 0, 0);
    update cek set durum = 'iade', guncelleme = now() where id = c.id;
  else
    raise exception 'Bu çek için bu işlem yapılamaz (çekin durumu: %)', _cek_durum_ad(c.durum);
  end if;
  return c.id;
end $$;

-- Son işlemi geri alır; ilk işlem (giriş / kendi çekimizin verilmesi) geri alınırsa çek silinir.
-- Kasa işlemi silme izni gerekir (kasa ve cari kayıtları da silinir).
create or replace function cek_geri_al(p_id bigint) returns void
language plpgsql as $$
declare h cek_hareket%rowtype;
begin
  if not izin_var('kasa_sil') then raise exception 'Çek işlemini geri alma yetkiniz yok'; end if;
  select * into h from cek_hareket where cek_id = p_id order by id desc limit 1;
  if not found then raise exception 'Çek bulunamadı'; end if;
  perform set_config('midyatziv.cek', '1', true);
  if h.onceki_durum is null then
    delete from cek where id = p_id;           -- hareketler, kasa ve cari karşılıkları zincirleme silinir
  else
    delete from cek_hareket where id = h.id;
    update cek set durum = h.onceki_durum, ciro_cari_id = h.onceki_ciro, guncelleme = now() where id = p_id;
  end if;
  perform set_config('midyatziv.cek', '', true);
end $$;

-- ------------------------------------------------------------------- okuma --
create or replace function _cek_durum_ad(d text) returns text language sql immutable as $$
  select case d when 'portfoy' then 'Portföyde' when 'ciro' then 'Ciro edildi' when 'tahsil' then 'Tahsil edildi'
    when 'karsiliksiz' then 'Karşılıksız' when 'iade' then 'İade edildi' when 'odenecek' then 'Ödenecek'
    when 'odendi' then 'Ödendi' else d end
$$;

create or replace function _cek_islem_ad(i text) returns text language sql immutable as $$
  select case i when 'giris' then 'Çek girişi' when 'cikis' then 'Kendi çekimiz verildi' when 'ciro' then 'Ciro edildi'
    when 'tahsil' then 'Tahsil edildi' when 'odendi' then 'Ödendi' when 'karsiliksiz' then 'Karşılıksız'
    when 'iade' then 'İade' when 'geri_geldi' then 'Cirodan geri geldi' else i end
$$;

create or replace function _cek_json(c cek) returns jsonb language sql stable as $$
  select jsonb_build_object('ref', c.id, 'no', c.no, 'tur', c.tur,
    'tur_ad', case c.tur when 1 then 'Müşteri çeki' else 'Kendi çekimiz' end,
    'cek_no', c.cek_no, 'banka', c.banka, 'kesideci', c.kesideci, 'vade', c.vade, 'tutar', c.tutar,
    'durum', c.durum, 'durum_ad', _cek_durum_ad(c.durum), 'aciklama', c.aciklama,
    'cari_ref', c.cari_id, 'cari', (select ad from cari where id = c.cari_id),
    'ciro_cari_ref', c.ciro_cari_id, 'ciro_cari', (select ad from cari where id = c.ciro_cari_id))
$$;

-- p_grup: portfoy (elimizdeki müşteri çekleri), verilen (ciro edilen + ödenecek kendi çeklerimiz),
--         kapanan (tahsil, ödendi, karşılıksız, iade), bos = hepsi
create or replace function api_cek_liste(p_grup text default '', p_ara text default '')
returns jsonb language sql stable as $$
  with x as (
    select c.* from cek c
     where (coalesce(p_grup, '') = ''
            or (p_grup = 'portfoy' and c.durum = 'portfoy')
            or (p_grup = 'verilen' and c.durum in ('ciro', 'odenecek'))
            or (p_grup = 'kapanan' and c.durum in ('tahsil', 'odendi', 'karsiliksiz', 'iade')))
       and (coalesce(p_ara, '') = '' or c.no ilike '%' || p_ara || '%' or c.cek_no ilike '%' || p_ara || '%'
            or c.banka ilike '%' || p_ara || '%' or c.kesideci ilike '%' || p_ara || '%'
            or exists (select 1 from cari k where k.id in (c.cari_id, c.ciro_cari_id) and k.ad ilike '%' || p_ara || '%'))
  )
  select jsonb_build_object(
    -- açık çekler vadesi en yakın olandan, kapananlar en yeniden
    'kayitlar', coalesce((select jsonb_agg(_cek_json(k) order by y.sira) from (
        select x.id, row_number() over (order by case when p_grup = 'kapanan' then null else x.vade end,
                                        x.vade desc, x.id desc) as sira
          from x) y join cek k on k.id = y.id where y.sira <= 300), '[]'),
    'toplam', (select jsonb_build_object('adet', count(*), 'tutar', coalesce(sum(tutar), 0)) from x),
    'ozet', (select jsonb_build_object(
        'portfoy', coalesce(sum(tutar) filter (where durum = 'portfoy'), 0),
        'ciro', coalesce(sum(tutar) filter (where durum = 'ciro'), 0),
        'odenecek', coalesce(sum(tutar) filter (where durum = 'odenecek'), 0)) from cek))
$$;

create or replace function api_cek_detay(p_id bigint) returns jsonb language sql stable as $$
  select _cek_json(c) || jsonb_build_object(
    'hareketler', coalesce((select jsonb_agg(jsonb_build_object('id', h.id, 'tarih', h.tarih, 'islem', h.islem,
        'islem_ad', _cek_islem_ad(h.islem), 'cari', k.ad, 'kasa', s.ad, 'aciklama', h.aciklama) order by h.id)
        from cek_hareket h left join cari k on k.id = h.cari_id left join kasa s on s.id = h.kasa_id
        where h.cek_id = c.id), '[]'))
  from cek c where c.id = p_id
$$;

do $$
declare f text;
begin
  foreach f in array array['_cek_kasa_koru()',
    '_cek_hareket_yaz(bigint,date,text,bigint,bigint,text,bigint,text,numeric,numeric,numeric,numeric)',
    '_cek_temel(jsonb)', 'cek_ekle(jsonb)', 'cek_islem(jsonb)', 'cek_geri_al(bigint)', '_cek_durum_ad(text)',
    '_cek_islem_ad(text)', '_cek_json(cek)', 'api_cek_liste(text,text)', 'api_cek_detay(bigint)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
