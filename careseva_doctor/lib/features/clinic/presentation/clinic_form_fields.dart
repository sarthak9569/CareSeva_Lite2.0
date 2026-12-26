import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';

class ClinicFormData {
  const ClinicFormData({
    required this.clinicName,
    required this.doctorDisplayName,
    required this.specialization,
    required this.clinicAddress,
    required this.city,
    required this.state,
    required this.pincode,
    required this.contactNumber,
    required this.startTime,
    required this.endTime,
    required this.workingDays,
    required this.averageConsultationDuration,
    required this.dailyPatientCapacity,
  });

  final String clinicName;
  final String doctorDisplayName;
  final String specialization;
  final String clinicAddress;
  final String city;
  final String state;
  final String pincode;
  final String contactNumber;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final List<String> workingDays;
  final int averageConsultationDuration;
  final int dailyPatientCapacity;
}

class ClinicFormWidget extends StatefulWidget {
  const ClinicFormWidget({
    required this.submitLabel,
    required this.isSubmitting,
    required this.onSubmit,
    this.initialClinic,
    this.defaultDoctorName = '',
    this.defaultSpecialization = '',
    this.defaultPhone = '',
    super.key,
  });

  final String submitLabel;
  final bool isSubmitting;
  final Future<void> Function(ClinicFormData data) onSubmit;
  final ClinicInfo? initialClinic;
  final String defaultDoctorName;
  final String defaultSpecialization;
  final String defaultPhone;

  @override
  State<ClinicFormWidget> createState() => _ClinicFormWidgetState();
}

class _ClinicFormWidgetState extends State<ClinicFormWidget> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _clinicNameCtrl;
  late final TextEditingController _doctorNameCtrl;
  late final TextEditingController _specCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _pincodeCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _durationCtrl;
  late final TextEditingController _capacityCtrl;

  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late Set<String> _workingDays;

  @override
  void initState() {
    super.initState();
    final c = widget.initialClinic;
    _clinicNameCtrl = TextEditingController(text: c?.clinicName ?? '');
    _doctorNameCtrl = TextEditingController(
      text: c?.doctorDisplayName ?? widget.defaultDoctorName,
    );
    _specCtrl = TextEditingController(
      text: c?.specialization ?? widget.defaultSpecialization,
    );
    _addressCtrl = TextEditingController(text: c?.clinicAddress ?? '');
    _cityCtrl = TextEditingController(text: c?.city ?? '');
    _stateCtrl = TextEditingController(text: c?.state ?? '');
    _pincodeCtrl = TextEditingController(text: c?.pincode ?? '');
    _contactCtrl = TextEditingController(
      text: c?.contactNumber ?? widget.defaultPhone,
    );
    _durationCtrl = TextEditingController(
      text: (c?.averageConsultationDuration ?? 10).toString(),
    );
    _capacityCtrl = TextEditingController(
      text: (c?.dailyPatientCapacity ?? 40).toString(),
    );
    _startTime = c != null
        ? CareSevaFormatters.sqlToTimeOfDay(c.consultationStartTime)
        : const TimeOfDay(hour: 9, minute: 0);
    _endTime = c != null
        ? CareSevaFormatters.sqlToTimeOfDay(c.consultationEndTime)
        : const TimeOfDay(hour: 18, minute: 0);
    _workingDays = (c?.workingDays ??
            WorkingDay.defaultClinicDays.map((d) => d.code).toList())
        .toSet();
  }

  @override
  void dispose() {
    _clinicNameCtrl.dispose();
    _doctorNameCtrl.dispose();
    _specCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    _contactCtrl.dispose();
    _durationCtrl.dispose();
    _capacityCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final startMinutes = _startTime.hour * 60 + _startTime.minute;
    final endMinutes = _endTime.hour * 60 + _endTime.minute;
    if (endMinutes <= startMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Closing time must be after opening time.'),
          backgroundColor: CareSevaColors.error,
        ),
      );
      return;
    }

    if (_workingDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one working day.'),
          backgroundColor: CareSevaColors.error,
        ),
      );
      return;
    }

    await widget.onSubmit(
      ClinicFormData(
        clinicName: _clinicNameCtrl.text.trim(),
        doctorDisplayName: _doctorNameCtrl.text.trim(),
        specialization: _specCtrl.text.trim(),
        clinicAddress: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        state: _stateCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
        contactNumber: _contactCtrl.text.trim(),
        startTime: _startTime,
        endTime: _endTime,
        workingDays: _workingDays.toList(),
        averageConsultationDuration: int.parse(_durationCtrl.text.trim()),
        dailyPatientCapacity: int.parse(_capacityCtrl.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('Basic Details'),
          TextFormField(
            controller: _clinicNameCtrl,
            validator: (v) =>
                CareSevaValidators.requiredText(v, label: 'Clinic name'),
            decoration: const InputDecoration(
              labelText: 'Clinic Name *',
              hintText: 'Sunrise Family Clinic',
              prefixIcon: Icon(Icons.local_hospital_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _doctorNameCtrl,
            validator: CareSevaValidators.fullName,
            decoration: const InputDecoration(
              labelText: 'Doctor Name *',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _specCtrl,
            validator: (v) =>
                CareSevaValidators.requiredText(v, label: 'Specialization'),
            decoration: const InputDecoration(
              labelText: 'Medical Specialization *',
              prefixIcon: Icon(Icons.medical_services_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            validator: CareSevaValidators.indianMobile,
            decoration: const InputDecoration(
              labelText: 'Clinic Contact Number *',
              prefixIcon: Icon(Icons.call_outlined),
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Address'),
          TextFormField(
            controller: _addressCtrl,
            maxLines: 2,
            validator: (v) =>
                CareSevaValidators.requiredText(v, label: 'Clinic address'),
            decoration: const InputDecoration(
              labelText: 'Clinic Street Address *',
              hintText: '14 MG Road, Near Metro Station',
              prefixIcon: Icon(Icons.location_on_outlined),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cityCtrl,
                  validator: (v) =>
                      CareSevaValidators.requiredText(v, label: 'City'),
                  decoration: const InputDecoration(labelText: 'City *'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _stateCtrl,
                  validator: (v) =>
                      CareSevaValidators.requiredText(v, label: 'State'),
                  decoration: const InputDecoration(labelText: 'State *'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _pincodeCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            validator: CareSevaValidators.pincode,
            decoration: const InputDecoration(
              labelText: 'Pincode *',
              counterText: '',
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Consultation Hours & Queue'),
          Row(
            children: [
              Expanded(
                child: _TimePickerTile(
                  label: 'Opens At',
                  time: _startTime,
                  onTap: () => _pickTime(true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TimePickerTile(
                  label: 'Closes At',
                  time: _endTime,
                  onTap: () => _pickTime(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Working Days',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: WorkingDay.values.map((day) {
              final selected = _workingDays.contains(day.code);
              return FilterChip(
                label: Text(day.shortLabel),
                selected: selected,
                selectedColor: CareSevaColors.primarySoft,
                checkmarkColor: CareSevaColors.primary,
                onSelected: (value) {
                  setState(() {
                    if (value) {
                      _workingDays.add(day.code);
                    } else {
                      _workingDays.remove(day.code);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _durationCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => CareSevaValidators.positiveInt(
                    v,
                    min: 1,
                    max: 120,
                    label: 'Duration',
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Avg. Consult (min) *',
                    helperText: 'Used for wait estimates',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _capacityCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => CareSevaValidators.positiveInt(
                    v,
                    min: 1,
                    max: 500,
                    label: 'Capacity',
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Max Patients / Day *',
                    helperText: 'Daily booking cap',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          PrimaryActionButton(
            label: widget.submitLabel,
            isLoading: widget.isSubmitting,
            onPressed: _submit,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: CareSevaColors.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _TimePickerTile extends StatelessWidget {
  const _TimePickerTile({
    required this.label,
    required this.time,
    required this.onTap,
  });

  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(CareSevaTheme.radiusMd),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: CareSevaColors.surface,
          borderRadius: BorderRadius.circular(CareSevaTheme.radiusMd),
          border: Border.all(color: CareSevaColors.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.schedule_rounded,
              size: 18,
              color: CareSevaColors.primary,
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: CareSevaColors.textTertiary,
                  ),
                ),
                Text(
                  time.format(context),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: CareSevaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
