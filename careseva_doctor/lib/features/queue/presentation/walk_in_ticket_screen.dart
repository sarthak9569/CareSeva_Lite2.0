import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/doctor_providers.dart';

class WalkInTicketScreen extends ConsumerStatefulWidget {
  const WalkInTicketScreen({required this.ticket, super.key});

  final WalkInTicket ticket;

  @override
  ConsumerState<WalkInTicketScreen> createState() => _WalkInTicketScreenState();
}

class _WalkInTicketScreenState extends ConsumerState<WalkInTicketScreen> {
  late WalkInTicket _ticket;
  bool _isBusy = false;
  bool _isRevoked = false;

  @override
  void initState() {
    super.initState();
    _ticket = widget.ticket;
  }

  Future<void> _revoke() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke tracking QR?'),
        content: const Text(
          'Anyone holding the current QR code will no longer be able to track this ticket. You can generate a new QR anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CareSevaColors.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Revoke QR'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _isBusy = true);
    try {
      await ref
          .read(doctorClinicRepositoryProvider)
          .revokeWalkInTrackingToken(_ticket.appointmentId);
      ref.invalidate(doctorQueueListProvider(_ticket.clinicId));
      if (!mounted) return;
      setState(() => _isRevoked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tracking QR revoked.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _regenerate() async {
    setState(() => _isBusy = true);
    try {
      final fresh = await ref
          .read(doctorClinicRepositoryProvider)
          .rotateWalkInTrackingToken(_ticket.appointmentId);
      ref.invalidate(doctorQueueListProvider(_ticket.clinicId));
      if (!mounted) return;
      setState(() {
        _ticket = fresh;
        _isRevoked = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('New tracking QR generated. Previous QR is invalidated.'),
          backgroundColor: CareSevaColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shareText =
        '${_ticket.clinicName} — Walk-in Queue Ticket\n'
        'Doctor: ${_ticket.doctorName}\n'
        'Queue Number: ${CareSevaFormatters.tokenNumber(_ticket.queueNumber)}\n'
        'Date: ${CareSevaFormatters.dateReadable(_ticket.appointmentDate)}\n'
        'Track live queue: ${_ticket.trackingUrl}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Walk-in Queue Ticket'),
        actions: [
          TextButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/queue');
              }
            },
            child: const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: CareSevaTheme.elevatedCard(radius: 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BookingSourceBadge(source: _ticket.bookingSource),
                        const SizedBox(width: 8),
                        StatusBadge.appointment(_ticket.status),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _ticket.clinicName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _ticket.doctorName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'QUEUE NUMBER',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CareSevaColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CareSevaFormatters.tokenNumber(_ticket.queueNumber),
                      style: const TextStyle(
                        fontSize: 54,
                        fontWeight: FontWeight.w800,
                        color: CareSevaColors.secondary,
                        height: 1.05,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _ticket.patientName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CareSevaFormatters.dateReadable(_ticket.appointmentDate),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const Divider(height: 28),
                    if (_isRevoked)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: CareSevaColors.errorSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.block_rounded,
                              color: CareSevaColors.error,
                              size: 36,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Tracking QR Revoked',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: CareSevaColors.error,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Tap Generate New QR below to issue a fresh secure tracking code.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: CareSevaColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: CareSevaColors.secondary.withAlpha(80),
                            width: 2,
                          ),
                        ),
                        child: QrImageView(
                          data: _ticket.trackingUrl,
                          version: QrVersions.auto,
                          size: 180,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: CareSevaColors.secondary,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: CareSevaColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Valid for 24 hours • Stored hashed on server.\nOther patients’ private data is never exposed.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: CareSevaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        _ticket.trackingUrl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          color: CareSevaColors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              PrimaryActionButton(
                label: 'Share Queue Ticket',
                icon: Icons.share_rounded,
                backgroundColor: CareSevaColors.secondary,
                onPressed: (_isBusy || _isRevoked)
                    ? null
                    : () => Share.share(shareText),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: (_isBusy || _isRevoked)
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: _ticket.trackingUrl),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Tracking link copied!'),
                                ),
                              );
                            },
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Copy Link'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy ? null : _regenerate,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('New QR'),
                    ),
                  ),
                ],
              ),
              if (!_isRevoked) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: CareSevaColors.error,
                  ),
                  onPressed: _isBusy ? null : _revoke,
                  icon: const Icon(Icons.block_rounded, size: 18),
                  label: const Text('Revoke Current QR'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
