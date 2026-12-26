import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';

class ClinicProfileScreen extends ConsumerWidget {
  const ClinicProfileScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will need to verify your mobile number via OTP to sign back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(doctorAuthRepositoryProvider).signOut();
    ref.read(selectedClinicIdOverrideProvider.notifier).state = null;
    ref.invalidate(doctorAccountProvider);
  }

  Future<void> _showLegalLink(
    BuildContext context,
    String title,
    String url,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(url),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'Your personal profile and clinic staff memberships will be permanently anonymized/removed. Close any open clinics first.',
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
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(doctorClinicRepositoryProvider).deleteMyAccount();
      await ref.read(doctorAuthRepositoryProvider).signOut();
      ref.read(selectedClinicIdOverrideProvider.notifier).state = null;
      ref.invalidate(doctorAccountProvider);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(doctorAccountProvider).valueOrNull;
    final clinic = ref.watch(activeClinicProvider);

    if (clinic == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Clinic Profile')),
        body: EmptyStateView(
          icon: Icons.local_hospital_outlined,
          title: 'No Clinic Set Up',
          message: 'Create your digital clinic to start managing patients.',
          actionLabel: 'Create Clinic',
          onAction: () => context.push('/clinic/create'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Clinic Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: CareSevaTheme.elevatedCard(),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: CareSevaColors.primarySoft,
                  backgroundImage: (account?.doctor?.profileImage != null &&
                          account!.doctor!.profileImage!.isNotEmpty)
                      ? NetworkImage(account.doctor!.profileImage!)
                      : null,
                  child: (account?.doctor?.profileImage == null ||
                          account!.doctor!.profileImage!.isEmpty)
                      ? const Icon(
                          Icons.person_rounded,
                          size: 30,
                          color: CareSevaColors.primary,
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clinic.clinicName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        account?.profile?.fullName ?? clinic.doctorDisplayName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: CareSevaColors.textPrimary,
                            ),
                      ),
                      Text(
                        clinic.specialization,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                StatusBadge.clinicState(
                  isOpen: clinic.isOpen,
                  isPaused: clinic.isQueuePaused,
                  compact: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: CareSevaTheme.elevatedCard(),
            child: Column(
              children: [
                _DetailRow(Icons.tag_rounded, 'Clinic ID', clinic.clinicCode),
                const Divider(height: 20),
                _DetailRow(
                  Icons.location_on_outlined,
                  'Address',
                  clinic.fullAddress,
                ),
                const Divider(height: 20),
                _DetailRow(
                  Icons.schedule_rounded,
                  'Hours',
                  '${CareSevaFormatters.sqlTimeToReadable(clinic.consultationStartTime)} – '
                      '${CareSevaFormatters.sqlTimeToReadable(clinic.consultationEndTime)} '
                      '(${CareSevaFormatters.workingDaysSummary(clinic.workingDays)})',
                ),
                const Divider(height: 20),
                _DetailRow(
                  Icons.timer_outlined,
                  'Avg. Consultation',
                  '${clinic.averageConsultationDuration} mins per patient',
                ),
                const Divider(height: 20),
                _DetailRow(
                  Icons.groups_outlined,
                  'Daily Capacity',
                  '${clinic.dailyPatientCapacity} patients max',
                ),
                const Divider(height: 20),
                _DetailRow(
                  Icons.call_outlined,
                  'Clinic Contact',
                  clinic.contactNumber,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (account != null && account.clinics.length > 1) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: CareSevaTheme.elevatedCard(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Switch Active Clinic (${account.clinics.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  for (final c in account.clinics)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        c.id == clinic.id
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: c.id == clinic.id
                            ? CareSevaColors.primary
                            : CareSevaColors.textTertiary,
                      ),
                      title: Text(
                        c.clinicName,
                        style: TextStyle(
                          fontWeight: c.id == clinic.id
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text('ID: ${c.clinicCode} • ${c.city}'),
                      onTap: () {
                        ref
                            .read(selectedClinicIdOverrideProvider.notifier)
                            .state = c.id;
                        ref.invalidate(doctorDashboardProvider(c.id));
                        ref.invalidate(doctorQueueListProvider(c.id));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Switched to ${c.clinicName} (${c.clinicCode})',
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Container(
            decoration: CareSevaTheme.elevatedCard(),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.qr_code_2_rounded,
                    color: CareSevaColors.primary,
                  ),
                  title: const Text('Clinic QR Code & Share Link'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/clinic/qr'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.tune_rounded,
                    color: CareSevaColors.primary,
                  ),
                  title: const Text('Clinic Settings & Hours'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/clinic/settings'),
                ),
                if (clinic.myRole == null ||
                    clinic.myRole!.canManageStaff) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.badge_outlined,
                      color: CareSevaColors.primary,
                    ),
                    title: const Text('Clinic Staff & Roles'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/clinic/staff'),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.privacy_tip_outlined,
                    color: CareSevaColors.secondary,
                  ),
                  title: const Text('Privacy Policy'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showLegalLink(
                    context,
                    'Privacy Policy',
                    SupabaseConfig.privacyPolicyUrl,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.description_outlined,
                    color: CareSevaColors.secondary,
                  ),
                  title: const Text('Terms of Service'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showLegalLink(
                    context,
                    'Terms of Service',
                    SupabaseConfig.termsOfServiceUrl,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: CareSevaColors.error,
                  ),
                  title: const Text(
                    'Delete Account',
                    style: TextStyle(color: CareSevaColors.error),
                  ),
                  onTap: () => _confirmDeleteAccount(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.person_outline_rounded,
                    color: CareSevaColors.primary,
                  ),
                  title: const Text('Edit Doctor Profile'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/profile-edit'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.logout_rounded,
                    color: CareSevaColors.error,
                  ),
                  title: const Text(
                    'Sign Out',
                    style: TextStyle(
                      color: CareSevaColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => _confirmSignOut(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: CareSevaColors.secondary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: CareSevaColors.textTertiary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: CareSevaColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
