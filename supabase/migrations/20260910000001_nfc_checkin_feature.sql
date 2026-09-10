-- supabase/migrations/20260910000001_nfc_checkin_feature.sql
--
-- Adds nfc_checkin to the enabled_features toggle set (see
-- 20260827000002_hotel_feature_toggles.sql). Off by default, same as
-- amenities_ordering/guided_menu — existing hotels keep today's QR-only
-- behavior until a super admin opts in.
--
-- Unlike those two, this one is read by staff_app, not the guest PWA: NFC
-- here means staff provisioning a physical NFC tag/card per room with the
-- exact same URL the room's QR code already encodes (hotel_id + room
-- number as query params) — tapping that tag opens the guest PWA on the
-- guest's phone via the OS's own NDEF/URI handling, no app-side NFC
-- reading code needed on the guest side at all. The toggle only gates
-- whether staff_app's "write NFC tag" tool is shown.

ALTER TABLE hotels ALTER COLUMN enabled_features SET DEFAULT
  '{"amenities_ordering": false, "guided_menu": false, "nfc_checkin": false}'::jsonb;

COMMENT ON COLUMN hotels.enabled_features IS
  'Per-hotel module toggles: amenities_ordering, guided_menu (read by the Guest PWA via get_hotel_branding), and nfc_checkin (read by staff_app — gates the "write NFC tag" tool, not a guest-facing flag).';
