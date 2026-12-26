import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/doctor_providers.dart';

class StaffManagementScreen extends ConsumerWidget {
  const StaffManagementScreen({super.key});

  Future<void> _showAddStaffDialog(
    BuildContext context,
    WidgetRef ref,
    String clinicId,
  ) async {
    final result = await showDialog<({String mobile, ClinicRole role})>(
      context: context,
      builder: (_) => const _AddStaffDialog(),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(doctorClinicRepositoryProvider).addClinicStaffByMobile(
            clinicId: clinicId,
            mobileNumber: result.mobile,
            role: result.role,
          );
      ref.invalidate(clinicStaffProvider(clinicId));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${result.role.label} added to clinic.'),
          backgroundColor: CareSevaColors.success,
        ),
      );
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

  Future<void> _removeStaff(
    BuildContext context,
    WidgetRef ref,
    String clinicId,
    ClinicStaffMember member,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove staff member?'),
        content: Text(
          '${member.fullName} (${member.role.label}) will lose access to this clinic immediately.',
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      await ref.read(doctorClinicRepositoryProvider).removeClinicStaff(
            clinicId: clinicId,
            userId: member.userId,
          );
      ref.invalidate(clinicStaffProvider(clinicId));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff access removed.')),
      );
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
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Clinic Staff')),
        body: const EmptyStateView(
          icon: Icons.badge_outlined,
          title: 'No Clinic Selected',
          message: 'Create a clinic before managing staff roles.',
        ),
      );
    }

    final staffAsync = ref.watch(clinicStaffProvider(clinic.id));

    return Scaffold(
      appBar: AppBar(title: const Text('Clinic Staff & Roles')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddStaffDialog(context, ref, clinic.id),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Staff'),
      ),
      body: staffAsync.when(
        loading: () => const DashboardSkeleton(),
        error: (e, _) => ErrorStateView(
          message: CareSevaErrorMapper.friendlyMessage(e),
          onRetry: () => ref.invalidate(clinicStaffProvider(clinic.id)),
        ),
        data: (members) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CareSevaColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Owners manage settings and staff. Doctors operate the live queue. Receptionists register walk-ins and manage waiting tickets.',
                style: TextStyle(
                  fontSize: 12.8,
                  color: CareSevaColors.primaryDark,
                ),
              ),
            ),
            const SizedBox(height: 16),
            for (final m in members)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: CareSevaTheme.elevatedCard(radius: 14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: CareSevaColors.surfaceMuted,
                        child: Text(
                          m.fullName.isNotEmpty
                              ? m.fullName[0].toUpperCase()
                              : 'S',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: CareSevaColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.fullName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${m.role.label} • ${m.mobileNumber}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      if (m.role != ClinicRole.owner)
                        IconButton(
                          tooltip: 'Remove access',
                          icon: const Icon(
                            Icons.person_remove_outlined,
                            color: CareSevaColors.error,
                          ),
                          onPressed: () =>
                              _removeStaff(context, ref, clinic.id, m),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddStaffDialog extends StatefulWidget {
  const _AddStaffDialog();

  @override
  State<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends State<_AddStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _mobileCtrl = TextEditingController();
  ClinicRole _role = ClinicRole.receptionist;

  @override
  void dispose() {
    _mobileCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Clinic Staff'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'The staff member must sign in once on CareSeva before adding them.',
              style: TextStyle(fontSize: 12.5, color: CareSevaColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              validator: CareSevaValidators.indianMobile,
              decoration: const InputDecoration(
                labelText: 'Mobile Number',
                prefixText: '+91 ',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ClinicRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: const [
                DropdownMenuItem(
                  value: ClinicRole.receptionist,
                  child: Text('Receptionist'),
                ),
                DropdownMenuItem(
                  value: ClinicRole.doctor,
                  child: Text('Doctor'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _role = v);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.pop(
              context,
              (mobile: _mobileCtrl.text.trim(), role: _role),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
