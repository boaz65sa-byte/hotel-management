// lib/features/guest_requests/presentation/nfc_write_screen.dart
//
// Writes a physical NFC tag (a card or sticker placed at/near a room) with
// an NDEF URI record — the exact same hotel+room URL the QR code for that
// room already encodes (see hotel_qr_screen.dart / admin's qr-codes page).
// A guest's phone opens that URL directly on tap via the OS's own NDEF/URI
// handling; the guest app itself needs no NFC-reading code at all.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:hotel_app/core/supabase/supabase_client.dart';
import 'package:hotel_app/features/rooms/providers/rooms_provider.dart';
import 'hotel_qr_screen.dart' show kDefaultGuestPwaBaseUrl;

class NfcWriteScreen extends ConsumerStatefulWidget {
  final String hotelId;
  const NfcWriteScreen({super.key, required this.hotelId});

  @override
  ConsumerState<NfcWriteScreen> createState() => _NfcWriteScreenState();
}

enum _WriteState { idle, waitingForTag, success, error }

class _NfcWriteScreenState extends ConsumerState<NfcWriteScreen> {
  String? _selectedRoomId;
  String _baseUrl = kDefaultGuestPwaBaseUrl;
  bool _baseUrlLoading = true;
  _WriteState _state = _WriteState.idle;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadBaseUrl();
  }

  Future<void> _loadBaseUrl() async {
    try {
      final row = await supabase
          .from('hotels')
          .select('guest_pwa_url')
          .eq('id', widget.hotelId)
          .maybeSingle();
      final url = (row?['guest_pwa_url'] as String?)?.trim();
      if (mounted) {
        setState(() {
          if (url != null && url.isNotEmpty) _baseUrl = url;
          _baseUrlLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _baseUrlLoading = false);
    }
  }

  Future<void> _startWrite(String roomNumber) async {
    setState(() {
      _state = _WriteState.waitingForTag;
      _errorMessage = null;
    });

    final available = await NfcManager.instance.isAvailable();
    if (!available) {
      setState(() {
        _state = _WriteState.error;
        _errorMessage = 'NFC לא זמין במכשיר הזה';
      });
      return;
    }

    final url = '$_baseUrl/#/?hotel=${widget.hotelId}&room=$roomNumber';

    await NfcManager.instance.startSession(
      alertMessage: 'קרבו את המכשיר לתג ה-NFC',
      onDiscovered: (tag) async {
        final ndef = Ndef.from(tag);
        if (ndef == null) {
          await NfcManager.instance.stopSession(
            errorMessage: 'התג הזה לא תומך ב-NDEF',
          );
          if (mounted) {
            setState(() {
              _state = _WriteState.error;
              _errorMessage = 'התג הזה לא תומך ב-NDEF (כתיבה לא אפשרית)';
            });
          }
          return;
        }
        if (!ndef.isWritable) {
          await NfcManager.instance.stopSession(
            errorMessage: 'התג נעול לכתיבה',
          );
          if (mounted) {
            setState(() {
              _state = _WriteState.error;
              _errorMessage = 'התג נעול לכתיבה (read-only)';
            });
          }
          return;
        }
        try {
          final message = NdefMessage([NdefRecord.createUri(Uri.parse(url))]);
          if (message.byteLength > ndef.maxSize) {
            await NfcManager.instance.stopSession(
              errorMessage: 'הכתובת ארוכה מדי לתג הזה',
            );
            if (mounted) {
              setState(() {
                _state = _WriteState.error;
                _errorMessage = 'הכתובת ארוכה מדי לתג הזה';
              });
            }
            return;
          }
          await ndef.write(message);
          await NfcManager.instance.stopSession(
            alertMessage: 'התג נכתב בהצלחה ✓',
          );
          if (mounted) setState(() => _state = _WriteState.success);
        } catch (e) {
          await NfcManager.instance.stopSession(errorMessage: 'הכתיבה נכשלה');
          if (mounted) {
            setState(() {
              _state = _WriteState.error;
              _errorMessage = 'הכתיבה נכשלה: $e';
            });
          }
        }
      },
      onError: (error) async {
        if (mounted && _state == _WriteState.waitingForTag) {
          setState(() {
            _state = _WriteState.error;
            _errorMessage = error.message;
          });
        }
      },
    );
  }

  void _cancel() {
    NfcManager.instance.stopSession();
    setState(() => _state = _WriteState.idle);
  }

  @override
  void dispose() {
    if (_state == _WriteState.waitingForTag) {
      NfcManager.instance.stopSession();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roomsAsync = ref.watch(roomsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        foregroundColor: const Color(0xFFE2E8F0),
        title: const Text('כתיבת תג NFC לחדר',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'בחרו חדר, קרבו תג NFC ריק (או ניתן לשכתוב) למכשיר, ולחצו כתיבה. '
                  'האורח שיצמיד את הטלפון לתג יגיע ישירות לאפליקציית האורחים עם החדר הזה ממולא מראש — '
                  'בדיוק כמו סריקת QR.',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 24),
                const Text('חדר',
                    style: TextStyle(
                        color: Color(0xFFC9A84C),
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                roomsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('שגיאה בטעינת חדרים: $e',
                      style: const TextStyle(color: Colors.red)),
                  data: (rooms) => DropdownButtonFormField<String>(
                    value: _selectedRoomId,
                    dropdownColor: const Color(0xFF0F1F3D),
                    style: const TextStyle(color: Color(0xFFE2E8F0)),
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Color(0xFF0F1F3D),
                      prefixIcon: Icon(Icons.meeting_room_outlined,
                          color: Color(0xFF94A3B8)),
                    ),
                    items: rooms
                        .map((r) => DropdownMenuItem(
                              value: r.id,
                              child: Text('חדר ${r.roomNumber}'),
                            ))
                        .toList(),
                    onChanged: _state == _WriteState.waitingForTag
                        ? null
                        : (v) => setState(() {
                              _selectedRoomId = v;
                              _state = _WriteState.idle;
                            }),
                  ),
                ),
                const SizedBox(height: 28),
                if (_state == _WriteState.waitingForTag) ...[
                  const Center(
                      child: CircularProgressIndicator(
                          color: Color(0xFFC9A84C))),
                  const SizedBox(height: 12),
                  const Text('מחכה לתג — קרבו את המכשיר…',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF94A3B8))),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _cancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE2E8F0),
                      side: const BorderSide(color: Color(0xFF1E3A5F)),
                    ),
                    child: const Text('ביטול'),
                  ),
                ] else ...[
                  if (_state == _WriteState.success)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Text('✓ התג נכתב בהצלחה',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Color(0xFF4ADE80),
                              fontWeight: FontWeight.w700)),
                    ),
                  if (_state == _WriteState.error && _errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(_errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  FilledButton.icon(
                    onPressed: (_selectedRoomId == null || _baseUrlLoading)
                        ? null
                        : () {
                            final room = roomsAsync.valueOrNull
                                ?.where((r) => r.id == _selectedRoomId)
                                .firstOrNull;
                            if (room != null) _startWrite(room.roomNumber);
                          },
                    icon: const Icon(Icons.nfc),
                    label: const Text('כתיבת תג'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFC9A84C),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
