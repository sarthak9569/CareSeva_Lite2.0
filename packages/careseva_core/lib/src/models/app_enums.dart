enum ClinicRole {
  owner('owner', 'Owner'),
  doctor('doctor', 'Doctor'),
  receptionist('receptionist', 'Receptionist'),
  patient('patient', 'Patient'),
  platformAdmin('platform_admin', 'Platform Admin');

  const ClinicRole(this.value, this.label);
  final String value;
  final String label;

  bool get canManageSettings => this == owner;
  bool get canManageStaff => this == owner;
  bool get canOperateQueue => this == owner || this == doctor;
  bool get canToggleClinicStatus => this == owner || this == doctor;
  bool get canRegisterWalkIn =>
      this == owner || this == doctor || this == receptionist;
  bool get canManageTickets =>
      this == owner || this == doctor || this == receptionist;

  static ClinicRole fromString(String? raw) => switch (raw?.toLowerCase()) {
        'owner' => ClinicRole.owner,
        'doctor' => ClinicRole.doctor,
        'receptionist' => ClinicRole.receptionist,
        'platform_admin' => ClinicRole.platformAdmin,
        _ => ClinicRole.patient,
      };
}

enum UserRole {
  doctor('doctor'),
  patient('patient'),
  receptionist('receptionist'),
  platformAdmin('platform_admin');

  const UserRole(this.value);
  final String value;

  static UserRole fromString(String raw) => switch (raw.toLowerCase()) {
        'doctor' => UserRole.doctor,
        'receptionist' => UserRole.receptionist,
        'platform_admin' => UserRole.platformAdmin,
        _ => UserRole.patient,
      };
}

enum BookingSource {
  online('online', 'Online Booking'),
  walkIn('walk_in', 'Walk-in Registration');

  const BookingSource(this.value, this.label);
  final String value;
  final String label;

  bool get isWalkIn => this == walkIn;

  static BookingSource fromString(String? raw) => switch (raw?.toLowerCase()) {
        'walk_in' => BookingSource.walkIn,
        _ => BookingSource.online,
      };
}

enum AppointmentStatus {
  waiting('waiting', 'Waiting'),
  consulting('consulting', 'Consulting'),
  completed('completed', 'Completed'),
  skipped('skipped', 'Skipped'),
  cancelled('cancelled', 'Cancelled');

  const AppointmentStatus(this.value, this.label);
  final String value;
  final String label;

  bool get isActive =>
      this == waiting || this == consulting || this == skipped;

  static AppointmentStatus fromString(String raw) =>
      switch (raw.toLowerCase()) {
        'consulting' => AppointmentStatus.consulting,
        'completed' => AppointmentStatus.completed,
        'skipped' => AppointmentStatus.skipped,
        'cancelled' => AppointmentStatus.cancelled,
        _ => AppointmentStatus.waiting,
      };
}

enum LiveSyncState {
  connecting,
  live,
  reconnecting,
  offline,
}

enum WorkingDay {
  mon('mon', 'Mon'),
  tue('tue', 'Tue'),
  wed('wed', 'Wed'),
  thu('thu', 'Thu'),
  fri('fri', 'Fri'),
  sat('sat', 'Sat'),
  sun('sun', 'Sun');

  const WorkingDay(this.code, this.shortLabel);
  final String code;
  final String shortLabel;

  static const List<WorkingDay> defaultClinicDays = [
    mon,
    tue,
    wed,
    thu,
    fri,
    sat,
  ];
}
