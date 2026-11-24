import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/auth_service.dart';
import '../services/payment_service.dart';

class DonationProofPage extends StatefulWidget {
  const DonationProofPage({super.key, required this.orderId});

  final String orderId;

  @override
  State<DonationProofPage> createState() => _DonationProofPageState();
}

class _DonationProofPageState extends State<DonationProofPage> {
  PlatformFile? _proof;
  bool _busy = false;

  Future<void> _pickProof() async {
    setState(() => _busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'gif'],
        withData: true,
      );
      if (!mounted || result == null) return;
      final file = result.files.single;
      if (file.size == 0 || file.size > 2 * 1024 * 1024 || file.bytes == null) {
        _showMessage(
            'Pilih gambar yang dapat dibuka dengan ukuran maksimal 2 MB.');
        return;
      }
      setState(() => _proof = file);
    } catch (_) {
      if (mounted) _showMessage('Gagal membuka pemilih gambar. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final proof = _proof;
    if (_busy || proof == null) return;
    setState(() => _busy = true);
    try {
      final token = await AuthService.getToken();
      if (token == null || token.isEmpty) {
        throw Exception('Sesi kamu sudah berakhir. Silakan login kembali.');
      }
      final transaction = await PaymentService.uploadDonationProof(
        orderId: widget.orderId,
        proof: http.MultipartFile.fromBytes(
          'proof',
          proof.bytes!,
          filename: proof.name,
        ),
        token: token,
      );
      if (mounted) Navigator.of(context).pop(transaction);
    } on FormatException {
      if (mounted) {
        _showMessage('Respons server tidak valid. Periksa status donasi.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final proof = _proof;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Unggah Bukti Donasi')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text('Kode transaksi ${widget.orderId}'),
              const SizedBox(height: 12),
              const Text(
                'Setelah pembayaran selesai, unggah bukti transfer dalam format JPG, PNG, atau GIF dengan ukuran maksimal 2 MB.',
              ),
              const SizedBox(height: 20),
              if (proof != null) ...[
                Image.memory(
                  proof.bytes!,
                  height: 200,
                  errorBuilder: (_, __, ___) => const Center(
                    child: Text('Pratinjau gambar tidak tersedia'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(proof.name),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickProof,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                    proof == null ? 'Pilih Foto Bukti' : 'Ganti Foto Bukti'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy || proof == null ? null : _upload,
                child: const Text('Kirim Bukti'),
              ),
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }
}
