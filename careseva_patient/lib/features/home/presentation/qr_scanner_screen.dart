import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/providers/patient_providers.dart';

class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handling = false;
  String? _statusError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null || raw.isEmpty) return;

    final trackingToken = TrackingTokenParser.extract(raw);
    if (trackingToken != null) {
      setState(() {
        _handling = true;
        _statusError = null;
      });
      await _controller.stop();
      if (!mounted) return;
      context.go('/track-token/$trackingToken');
      return;
    }

    final code = ClinicCodeParser.extract(raw);
    if (code == null) {
      setState(() {
        _statusError = 'This QR code does not belong to a CareSeva clinic or ticket.';
      });
      return;
    }

    setState(() {
      _handling = true;
      _statusError = null;
    });
    await _controller.stop();

    try {
      final sanctuary =
          await ref.read(patientClinicRepositoryProvider).joinClinic(code);
      ref.invalidate(joinedClinicsProvider);
      if (!mounted) return;
      context.go('/sanctuary/${sanctuary.clinic.id}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _handling = false;
        _statusError = CareSevaErrorMapper.friendlyMessage(e);
      });
      await _controller.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan Clinic QR Code'),
        actions: [
          IconButton(
            tooltip: 'Toggle flash',
            onPressed: () => _controller.toggleTorch(),
            icon: const Icon(Icons.flash_on_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),
          // Framing overlay
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(
                  color: CareSevaColors.secondary,
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 36,
            child: Column(
              children: [
                if (_handling)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(200),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Connecting to Clinical Sanctuary…',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  )
                else if (_statusError != null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: CareSevaColors.error,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _statusError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withAlpha(36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => context.pushReplacement('/join/id'),
                  icon: const Icon(Icons.pin_outlined),
                  label: const Text('Enter Clinic ID instead'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
