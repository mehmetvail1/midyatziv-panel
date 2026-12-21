-- =====================================================================
-- Ticari Mobil - güvenlik güncellemesi (bir kez çalıştırın)
--
-- Neden: Sitedeki genel (publishable) anahtar herkese açıktır. Supabase'de yeni kayıt
-- (sign up) açıksa, herhangi biri bu anahtarla kendine hesap açıp giriş yapabilir.
-- Eski kurallar "giriş yapmış herkes her şeyi görür" dediği için o kişi tüm stok, cari,
-- fatura ve kasa verilerinizi görebilir ve değiştirebilirdi.
-- Bu dosya erişimi yalnızca "yetkili" tablosundaki kullanıcıya (size) bırakır.
--
-- Kullanım:
--   1) Aşağıdaki 'KULLANICI_ADINIZ' yerine sitede girdiğiniz kullanıcı adını yazın
--      (ör. mehmet -> 'mehmet@ticari.app'; e-posta ile giriyorsanız e-postanızı yazın).
--   2) Supabase panelinde SQL Editor'e yapıştırıp çalıştırın.
--      Kullanıcı bulunamazsa hiçbir kural değişmez, hata mesajı çıkar.
--   3) Ayrıca: Authentication > Sign In / Providers bölümünde "Allow new users to sign up"
--      seçeneğini kapatın. Son olarak kimlerin hesap açtığına bakın:
--        select email, created_at, last_sign_in_at from auth.users order by created_at;
-- =====================================================================

create table if not exists yetkili (
  user_id  uuid primary key,
  eklenme  timestamptz not null default now()
);
alter table yetkili enable row level security;
revoke all on yetkili from anon, authenticated;

insert into yetkili (user_id)
select id from auth.users where lower(email) = lower('KULLANICI_ADINIZ@ticari.app')
on conflict do nothing;

do $$
begin
  if not exists (select 1 from yetkili) then
    raise exception 'Yetkili kullanıcı bulunamadı: dosyadaki KULLANICI_ADINIZ kısmını kendi kullanıcı adınızla değiştirin.';
  end if;
end $$;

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
  end loop;
end $$;
