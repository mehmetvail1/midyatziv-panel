-- =====================================================================
-- Midyatziv Panel - yönetici paneli (0.7.0)
-- Bir kez çalıştırılır; tekrar çalıştırmak zararsızdır. Veri silmez.
--
-- Önce Supabase'de yönetici hesabını açın: Authentication > Users > Add user,
-- kullanıcı adı admin@ticari.app, şifreyi kendiniz belirleyin. Hesap yoksa bu dosya hiçbir şeyi
-- değiştirmeden durur.
--
-- - yetkili tablosuna rol (admin / kullanici), aktif ve izinler eklenir. admin@ticari.app yönetici olur,
--   önceden yetkili olan hesap(lar) kullanıcı olarak kalır.
-- - Kullanıcının izinleri: fiyat_degistir, fatura_iptal, fatura_sil, kasa_sil (başlangıçta hepsi açık).
--   İzinler veritabanında tetikleyicilerle denetlenir; site düğmeleri gizlemenin ötesinde, başka yoldan
--   yapılan yazmalar da reddedilir.
-- - yedek_gor (0.10.2): son otomatik gece yedeğinin zamanını görebilir; yazılmamışsa açık sayılır.
-- - Yedek, geri yükleme, Logo aktarımı ve bu panel yalnızca yöneticiye açıktır (02 ve 05'teki yonetici_mi()).
-- - islem_gunlugu: ürün, fiyat, cari, kasa kartı, fatura ve elle girilen kasa işlemlerinde kim, ne zaman,
--   ne yaptı. Yalnızca yönetici okur; kimse değiştiremez.
-- =====================================================================

do $$
begin
  if not exists (select 1 from auth.users where lower(email) = 'admin@ticari.app') then
    raise exception 'Önce Supabase''de admin@ticari.app kullanıcısını açın (Authentication > Users > Add user). Hiçbir şey değiştirilmedi.';
  end if;
end $$;

alter table yetkili add column if not exists rol text not null default 'kullanici';
alter table yetkili add column if not exists aktif boolean not null default true;
alter table yetkili add column if not exists izinler jsonb not null default '{}';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'yetkili_rol_kontrol') then
    alter table yetkili add constraint yetkili_rol_kontrol check (rol in ('admin', 'kullanici'));
  end if;
end $$;

insert into yetkili (user_id, rol, aktif)
select id, 'admin', true from auth.users where lower(email) = 'admin@ticari.app'
on conflict (user_id) do update set rol = 'admin', aktif = true;

create or replace function yetkili_mi() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.yetkili where user_id = auth.uid() and aktif)
$$;

create or replace function yonetici_mi() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.yetkili where user_id = auth.uid() and aktif and rol = 'admin')
$$;

-- Yönetici her şeye izinlidir. Kullanıcıda izin yazılmamışsa günlük işler (fiyat, iptal, silme) açık,
-- yedek alma ve Logo aktarımı kapalı sayılır; bunları yönetici Yönetim panelinden açar.
create or replace function izin_var(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select case when rol = 'admin' then true
                               else coalesce((izinler->>p)::boolean, p not in ('yedek_al', 'logo_aktar')) end
                     from public.yetkili where user_id = auth.uid() and aktif), false)
$$;

-- ------------------------------------------------------------- izin tetikleyicileri --
create or replace function _izin_fatura() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then
    if not izin_var('fatura_sil') then raise exception 'Fatura silme yetkiniz yok'; end if;
    return old;
  end if;
  if new.iptal and not old.iptal and not izin_var('fatura_iptal') then
    raise exception 'Fatura iptal etme yetkiniz yok';
  end if;
  return new;
end $$;
drop trigger if exists izin_kontrol on fatura;
create trigger izin_kontrol before update or delete on fatura for each row execute function _izin_fatura();

create or replace function _izin_kasa() returns trigger
language plpgsql as $$
begin
  -- faturaya bağlı kasa satırları faturayla birlikte silinir; düzeltme (kasa_islem_kaydet) silme sayılmaz
  if old.fatura_id is null and not izin_var('kasa_sil')
     and coalesce(current_setting('midyatziv.kasa_duzenleme', true), '') <> old.id::text then
    raise exception 'Kasa işlemi silme yetkiniz yok';
  end if;
  return old;
end $$;
drop trigger if exists izin_kontrol on kasa_hareket;
create trigger izin_kontrol before delete on kasa_hareket for each row execute function _izin_kasa();

create or replace function _izin_fiyat() returns trigger
language plpgsql as $$
begin
  if izin_var('fiyat_degistir') then return coalesce(new, old); end if;
  -- yeni açılan ürünün ilk fiyatları serbest
  if tg_op = 'INSERT' and exists (select 1 from urun where id = new.urun_id and olusturma = now()) then
    return new;
  end if;
  raise exception 'Fiyat değiştirme yetkiniz yok';
end $$;
drop trigger if exists izin_kontrol on fiyat;
create trigger izin_kontrol before insert or update or delete on fiyat for each row execute function _izin_fiyat();

-- ------------------------------------------------------------------ işlem günlüğü --
create table if not exists islem_gunlugu (
  id         bigserial primary key,
  zaman      timestamptz not null default now(),
  kullanici  uuid,
  eposta     text,
  tablo      text not null,
  islem      text not null,      -- ekle, degistir, sil, iptal, geri_yukle
  kayit_id   bigint,
  ozet       text,
  eski       jsonb,
  yeni       jsonb
);
create index if not exists islem_gunlugu_zaman on islem_gunlugu (zaman desc);
alter table islem_gunlugu enable row level security;
drop policy if exists yonetici_okur on islem_gunlugu;
create policy yonetici_okur on islem_gunlugu for select to authenticated using ((select yonetici_mi()));
revoke all on islem_gunlugu from anon, authenticated;
grant select on islem_gunlugu to authenticated;

create or replace function _gunluk() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  r jsonb := coalesce(n, o);
  v_islem text := case tg_op when 'INSERT' then 'ekle' when 'UPDATE' then 'degistir' else 'sil' end;
  v_kayit bigint := (r->>'id')::bigint;
  v_ozet text; v_degisen text; v_parca text;
  v_eposta text := (select email from auth.users where id = auth.uid());
begin
  if coalesce(current_setting('midyatziv.gunluk_kapali', true), '') = '1' then return null; end if;
  if tg_table_name = 'kasa_hareket' and r->>'fatura_id' is not null then return null; end if;  -- faturadan gelir

  -- Fiyatlar ürün başına tek satırda toplanır: "+satış GENEL ADET 12, -satış GENEL ADET 10"
  if tg_table_name = 'fiyat' then
    v_kayit := (r->>'urun_id')::bigint;
    v_parca := concat(case tg_op when 'DELETE' then '-' when 'INSERT' then '+' else '' end,
                      case r->>'tur' when 'alis' then 'alış' else 'satış' end, ' ', r->>'liste', ' ', r->>'birim', ' ',
                      case when tg_op = 'UPDATE' then concat(trim_scale((o->>'fiyat')::numeric), ' → ') end,
                      trim_scale((r->>'fiyat')::numeric));
    update islem_gunlugu set ozet = ozet || ', ' || v_parca
     where tablo = 'fiyat' and kayit_id = v_kayit and zaman = now() and kullanici is not distinct from auth.uid();
    if not found then
      insert into islem_gunlugu (kullanici, eposta, tablo, islem, kayit_id, ozet)
      values (auth.uid(), v_eposta, 'fiyat', 'degistir', v_kayit,
              concat((select kod from urun where id = v_kayit), ' fiyatları: ', v_parca));
    end if;
    return null;
  end if;

  if tg_op = 'UPDATE' then
    select string_agg(k, ', ' order by k) into v_degisen from jsonb_object_keys(n) k
     where k not in ('guncelleme', 'olusturma') and n->k is distinct from o->k;
    if v_degisen is null then return null; end if;
    if tg_table_name = 'fatura' and (n->>'iptal')::boolean and not (o->>'iptal')::boolean then v_islem := 'iptal'; end if;
  end if;
  v_ozet := case tg_table_name
    when 'urun' then concat(r->>'kod', ' ', r->>'ad')
    when 'cari' then concat(r->>'kod', ' ', r->>'ad')
    when 'kasa' then concat(r->>'kod', ' ', r->>'ad')
    when 'fatura' then concat(r->>'no', ', ', r->>'tarih', ', net ', r->>'net')
    when 'kasa_hareket' then concat(r->>'no', ', ', r->>'tur', ', ', r->>'tarih', ', ',
                                    case when (r->>'giris')::numeric > 0 then r->>'giris' else r->>'cikis' end)
  end;
  -- Aynı işlemde aynı kayda ikinci yazma (ör. faturanın toplamları sonradan hesaplanır) ilk satırı günceller.
  update islem_gunlugu
     set yeni = n,
         islem = case when v_islem = 'iptal' then 'iptal' else islem end,
         ozet = case when islem = 'ekle' then v_ozet else v_ozet || coalesce(' (değişen: ' || v_degisen || ')', '') end
   where tablo = tg_table_name and kayit_id = v_kayit and zaman = now() and kullanici is not distinct from auth.uid()
     and islem <> 'sil';
  if found then return null; end if;
  if v_degisen is not null and v_islem = 'degistir' then v_ozet := v_ozet || ' (değişen: ' || v_degisen || ')'; end if;
  insert into islem_gunlugu (kullanici, eposta, tablo, islem, kayit_id, ozet, eski, yeni)
  values (auth.uid(), v_eposta, tg_table_name, v_islem, v_kayit, v_ozet, o, n);
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array['urun','fiyat','cari','kasa','fatura','kasa_hareket'] loop
    execute format('drop trigger if exists gunluk on %I', t);
    execute format('create trigger gunluk after insert or update or delete on %I for each row execute function _gunluk()', t);
  end loop;
end $$;

-- ------------------------------------------------------------------ yönetici paneli --
-- Giriş yapan hesabın rolü ve izinleri (kapatılmış hesapta da döner ki site nedenini söyleyebilsin).
create or replace function benim_rolum() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('rol', rol, 'aktif', aktif, 'izinler', izinler)
    from public.yetkili where user_id = auth.uid()
$$;

create or replace function yonetim_kullanicilar() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'user_id', y.user_id, 'eposta', u.email, 'rol', y.rol, 'aktif', y.aktif, 'izinler', y.izinler,
            'son_giris', u.last_sign_in_at, 'eklenme', y.eklenme) order by y.rol, u.email), '[]')
            from yetkili y join auth.users u on u.id = y.user_id);
end $$;

create or replace function yonetim_kullanici_ayarla(p_user uuid, p_aktif boolean, p_izinler jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  if jsonb_typeof(coalesce(p_izinler, '{}')) <> 'object' then raise exception 'İzinler geçersiz'; end if;
  update yetkili set aktif = coalesce(p_aktif, aktif),
         izinler = (select coalesce(jsonb_object_agg(k, v), '{}') from jsonb_each(coalesce(p_izinler, '{}')) e(k, v)
                     where k in ('fiyat_degistir', 'fatura_iptal', 'fatura_sil', 'kasa_sil', 'yedek_al', 'yedek_gor', 'logo_aktar')
                       and jsonb_typeof(v) = 'boolean')
   where user_id = p_user and rol = 'kullanici';
  if not found then raise exception 'Kullanıcı bulunamadı (yönetici hesabı buradan değiştirilmez)'; end if;
  insert into islem_gunlugu (kullanici, eposta, tablo, islem, ozet)
  values (auth.uid(), (select email from auth.users where id = auth.uid()), 'kullanici', 'degistir',
          concat((select email from auth.users where id = p_user), ': ',
                 case when coalesce(p_aktif, true) then 'giriş açık' else 'giriş kapalı' end, ', izinler ', p_izinler::text));
  if p_aktif is false then
    -- açık oturumları kapat (yetkili_mi zaten false döner; bu ek önlem)
    if to_regclass('auth.sessions') is not null then
      execute 'delete from auth.sessions where user_id = $1' using p_user;
    end if;
  end if;
end $$;

-- Kullanıcının şifresini yönetici belirler. Şifre yalnızca bcrypt özetiyle saklanır, günlüğe yazılmaz.
create or replace function yonetim_sifre(p_user uuid, p_sifre text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  if length(coalesce(p_sifre, '')) < 8 then raise exception 'Şifre en az 8 karakter olmalı'; end if;
  if not exists (select 1 from yetkili where user_id = p_user and rol = 'kullanici') then
    raise exception 'Kullanıcı bulunamadı (yönetici kendi şifresini Ayarlar''dan değiştirir)';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_sifre, extensions.gen_salt('bf')), updated_at = now()
   where id = p_user;
  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1' using p_user;
  end if;
  insert into islem_gunlugu (kullanici, eposta, tablo, islem, ozet)
  values (auth.uid(), (select email from auth.users where id = auth.uid()), 'kullanici', 'sifre',
          (select email from auth.users where id = p_user) || ': şifre yönetici tarafından değiştirildi');
end $$;

-- Yeni kullanıcı hesabı açar (Supabase giriş hesabı + yetkili listesi). Kullanıcı adı "ali" ise hesap
-- ali@ticari.app olur. Şifre yalnızca bcrypt özetiyle saklanır, günlüğe yazılmaz.
create or replace function yonetim_kullanici_ekle(p_kullanici text, p_sifre text, p_izinler jsonb default '{}')
returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_ad text := lower(trim(coalesce(p_kullanici, '')));
  v_eposta text;
  v_id uuid := gen_random_uuid();
  v_izin jsonb;
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  v_eposta := case when position('@' in v_ad) > 0 then v_ad else v_ad || '@ticari.app' end;
  if v_eposta !~ '^[a-z0-9._-]+@[a-z0-9.-]+\.[a-z]{2,}$' then
    raise exception 'Kullanıcı adı yalnızca harf (Türkçe harfsiz), rakam, nokta, - ve _ içerebilir';
  end if;
  if length(coalesce(p_sifre, '')) < 8 then raise exception 'Şifre en az 8 karakter olmalı'; end if;
  if exists (select 1 from auth.users where lower(email) = v_eposta) then
    raise exception 'Bu kullanıcı adı zaten var: %', v_eposta;
  end if;
  select coalesce(jsonb_object_agg(k, v), '{}') into v_izin from jsonb_each(coalesce(p_izinler, '{}')) e(k, v)
   where k in ('fiyat_degistir', 'fatura_iptal', 'fatura_sil', 'kasa_sil', 'yedek_al', 'yedek_gor', 'logo_aktar')
     and jsonb_typeof(v) = 'boolean';

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change,
                          email_change_token_current, reauthentication_token, phone_change, phone_change_token,
                          is_sso_user, is_anonymous)
  values ('00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_eposta,
          extensions.crypt(p_sifre, extensions.gen_salt('bf')), now(),
          '{"provider": "email", "providers": ["email"]}', '{"email_verified": true}', now(), now(),
          '', '', '', '', '', '', '', '', false, false);
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
  values (gen_random_uuid(), v_id::text, v_id,
          jsonb_build_object('sub', v_id::text, 'email', v_eposta, 'email_verified', false, 'phone_verified', false),
          'email', now(), now());
  insert into yetkili (user_id, rol, aktif, izinler) values (v_id, 'kullanici', true, v_izin);

  insert into islem_gunlugu (kullanici, eposta, tablo, islem, ozet)
  values (auth.uid(), (select email from auth.users where id = auth.uid()), 'kullanici', 'ekle',
          v_eposta || ': kullanıcı eklendi, izinler ' || v_izin::text);
  return v_id;
end $$;

-- Kullanıcı hesabını siler (yönetici hesabı silinmez). Kullanıcının girdiği faturalar ve kayıtlar
-- silinmez; işlem günlüğünde e-postasıyla görünmeye devam eder.
create or replace function yonetim_kullanici_sil(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_eposta text;
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  if p_user = auth.uid() then raise exception 'Kendi hesabınızı silemezsiniz'; end if;
  if not exists (select 1 from yetkili where user_id = p_user and rol = 'kullanici') then
    raise exception 'Kullanıcı bulunamadı (yönetici hesabı silinmez)';
  end if;
  select email into v_eposta from auth.users where id = p_user;
  delete from yetkili where user_id = p_user;
  delete from auth.users where id = p_user;  -- oturumlar ve giriş kimliği de silinir
  insert into islem_gunlugu (kullanici, eposta, tablo, islem, ozet)
  values (auth.uid(), (select email from auth.users where id = auth.uid()), 'kullanici', 'sil',
          coalesce(v_eposta, p_user::text) || ': kullanıcı silindi');
end $$;

create or replace function yonetim_gunluk(p_sayfa int default 0, p_ara text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not yonetici_mi() then raise exception 'Yalnızca yönetici'; end if;
  return (select jsonb_build_object(
    'kayitlar', coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'zaman', g.zaman, 'eposta', g.eposta, 'tablo', g.tablo,
                                                      'islem', g.islem, 'ozet', g.ozet) order by g.zaman desc, g.id desc), '[]'),
    'devami', (select count(*) from islem_gunlugu x
                where coalesce(p_ara, '') = '' or x.ozet ilike '%' || p_ara || '%' or x.eposta ilike '%' || p_ara || '%')
              > (coalesce(p_sayfa, 0) + 1) * 50)
    from (select * from islem_gunlugu x
           where coalesce(p_ara, '') = '' or x.ozet ilike '%' || p_ara || '%' or x.eposta ilike '%' || p_ara || '%'
           order by x.zaman desc, x.id desc limit 50 offset coalesce(p_sayfa, 0) * 50) g);
end $$;

do $$
declare f text;
begin
  foreach f in array array['yetkili_mi()','yonetici_mi()','izin_var(text)','benim_rolum()','yonetim_kullanicilar()',
      'yonetim_kullanici_ayarla(uuid, boolean, jsonb)','yonetim_sifre(uuid, text)','yonetim_gunluk(int, text)',
      'yonetim_kullanici_ekle(text, text, jsonb)','yonetim_kullanici_sil(uuid)',
      '_gunluk()','_izin_fatura()','_izin_kasa()','_izin_fiyat()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
