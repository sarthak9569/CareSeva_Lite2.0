import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';

class EnterClinicIdScreen extends ConsumerStatefulWidget {
  const EnterClinicIdScreen({this.initialCode, super.key});

  final String? initialCode;

  @override
  ConsumerState<EnterClinicIdScreen> createState() =>
      _EnterClinicIdScreenState();
}

class _EnterClinicIdScreenState extends ConsumerState<EnterClinicIdScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  bool _isSearching = false;
  bool _isJoining = false;
  String? _error;
  ClinicLookupResult? _found;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _codeCtrl.text = widget.initialCode!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSearching = true;
      _error = null;
      _found = null;
    });
    try {
      final result = await ref
          .read(patientClinicRepositoryProvider)
          .lookupClinicByCode(_codeCtrl.text);
      if (!mounted) return;
      setState(() => _found = result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = CareSevaErrorMapper.friendlyMessage(e));
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _enterSanctuary(ClinicInfo clinic) async {
    setState(() => _isJoining = true);
    try {
      final sanctuary = await ref
          .read(patientClinicRepositoryProvider)
          .joinClinic(clinic.clinicCode);
      ref.invalidate(joinedClinicsProvider);
      if (!mounted) return;
      context.go('/sanctuary/${sanctuary.clinic.id}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter Clinic ID')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connect to your doctor’s clinic',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Ask your clinic or check your WhatsApp message for the unique Clinic ID.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  validator: CareSevaValidators.clinicCode,
                  onFieldSubmitted: (_) => _lookup(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Clinic ID',
                    hintText: 'CS-7K4M92',
                    prefixIcon: Icon(Icons.tag_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                PrimaryActionButton(
                  label: 'Find Clinic',
                  icon: Icons.search_rounded,
                  isLoading: _isSearching,
                  onPressed: _lookup,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.errorSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: CareSevaColors.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: CareSevaColors.error,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_found != null) ...[
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: CareSevaTheme.elevatedCard(
                      borderColor: CareSevaColors.secondary.withAlpha(110),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _found!.clinic.clinicName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            StatusBadge.clinicState(
                              isOpen: _found!.clinic.isOpen,
                              isPaused: _found!.clinic.isQueuePaused,
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${_found!.clinic.doctorDisplayName} • ${_found!.clinic.specialization}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: CareSevaColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _found!.clinic.fullAddress,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Now: ${CareSevaFormatters.tokenNumber(_found!.currentQueueNumber)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: CareSevaColors.primary,
                                ),
                              ),
                            ),
                            Text(
                              '${_found!.waitingCount} waiting',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: CareSevaColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        PrimaryActionButton(
                          label: 'Enter Clinical Sanctuary',
                          icon: Icons.arrow_forward_rounded,
                          isLoading: _isJoining,
                          onPressed: () => _enterSanctuary(_found!.clinic),
                        ),
                      ],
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
