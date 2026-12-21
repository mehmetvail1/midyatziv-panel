-- =====================================================================
-- 06_yonetim.sql'i geri alır (0.7.0 -> 0.6.9). Veri silmez.
-- Ardından 0.6.9'un 02_islemler.sql ve 05_yedek.sql dosyaları çalıştırılır (aynı işlemde).
-- - izin ve işlem günlüğü tetikleyicileri kaldırılır, yönetim fonksiyonları silinir
-- - yetkili_mi() eski haline döner: yetkili listesindeki her hesap her şeye erişir
-- - yetkili tablosundaki rol/aktif/izinler sütunları ve islem_gunlugu tablosu verisiyle kalır (kullanılmaz)
-- =====================================================================
drop trigger if exists izin_kontrol on fatura;
drop trigger if exists izin_kontrol on kasa_hareket;
drop trigger if exists izin_kontrol on fiyat;
do $$
declare t text;
begin
  foreach t in array array['urun','fiyat','cari','kasa','fatura','kasa_hareket'] loop
    execute format('drop trigger if exists gunluk on %I', t);
  end loop;
end $$;
drop function if exists _izin_fatura(), _izin_kasa(), _izin_fiyat(), _gunluk();
drop function if exists benim_rolum(), yonetim_kullanicilar(), yonetim_kullanici_ayarla(uuid, boolean, jsonb),
  yonetim_sifre(uuid, text), yonetim_gunluk(int, text);
drop policy if exists yonetici_okur on islem_gunlugu;

create or replace function yetkili_mi() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.yetkili where user_id = auth.uid())
$$;
revoke all on function yetkili_mi() from public, anon;
grant execute on function yetkili_mi() to authenticated;

drop function if exists izin_var(text);
drop function if exists yonetici_mi();
