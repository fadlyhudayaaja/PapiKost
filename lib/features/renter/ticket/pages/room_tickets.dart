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

class RoomTickets extends StatefulWidget {
  const RoomTickets({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<RoomTickets> createState() => _RoomTicketsState();
}

class _RoomTicketsState extends State<RoomTickets> {
  Stream<List<TicketModel>>? history;
  bool composing = false;

  void listen() => setState(() {
    history = context.read<TicketRepository>().watchRoom(widget.bookingId);
  });

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Tiket kerusakan'),
    leading: const Icon(Icons.build_outlined),
    tilePadding: EdgeInsets.zero,
    onExpansionChanged: (open) {
      if (open && history == null) listen();
    },
    children: [
      if (history != null)
        StreamBuilder<List<TicketModel>>(
          stream: history,
          builder: (context, s) {
            if (s.hasError) {
              return TextButton(
                onPressed: listen,
                child: const Text('Gagal memuat tiket. Coba lagi'),
              );
            }
            if (!s.hasData) return const CircularProgressIndicator();
            return Column(
              children: [
                if (composing)
                  _ReportForm(
                    bookingId: widget.bookingId,
                    close: () => setState(() => composing = false),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => setState(() => composing = true),
                    icon: const Icon(Icons.add),
                    label: const Text('Laporkan kerusakan'),
                  ),
                if (s.requireData.isEmpty)
                  const ListTile(
                    title: Text('Belum ada laporan untuk kamar ini.'),
                  ),
                for (final ticket in s.requireData)
                  ExpansionTile(
                    key: ValueKey(ticket.id),
                    title: Text(ticket.title),
                    subtitle: Text(switch (ticket.status) {
                      'PENDING' => 'Menunggu',
                      'IN_PROGRESS' => 'Diproses',
                      'DONE' => 'Selesai',
                      _ => ticket.status,
                    }),
                    childrenPadding: const EdgeInsets.all(12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pelapor: ${ticket.renterName}'),
                      Text(ticket.description),
                      if (ticket.ownerNote?.isNotEmpty == true)
                        Text('Catatan pemilik: ${ticket.ownerNote}'),
                      for (final url in ticket.imageUrls)
                        UrlImage(
                          requirePrivate: !CloudinaryConfig.isPublicTicket(url),
                          imageUrl: url,
                          height: 150,
                          width: double.infinity,
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
    ],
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
        DropdownButtonFormField<String>(
          initialValue: category,
          decoration: const InputDecoration(labelText: 'Kategori'),
          items: [
            for (final item in TicketCategory.values)
              DropdownMenuItem(value: item.value, child: Text(item.label)),
          ],
          onChanged: submitting ? null : (v) => setState(() => category = v!),
        ),
        TextFormField(
          controller: title,
          enabled: !submitting,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Judul laporan'),
          validator: (v) => (v?.trim().length ?? 0) < 5
              ? 'Gunakan minimal 5 karakter.'
              : null,
        ),
        TextFormField(
          controller: details,
          enabled: !submitting,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Deskripsi kerusakan'),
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
        FilledButton(
          onPressed: submitting || uploading ? null : submit,
          child: Text(submitting ? 'Mengirim…' : 'Kirim laporan'),
        ),
        TextButton(
          onPressed: submitting ? null : widget.close,
          child: const Text('Batal'),
        ),
      ],
    ),
  );
}
