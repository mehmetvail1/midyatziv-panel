-- =====================================================================
-- Ticari Mobil - veritabanı şeması (Supabase / PostgreSQL)
-- Supabase panelinde SQL Editor'e yapıştırıp çalıştırın (01, 02, 03 sırasıyla).
-- Tekrar çalıştırılabilir: var olan tabloları silmez.
-- =====================================================================

create table if not exists ambar (
  no        int primary key,
  ad        text not null
);
insert into ambar(no, ad) values (0, 'Merkez') on conflict do nothing;

-- ---------------------------------------------------------------- ürün --
create table if not exists urun (
  id            bigserial primary key,
  kod           text not null unique,
  ad            text not null,
  grup          text,
  ozel_kod      text,
  uretici_kodu  text,
  kdv           numeric(5,2) not null default 20,
  ana_birim     text not null default 'ADET',
  min_stok      numeric(18,4) not null default 0,
  aktif         boolean not null default true,
  aciklama      text,
  logo_ref      int,
  olusturma     timestamptz not null default now(),
  guncelleme    timestamptz not null default now()
);

-- Ürünün birimleri. carpan: 1 bu birim = carpan ana birim.
-- Örn: ana birim ADET; PAKET carpan 12; KOLİ carpan 120 (10 paket x 12 adet).
-- ust_birim/ust_adet yalnızca gösterim içindir: "1 KOLİ = 10 PAKET".
create table if not exists urun_birim (
  id         bigserial primary key,
  urun_id    bigint not null references urun on delete cascade,
  birim      text not null,
  carpan     numeric(18,6) not null check (carpan > 0),
  ic_birim   text,           -- içindeki birim (KOLİ için PAKET)
  ic_adet    numeric(18,6),  -- içindeki birimden kaç tane (KOLİ için 10)
  barkod     text,
  sira       int not null default 0,
  unique (urun_id, birim)
);
create unique index if not exists urun_birim_barkod on urun_birim (barkod)
  where barkod is not null and barkod <> '';

create table if not exists fiyat (
  id         bigserial primary key,
  urun_id    bigint not null references urun on delete cascade,
  tur        text not null check (tur in ('satis', 'alis')),
  liste      text not null default 'GENEL',
  birim      text not null,
  fiyat      numeric(18,4) not null check (fiyat >= 0),
  kdv_dahil  boolean not null default false,
  unique (urun_id, tur, liste, birim)
);

-- ---------------------------------------------------------------- cari --
create table if not exists cari (
  id             bigserial primary key,
  kod            text not null unique,
  ad             text not null,
  tur            smallint not null default 3 check (tur in (1, 2, 3)), -- 1 alıcı, 2 satıcı, 3 ikisi
  tel1 text, tel2 text, eposta text,
  adres1 text, adres2 text, ilce text, sehir text,
  vergi_dairesi text, vergi_no text,
  risk_limiti    numeric(18,2),
  vade_gun       int default 30,               -- ödeme vadesi (gün, boşsa 30); faturanın vadesi tarih + bu gün
  aktif          boolean not null default true,
  aciklama       text,
  logo_ref       int,
  olusturma      timestamptz not null default now(),
  guncelleme     timestamptz not null default now()
);

create table if not exists kasa (
  id        bigserial primary key,
  kod       text not null unique,
  ad        text not null,
  aktif     boolean not null default true,
  logo_ref  int
);

-- -------------------------------------------------------------- fatura --
-- tur (Logo ile aynı kodlar): 1 satınalma, 2 perakende satış iade, 3 toptan satış iade,
-- 4 alınan hizmet, 6 satınalma iade, 7 perakende satış, 8 toptan satış, 9 verilen hizmet
create table if not exists fatura (
  id             bigserial primary key,
  no             text not null unique,
  tarih          date not null,
  tur            smallint not null check (tur in (1, 2, 3, 4, 6, 7, 8, 9)),
  cari_id        bigint not null references cari,
  ambar_no       int not null default 0 references ambar,
  belge_no       text,
  aciklama       text,
  kdv_dahil      boolean not null default false,
  brut           numeric(18,2) not null default 0,
  indirim        numeric(18,2) not null default 0,
  kdv            numeric(18,2) not null default 0,
  net            numeric(18,2) not null default 0,
  nakit_kasa_id  bigint references kasa,
  vade           date,                         -- ödeme günü (boşsa fatura tarihi)
  iptal          boolean not null default false,
  logo_no        text,
  olusturma      timestamptz not null default now(),
  guncelleme     timestamptz not null default now()
);
create index if not exists fatura_tarih on fatura (tarih);
create index if not exists fatura_cari on fatura (cari_id);

create table if not exists fatura_satir (
  id             bigserial primary key,
  fatura_id      bigint not null references fatura on delete cascade,
  sira           int not null,
  urun_id        bigint not null references urun,
  birim          text not null,
  carpan         numeric(18,6) not null,
  miktar         numeric(18,4) not null check (miktar > 0),
  fiyat          numeric(18,4) not null check (fiyat >= 0),
  indirim_orani  numeric(5,2) not null default 0 check (indirim_orani between 0 and 100),
  kdv_orani      numeric(5,2) not null default 0,
  brut           numeric(18,2) not null,
  indirim        numeric(18,2) not null default 0,
  tutar          numeric(18,2) not null,   -- indirimli, KDV hariç
  kdv            numeric(18,2) not null,
  toplam         numeric(18,2) not null,
  aciklama       text
);
create index if not exists fatura_satir_fatura on fatura_satir (fatura_id);
create index if not exists fatura_satir_urun on fatura_satir (urun_id);

-- ------------------------------------------------------------ hareketler --
create table if not exists stok_hareket (
  id         bigserial primary key,
  tarih      date not null,
  urun_id    bigint not null references urun on delete cascade,
  ambar_no   int not null default 0 references ambar,
  miktar     numeric(18,4) not null,  -- ana birim cinsinden; + giriş, - çıkış
  tutar      numeric(18,2),
  tur        text not null,           -- fatura, acilis, sayim, transfer, fire
  fatura_id  bigint references fatura on delete cascade,
  aciklama   text,
  olusturma  timestamptz not null default now()
);
create index if not exists stok_hareket_urun on stok_hareket (urun_id, tarih);

create table if not exists kasa_hareket (
  id         bigserial primary key,
  no         text,
  tarih      date not null,
  kasa_id    bigint not null references kasa on delete cascade,
  tur        text not null,           -- tahsilat, odeme, acilis, virman, masraf, gelir, fatura
  giris      numeric(18,2) not null default 0,
  cikis      numeric(18,2) not null default 0,
  cari_id    bigint references cari,
  fatura_id  bigint references fatura on delete cascade,
  aciklama   text,
  olusturma  timestamptz not null default now()
);
create index if not exists kasa_hareket_kasa on kasa_hareket (kasa_id, tarih);

create table if not exists cari_hareket (
  id               bigserial primary key,
  tarih            date not null,
  cari_id          bigint not null references cari on delete cascade,
  tur              text not null,     -- fatura, tahsilat, odeme, acilis, borc_dekont, alacak_dekont
  borc             numeric(18,2) not null default 0,
  alacak           numeric(18,2) not null default 0,
  no               text,
  aciklama         text,
  fatura_id        bigint references fatura on delete cascade,
  kasa_hareket_id  bigint references kasa_hareket on delete cascade,
  olusturma        timestamptz not null default now()
);
create index if not exists cari_hareket_cari on cari_hareket (cari_id, tarih);

-- ---------------------------------------------------------- numaralama --
create table if not exists numara (
  anahtar  text primary key,
  son      bigint not null default 0
);

-- ----------------------------------------------------------- güvenlik --
-- Yalnızca "yetkili" tablosuna eklenen kullanıcılar verilere erişir. Supabase'de herkes
-- (sitedeki genel anahtarla) hesap açabildiği için "giriş yapmış olmak" tek başına yetmez.
-- İlk kurulumda kendinizi ekleyin: 04_guvenlik.sql dosyasındaki adımlar.
create table if not exists yetkili (
  user_id  uuid primary key,
  eklenme  timestamptz not null default now()
);
alter table yetkili enable row level security;
revoke all on yetkili from anon, authenticated;

create or replace function yetkili_mi() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.yetkili where user_id = auth.uid())
$$;
revoke all on function yetkili_mi() from public, anon;
grant execute on function yetkili_mi() to authenticated;

do $$
declare t text;
begin
  foreach t in array array['ambar','urun','urun_birim','fiyat','cari','kasa','fatura','fatura_satir',
                           'stok_hareket','kasa_hareket','cari_hareket','numara'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists giris_yapan on %I', t);
    execute format('create policy giris_yapan on %I for all to authenticated using ((select yetkili_mi())) with check ((select yetkili_mi()))', t);
    execute format('revoke all on %I from anon', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
  end loop;
end $$;
grant usage, select on all sequences in schema public to authenticated;
