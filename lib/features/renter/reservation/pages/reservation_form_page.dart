import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../data/models/kost_model.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ReservationFormPage extends StatefulWidget {
  const ReservationFormPage({
    super.key,
    required this.kost,
    required this.isSplitBill,
  });
  final KostModel kost;
  final bool isSplitBill;

  @override
  State<ReservationFormPage> createState() => _ReservationFormPageState();
}

class _ReservationFormPageState extends State<ReservationFormPage> {
  final _email = TextEditingController();
  final _emailFocus = FocusNode();
  final _scroll = ScrollController();
  final _duration = TextEditingController(text: '1');
  final _notes = TextEditingController();
  final _friends = <RoommateCandidate>[];
  final _requestId = const Uuid().v4();
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  DateTime _start = DateTime.now().add(const Duration(days: 7));
<<<<<<< HEAD
  bool _looking = false, _submitting = false, _registered = false;
=======
  bool _looking = false, _submitting = false;
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
  int get _count => 1 + _friends.length;
  int? get _months => int.tryParse(_duration.text);
  bool get _validMonths =>
      (_months ?? 0) >= 1 &&
      (_months ?? 0) <= (9999 - _start.year) * 12 + 12 - _start.month;
  double get _share => widget.kost.pricePerMonth / _count;

  @override
<<<<<<< HEAD
  void initState() {
    super.initState();
    if (widget.isSplitBill) _ensureRegistered();
  }

  Future<void> _ensureRegistered() async {
    if (_registered) return;
    try {
      await context.read<BookingRepository>().publishDirectoryEntry();
      if (mounted) setState(() => _registered = true);
    } catch (_) {
      // Non-fatal: user can still invite friends; they just won't appear
      // in others' searches until the directory entry is written.
    }
  }

  @override
=======
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
  void dispose() {
    _email.dispose();
    _emailFocus.dispose();
    _scroll.dispose();
    _duration.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _showFriendField() {
    _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  Future<void> _addFriend() async {
    final email = _email.text.trim().toLowerCase();
    final user = context.read<AuthProvider>().currentUser;
    if (_looking || _submitting || _count >= widget.kost.maxOccupants) return;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return _message('Masukkan email yang valid.');
    }
    if (email == user?.email.trim().toLowerCase()) {
      return _message('Anda tidak dapat mengundang diri sendiri.');
    }
    if (_friends.any((m) => m.email == email)) {
      return _message('Teman sudah ada dalam daftar.');
    }
    setState(() => _looking = true);
    try {
      final friend = await context.read<BookingRepository>().lookup(email);
      if (!mounted ||
          context.read<AuthProvider>().currentUser?.id != user?.id) {
        return;
      }
      if (_friends.any((m) => m.uid == friend.uid)) {
        return _message('Teman sudah ada dalam daftar.');
      }
      setState(() {
        _friends.add(friend);
        _email.clear();
      });
    } catch (e) {
      if (mounted) {
        _message(
<<<<<<< HEAD
          e is AuthFailure
              ? e.message
              : 'Pencarian teman gagal. Coba lagi.',
=======
          e is AuthFailure ? e.message : 'Pencarian teman gagal. Coba lagi.',
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
        );
      }
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting ||
        _looking ||
        !_validMonths ||
        (widget.isSplitBill && _friends.isEmpty)) {
      return;
    }
    final user = context.read<AuthProvider>().currentUser;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final status = await context.read<BookingRepository>().submit(
        requestId: _requestId,
        roomId: widget.kost.id,
        split: widget.isSplitBill,
        months: _months!,
        start: _start,
        price: widget.kost.pricePerMonth,
        friends: List.of(_friends),
        notes: _notes.text.trim(),
      );
      if (!mounted ||
          context.read<AuthProvider>().currentUser?.id != user?.id) {
        return;
      }
      context.go(
        AppRoutes.reservationSuccess,
        extra: BookingSummary(
          name: widget.kost.name,
          renter: user?.name ?? '',
          status: status,
          people: _count,
          months: _months!,
          monthlyShare: _share,
          start: _start,
        ),
      );
<<<<<<< HEAD
    } on AuthFailure catch (e) {
      if (mounted) _message(e.message);
    } catch (e, st) {
      if (!mounted) return;
      assert(() {
        debugPrint('SUBMIT ERROR: $e\n$st');
        return true;
      }());
      _message('Pengajuan gagal. Periksa koneksi lalu coba lagi.');
=======
    } catch (e) {
      if (mounted) {
        _message(
          e is AuthFailure
              ? e.message
              : 'Pengajuan gagal. Periksa riwayat lalu coba lagi.',
        );
      }
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (mounted && date != null) setState(() => _start = date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSplitBill ? 'Sewa Patungan' : 'Sewa Solo'),
      ),
      body: SafeArea(
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(20),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.home_outlined),
              title: Text(widget.kost.name),
              subtitle: Text(widget.kost.address),
            ),
            if (widget.isSplitBill) ...[
<<<<<<< HEAD
=======
              TextButton(
                onPressed: () async {
                  try {
                    await context
                        .read<BookingRepository>()
                        .publishDirectoryEntry();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Teman dapat mengundang Anda dengan email akun.',
                          ),
                        ),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Gagal mengaktifkan undangan. Periksa verifikasi akun dan koneksi.',
                          ),
                        ),
                      );
                    }
                  }
                },
                child: const Text('Izinkan teman menemukan saya lewat email'),
              ),
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
              const SizedBox(height: 16),
              Text(
                'Tambahkan Teman Sekamar',
                style: theme.textTheme.titleLarge,
              ),
              Text('$_count dari ${widget.kost.maxOccupants} tempat terisi'),
              for (final m in _friends)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.nama),
                  subtitle: Text(m.email),
                  trailing: IconButton(
                    tooltip: 'Hapus ${m.nama}',
                    icon: const Icon(Icons.close),
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _friends.remove(m)),
                  ),
                ),
              if (_count < widget.kost.maxOccupants) ...[
                TextField(
                  controller: _email,
                  focusNode: _emailFocus,
                  enabled: !_looking && !_submitting,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Renter',
                    helperText: 'Gunakan email teman yang sudah terverifikasi.',
                  ),
                  onSubmitted: (_) => _addFriend(),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _looking || _submitting ? null : _addFriend,
                    icon: const Icon(Icons.person_add_outlined),
                    label: Text(
                      _looking ? 'Memeriksa email…' : 'Tambahkan teman',
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _duration,
              enabled: !_submitting,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Durasi sewa (bulan)',
                errorText: _validMonths
                    ? null
                    : 'Masukkan jumlah bulan yang valid.',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_month),
              title: const Text('Tanggal mulai sewa'),
              subtitle: Text(
                DateFormat('dd MMMM yyyy', 'id_ID').format(_start),
              ),
              onTap: _submitting ? null : _pickDate,
            ),
            TextField(
              controller: _notes,
              enabled: !_submitting,
              maxLength: 2000,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan untuk pemilik (opsional)',
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sewa per bulan: ${_rupiah.format(widget.kost.pricePerMonth)}',
                    ),
                    if (widget.isSplitBill)
                      Text('Per orang per bulan: ${_rupiah.format(_share)}'),
                    if (_validMonths)
                      Text(
                        'Total per orang · $_months bulan: ${_rupiah.format(_share * _months!)}',
                        style: theme.textTheme.titleMedium,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.isSplitBill && _friends.isEmpty)
              if (widget.kost.maxOccupants < 2)
                const Text('Kapasitas kamar ini hanya untuk satu penyewa.')
              else
                AppButton(
                  text: 'Pilih teman sekamar',
                  onPressed: _looking ? null : _showFriendField,
                )
            else
              AppButton(
                text: widget.isSplitBill
                    ? 'Kirim undangan patungan'
                    : 'Ajukan sewa',
                isLoading: _submitting,
                onPressed: _submitting || _looking || !_validMonths
                    ? null
                    : _submit,
              ),
          ],
        ),
      ),
    );
  }
}
