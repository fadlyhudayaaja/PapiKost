import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/config/cloudinary_config.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/widgets/photo_upload_field.dart';
import '../../../../core/widgets/url_image.dart';
import '../../../../data/models/picked_photo.dart';
import '../../../../data/models/ticket_model.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../../data/repositories/ticket_repository.dart';

class RoomTickets extends StatelessWidget {
  const RoomTickets({
    super.key,
    required this.bookingId,
    this.fromReservation = false,
  });
  final String bookingId;
  final bool fromReservation;
  void _open(BuildContext context, bool report) {
    if (fromReservation) {
      context.push(
        Uri(
          path: report ? '/tickets/create' : '/tickets',
          queryParameters: {'reservation': bookingId},
        ).toString(),
      );
    } else {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => _RoomTicketPage(bookingId: bookingId, report: report),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xfff7f9fc),
      border: Border.all(color: AppColors.grey200),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.home_repair_service_outlined,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tiket kerusakan',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Laporkan kerusakan kamar dan pantau tindak lanjut pemilik.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () => _open(context, true),
              child: const Text('Buat Laporan'),
            ),
            TextButton(
              onPressed: () => _open(context, false),
              child: const Text('Lihat Riwayat Tiket'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _RoomTicketPage extends StatefulWidget {
  const _RoomTicketPage({required this.bookingId, required this.report});
  final String bookingId;
  final bool report;
  @override
  State<_RoomTicketPage> createState() => _RoomTicketPageState();
}

class _RoomTicketPageState extends State<_RoomTicketPage> {
  late var history = context.read<TicketRepository>().watchRoom(
    widget.bookingId,
  );
  void listen() => setState(
    () =>
        history = context.read<TicketRepository>().watchRoom(widget.bookingId),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      title: Text(widget.report ? 'Buat Laporan' : 'Riwayat Tiket'),
    ),
    body: SafeArea(
      child: StreamBuilder<List<TicketModel>>(
        stream: history,
        builder: (context, s) {
          if (s.hasError) {
            return TextButton(
              onPressed: listen,
              child: const Text('Gagal memuat tiket. Coba lagi'),
            );
          }
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.report)
                _ReportForm(
                  bookingId: widget.bookingId,
                  close: () => Navigator.pop(context),
                )
              else if (s.requireData.isEmpty)
                const ListTile(
                  title: Text('Belum ada laporan untuk kamar ini.'),
                ),
              if (!widget.report)
                for (final ticket in s.requireData)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.grey200),
                    ),
                    child: ExpansionTile(
                      key: ValueKey(ticket.id),
                      title: Text(ticket.title),
                      subtitle: Align(
                        alignment: Alignment.centerLeft,
                        child: TicketStatusBadge(status: ticket.status),
                      ),
                      childrenPadding: const EdgeInsets.all(12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pelapor: ${ticket.renterName}'),
                        Text(ticket.description),
                        if (ticket.ownerNote?.isNotEmpty == true)
                          Text('Catatan pemilik: ${ticket.ownerNote}'),
                        for (final url in ticket.imageUrls)
                          UrlImage(
                            requirePrivate: !CloudinaryConfig.isPublicTicket(
                              url,
                            ),
                            imageUrl: url,
                            height: 150,
                            width: double.infinity,
                          ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    ),
  );
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.bookingId, required this.close});
  final String bookingId;
  final VoidCallback close;
  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(),
      details = TextEditingController(),
      photo = TextEditingController();
  final requestId = const Uuid().v4();
  String category = 'LAINNYA';
  bool submitting = false, uploading = false;

  @override
  void dispose() {
    title.dispose();
    details.dispose();
    photo.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting || uploading || !form.currentState!.validate()) return;
    setState(() => submitting = true);
    try {
      await context.read<BookingRepository>().report(
        bookingId: widget.bookingId,
        requestId: requestId,
        title: title.text,
        description: details.text,
        category: category,
        photo: photo.text.isEmpty ? null : photo.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan terkirim ke pemilik.')),
      );
      widget.close();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(TicketRepository.errorMessage(e))));
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Kategori'),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: category,
          isExpanded: true,
          items: [
            for (final item in TicketCategory.values)
              DropdownMenuItem(value: item.value, child: Text(item.label)),
          ],
          onChanged: submitting ? null : (v) => setState(() => category = v!),
        ),
        const SizedBox(height: 16),
        const Text('Judul laporan'),
        const SizedBox(height: 6),
        TextFormField(
          controller: title,
          enabled: !submitting,
          maxLength: 100,
          decoration: const InputDecoration(
            hintText: 'Contoh: Kran kamar bocor',
          ),
          validator: (v) => (v?.trim().length ?? 0) < 5
              ? 'Gunakan minimal 5 karakter.'
              : null,
        ),
        const SizedBox(height: 12),
        const Text('Deskripsi kerusakan'),
        const SizedBox(height: 6),
        TextFormField(
          controller: details,
          enabled: !submitting,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: const InputDecoration(
            hintText: 'Jelaskan lokasi dan kondisi kerusakan',
          ),
          validator: (v) => (v?.trim().length ?? 0) < 15
              ? 'Jelaskan kerusakan dalam minimal 15 karakter.'
              : null,
        ),
        PhotoUploadField(
          controller: photo,
          label: 'Foto kerusakan (opsional)',
          purpose: PhotoPurpose.roomTicket,
          bookingId: widget.bookingId,
          urlKey: const ValueKey('room-ticket-photo'),
          readOnly: submitting,
          onBusyChanged: (value) => setState(() => uploading = value),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: submitting || uploading ? null : submit,
          child: submitting
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Kirim laporan'),
        ),
        TextButton(
          onPressed: submitting ? null : widget.close,
          child: const Text('Batal'),
        ),
      ],
    ),
  );
}
