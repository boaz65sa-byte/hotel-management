// lib/features/guest_requests/providers/hotel_features_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hotel_app/core/auth/auth_state.dart';
import 'package:hotel_app/core/supabase/supabase_client.dart';

/// Whether the current hotel has enabled_features.nfc_checkin. Off by
/// default (see 20260910000001_nfc_checkin_feature.sql) — gates the
/// "write NFC tag" tool in staff_app only; the guest PWA doesn't need this
/// flag at all, since a written tag is just an NDEF URI record carrying
/// the exact same hotel/room URL the QR code already encodes.
final nfcCheckinEnabledProvider = FutureProvider<bool>((ref) async {
  final user = ref.watch(currentUserProvider);
  final hotelId = user?.appMetadata['hotel_id'] as String?;
  if (hotelId == null) return false;
  try {
    final row = await supabase
        .from('hotels')
        .select('enabled_features')
        .eq('id', hotelId)
        .maybeSingle();
    final features = row?['enabled_features'] as Map<String, dynamic>?;
    return features?['nfc_checkin'] == true;
  } catch (_) {
    return false;
  }
});
