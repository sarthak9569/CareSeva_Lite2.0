import 'app_enums.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.mobileNumber,
    required this.role,
    this.email,
    this.gender,
    this.dateOfBirth,
    this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String mobileNumber;
  final UserRole role;
  final String? email;
  final String? gender;
  final DateTime? dateOfBirth;
  final String? avatarUrl;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      fullName: (json['full_name'] as String?) ?? '',
      mobileNumber: (json['mobile_number'] as String?) ?? '',
      role: UserRole.fromString((json['role'] as String?) ?? 'patient'),
      email: json['email'] as String?,
      gender: json['gender'] as String?,
      dateOfBirth: json['date_of_birth'] != null
          ? DateTime.tryParse(json['date_of_birth'] as String)
          : null,
      avatarUrl: json['avatar_url'] as String?,
    );
  }
}

class DoctorProfile {
  const DoctorProfile({
    required this.id,
    required this.userId,
    required this.specialization,
    this.qualification,
    this.registrationNumber,
    this.profileImage,
    this.bio,
  });

  final String id;
  final String userId;
  final String specialization;
  final String? qualification;
  final String? registrationNumber;
  final String? profileImage;
  final String? bio;

  factory DoctorProfile.fromJson(Map<String, dynamic> json) {
    return DoctorProfile(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      specialization: (json['specialization'] as String?) ?? '',
      qualification: json['qualification'] as String?,
      registrationNumber: json['registration_number'] as String?,
      profileImage: json['profile_image'] as String?,
      bio: json['bio'] as String?,
    );
  }
}

class ClinicInfo {
  const ClinicInfo({
    required this.id,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorDisplayName,
    required this.specialization,
    required this.clinicAddress,
    required this.city,
    required this.state,
    required this.pincode,
    required this.contactNumber,
    required this.consultationStartTime,
    required this.consultationEndTime,
    required this.workingDays,
    required this.averageConsultationDuration,
    required this.dailyPatientCapacity,
    required this.isOpen,
    required this.isQueuePaused,
    required this.isAcceptingBookings,
    required this.shareUrl,
    this.qualification,
    this.doctorProfileImage,
    this.timezone = 'Asia/Kolkata',
    this.myRole,
  });

  final String id;
  final String clinicName;
  final String clinicCode;
  final String doctorDisplayName;
  final String specialization;
  final String? qualification;
  final String? doctorProfileImage;
  final String clinicAddress;
  final String city;
  final String state;
  final String pincode;
  final String contactNumber;
  final String consultationStartTime;
  final String consultationEndTime;
  final List<String> workingDays;
  final int averageConsultationDuration;
  final int dailyPatientCapacity;
  final bool isOpen;
  final bool isQueuePaused;
  final bool isAcceptingBookings;
  final String timezone;
  final String shareUrl;
  final ClinicRole? myRole;

  String get shortLocation => '$city, $state';

  String get fullAddress => '$clinicAddress, $city, $state - $pincode';

  factory ClinicInfo.fromJson(Map<String, dynamic> json) {
    final daysRaw = json['working_days'];
    final days = daysRaw is List
        ? daysRaw.map((e) => e.toString()).toList()
        : WorkingDay.defaultClinicDays.map((d) => d.code).toList();

    return ClinicInfo(
      id: json['id'] as String,
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorDisplayName: (json['doctor_display_name'] as String?) ?? '',
      specialization: (json['specialization'] as String?) ?? '',
      qualification: json['qualification'] as String?,
      doctorProfileImage: json['doctor_profile_image'] as String?,
      clinicAddress: (json['clinic_address'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      state: (json['state'] as String?) ?? '',
      pincode: (json['pincode'] as String?) ?? '',
      contactNumber: (json['contact_number'] as String?) ?? '',
      consultationStartTime:
          (json['consultation_start_time'] as String?) ?? '09:00:00',
      consultationEndTime:
          (json['consultation_end_time'] as String?) ?? '18:00:00',
      workingDays: days,
      averageConsultationDuration:
          (json['average_consultation_duration'] as num?)?.toInt() ?? 10,
      dailyPatientCapacity:
          (json['daily_patient_capacity'] as num?)?.toInt() ?? 40,
      isOpen: (json['is_open'] as bool?) ?? false,
      isQueuePaused: (json['is_queue_paused'] as bool?) ?? false,
      isAcceptingBookings: (json['is_accepting_bookings'] as bool?) ?? true,
      timezone: (json['timezone'] as String?) ?? 'Asia/Kolkata',
      shareUrl: (json['share_url'] as String?) ?? '',
      myRole: json['my_role'] != null
          ? ClinicRole.fromString(json['my_role'] as String?)
          : null,
    );
  }
}

class ClinicLookupResult {
  const ClinicLookupResult({
    required this.clinic,
    required this.currentQueueNumber,
    required this.waitingCount,
    required this.capacityReached,
  });

  final ClinicInfo clinic;
  final int currentQueueNumber;
  final int waitingCount;
  final bool capacityReached;

  factory ClinicLookupResult.fromJson(Map<String, dynamic> json) {
    return ClinicLookupResult(
      clinic: ClinicInfo.fromJson(json),
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      capacityReached: (json['capacity_reached'] as bool?) ?? false,
    );
  }
}

class JoinedClinicSummary {
  const JoinedClinicSummary({
    required this.id,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorDisplayName,
    required this.specialization,
    required this.city,
    required this.isOpen,
    required this.isQueuePaused,
    required this.currentQueueNumber,
    required this.waitingCount,
    this.lastVisitedAt,
  });

  final String id;
  final String clinicName;
  final String clinicCode;
  final String doctorDisplayName;
  final String specialization;
  final String city;
  final bool isOpen;
  final bool isQueuePaused;
  final int currentQueueNumber;
  final int waitingCount;
  final DateTime? lastVisitedAt;

  factory JoinedClinicSummary.fromJson(Map<String, dynamic> json) {
    return JoinedClinicSummary(
      id: json['id'] as String,
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorDisplayName: (json['doctor_display_name'] as String?) ?? '',
      specialization: (json['specialization'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      isOpen: (json['is_open'] as bool?) ?? false,
      isQueuePaused: (json['is_queue_paused'] as bool?) ?? false,
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      lastVisitedAt: json['last_visited_at'] != null
          ? DateTime.tryParse(json['last_visited_at'] as String)
          : null,
    );
  }
}

class SanctuaryQueueSnapshot {
  const SanctuaryQueueSnapshot({
    required this.sessionId,
    required this.sessionDate,
    required this.currentQueueNumber,
    required this.isSomeoneConsulting,
    required this.waitingCount,
    required this.completedCount,
    required this.activeCount,
    required this.capacityReached,
    required this.isOpen,
    required this.isPaused,
    required this.isAcceptingBookings,
    required this.patientsAheadIfBookingNow,
    required this.estimatedWaitMinutes,
    required this.version,
    this.updatedAt,
  });

  final String sessionId;
  final String sessionDate;
  final int currentQueueNumber;
  final bool isSomeoneConsulting;
  final int waitingCount;
  final int completedCount;
  final int activeCount;
  final bool capacityReached;
  final bool isOpen;
  final bool isPaused;
  final bool isAcceptingBookings;
  final int patientsAheadIfBookingNow;
  final int estimatedWaitMinutes;
  final int version;
  final DateTime? updatedAt;

  bool get canBookNow => isOpen && isAcceptingBookings && !capacityReached;

  factory SanctuaryQueueSnapshot.fromJson(Map<String, dynamic> json) {
    return SanctuaryQueueSnapshot(
      sessionId: (json['session_id'] as String?) ?? '',
      sessionDate: (json['session_date'] as String?) ?? '',
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      isSomeoneConsulting: (json['is_someone_consulting'] as bool?) ?? false,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      completedCount: (json['completed_count'] as num?)?.toInt() ?? 0,
      activeCount: (json['active_count'] as num?)?.toInt() ?? 0,
      capacityReached: (json['capacity_reached'] as bool?) ?? false,
      isOpen: (json['is_open'] as bool?) ?? false,
      isPaused: (json['is_paused'] as bool?) ?? false,
      isAcceptingBookings: (json['is_accepting_bookings'] as bool?) ?? true,
      patientsAheadIfBookingNow:
          (json['patients_ahead_if_booking_now'] as num?)?.toInt() ?? 0,
      estimatedWaitMinutes:
          (json['estimated_wait_minutes'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 0,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}

class PatientActiveAppointment {
  const PatientActiveAppointment({
    required this.id,
    required this.queueNumber,
    required this.appointmentDate,
    required this.status,
    required this.patientsAhead,
    required this.estimatedWaitMinutes,
    this.bookingTimestamp,
    this.notes,
  });

  final String id;
  final int queueNumber;
  final String appointmentDate;
  final AppointmentStatus status;
  final int patientsAhead;
  final int estimatedWaitMinutes;
  final DateTime? bookingTimestamp;
  final String? notes;

  factory PatientActiveAppointment.fromJson(Map<String, dynamic> json) {
    return PatientActiveAppointment(
      id: json['id'] as String,
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      appointmentDate: (json['appointment_date'] as String?) ?? '',
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
      patientsAhead: (json['patients_ahead'] as num?)?.toInt() ?? 0,
      estimatedWaitMinutes:
          (json['estimated_wait_minutes'] as num?)?.toInt() ?? 0,
      bookingTimestamp: json['booking_timestamp'] != null
          ? DateTime.tryParse(json['booking_timestamp'] as String)
          : null,
      notes: json['notes'] as String?,
    );
  }
}

class SanctuaryState {
  const SanctuaryState({
    required this.clinic,
    required this.queue,
    this.myAppointment,
  });

  final ClinicInfo clinic;
  final SanctuaryQueueSnapshot queue;
  final PatientActiveAppointment? myAppointment;

  factory SanctuaryState.fromJson(Map<String, dynamic> json) {
    final myApptRaw = json['my_appointment'];
    return SanctuaryState(
      clinic: ClinicInfo.fromJson(
        Map<String, dynamic>.from(json['clinic'] as Map),
      ),
      queue: SanctuaryQueueSnapshot.fromJson(
        Map<String, dynamic>.from(json['queue'] as Map),
      ),
      myAppointment: myApptRaw is Map
          ? PatientActiveAppointment.fromJson(
              Map<String, dynamic>.from(myApptRaw),
            )
          : null,
    );
  }
}

class BookingConfirmation {
  const BookingConfirmation({
    required this.appointmentId,
    required this.clinicId,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorName,
    required this.patientName,
    required this.queueNumber,
    required this.appointmentDate,
    required this.currentQueueNumber,
    required this.patientsAhead,
    required this.estimatedWaitMinutes,
    required this.status,
  });

  final String appointmentId;
  final String clinicId;
  final String clinicName;
  final String clinicCode;
  final String doctorName;
  final String patientName;
  final int queueNumber;
  final String appointmentDate;
  final int currentQueueNumber;
  final int patientsAhead;
  final int estimatedWaitMinutes;
  final AppointmentStatus status;

  factory BookingConfirmation.fromJson(Map<String, dynamic> json) {
    return BookingConfirmation(
      appointmentId: json['appointment_id'] as String,
      clinicId: json['clinic_id'] as String,
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorName: (json['doctor_name'] as String?) ?? '',
      patientName: (json['patient_name'] as String?) ?? '',
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      appointmentDate: (json['appointment_date'] as String?) ?? '',
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      patientsAhead: (json['patients_ahead'] as num?)?.toInt() ?? 0,
      estimatedWaitMinutes:
          (json['estimated_wait_minutes'] as num?)?.toInt() ?? 0,
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
    );
  }
}

class PatientAppointmentRecord {
  const PatientAppointmentRecord({
    required this.id,
    required this.clinicId,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorDisplayName,
    required this.specialization,
    required this.city,
    required this.queueNumber,
    required this.appointmentDate,
    required this.status,
    required this.currentQueueNumber,
    required this.isClinicOpen,
    required this.isQueuePaused,
    required this.averageConsultationDuration,
    required this.patientsAhead,
    this.bookingTimestamp,
    this.notes,
  });

  final String id;
  final String clinicId;
  final String clinicName;
  final String clinicCode;
  final String doctorDisplayName;
  final String specialization;
  final String city;
  final int queueNumber;
  final String appointmentDate;
  final DateTime? bookingTimestamp;
  final AppointmentStatus status;
  final String? notes;
  final int currentQueueNumber;
  final bool isClinicOpen;
  final bool isQueuePaused;
  final int averageConsultationDuration;
  final int patientsAhead;

  int get estimatedWaitMinutes => patientsAhead * averageConsultationDuration;

  factory PatientAppointmentRecord.fromJson(Map<String, dynamic> json) {
    return PatientAppointmentRecord(
      id: json['id'] as String,
      clinicId: json['clinic_id'] as String,
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorDisplayName: (json['doctor_display_name'] as String?) ?? '',
      specialization: (json['specialization'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      appointmentDate: (json['appointment_date'] as String?) ?? '',
      bookingTimestamp: json['booking_timestamp'] != null
          ? DateTime.tryParse(json['booking_timestamp'] as String)
          : null,
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
      notes: json['notes'] as String?,
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      isClinicOpen: (json['is_clinic_open'] as bool?) ?? false,
      isQueuePaused: (json['is_queue_paused'] as bool?) ?? false,
      averageConsultationDuration:
          (json['average_consultation_duration'] as num?)?.toInt() ?? 10,
      patientsAhead: (json['patients_ahead'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoctorQueueEntry {
  const DoctorQueueEntry({
    required this.id,
    required this.queueNumber,
    required this.patientName,
    required this.mobileNumber,
    required this.status,
    this.bookingSource = BookingSource.online,
    this.patientId,
    this.age,
    this.gender,
    this.trackingToken,
    this.hasActiveTrackingToken = false,
    this.trackingTokenExpiresAt,
    this.trackingTokenRevokedAt,
    this.appointmentDate,
    this.bookingTimestamp,
    this.calledAt,
    this.completedAt,
    this.skippedAt,
    this.cancelledAt,
    this.notes,
    this.cancellationReason,
  });

  final String id;
  final int queueNumber;
  final String? patientId;
  final String patientName;
  final String mobileNumber;
  final BookingSource bookingSource;
  final int? age;
  final String? gender;
  final String? trackingToken;
  final bool hasActiveTrackingToken;
  final DateTime? trackingTokenExpiresAt;
  final DateTime? trackingTokenRevokedAt;
  final String? appointmentDate;
  final DateTime? bookingTimestamp;
  final DateTime? calledAt;
  final DateTime? completedAt;
  final DateTime? skippedAt;
  final DateTime? cancelledAt;
  final AppointmentStatus status;
  final String? notes;
  final String? cancellationReason;

  factory DoctorQueueEntry.fromJson(Map<String, dynamic> json) {
    return DoctorQueueEntry(
      id: json['id'] as String,
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      patientId: json['patient_id'] as String?,
      patientName: (json['patient_name'] as String?) ?? 'Patient',
      mobileNumber: (json['mobile_number'] as String?) ?? '',
      bookingSource:
          BookingSource.fromString(json['booking_source'] as String?),
      age: (json['walk_in_age'] as num?)?.toInt(),
      gender: json['walk_in_gender'] as String?,
      trackingToken: json['tracking_token'] as String?,
      hasActiveTrackingToken:
          (json['has_active_tracking_token'] as bool?) ?? false,
      trackingTokenExpiresAt: json['tracking_token_expires_at'] != null
          ? DateTime.tryParse(json['tracking_token_expires_at'] as String)
          : null,
      trackingTokenRevokedAt: json['tracking_token_revoked_at'] != null
          ? DateTime.tryParse(json['tracking_token_revoked_at'] as String)
          : null,
      appointmentDate: json['appointment_date'] as String?,
      bookingTimestamp: json['booking_timestamp'] != null
          ? DateTime.tryParse(json['booking_timestamp'] as String)
          : null,
      calledAt: json['called_at'] != null
          ? DateTime.tryParse(json['called_at'] as String)
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'] as String)
          : null,
      skippedAt: json['skipped_at'] != null
          ? DateTime.tryParse(json['skipped_at'] as String)
          : null,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.tryParse(json['cancelled_at'] as String)
          : null,
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
      notes: json['notes'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
    );
  }
}

class DoctorQueueSessionMeta {
  const DoctorQueueSessionMeta({
    required this.id,
    required this.currentQueueNumber,
    required this.waitingCount,
    required this.completedCount,
    required this.skippedCount,
    required this.cancelledCount,
    required this.isOpen,
    required this.isPaused,
    required this.isAcceptingBookings,
    required this.version,
  });

  final String id;
  final int currentQueueNumber;
  final int waitingCount;
  final int completedCount;
  final int skippedCount;
  final int cancelledCount;
  final bool isOpen;
  final bool isPaused;
  final bool isAcceptingBookings;
  final int version;

  factory DoctorQueueSessionMeta.fromJson(Map<String, dynamic> json) {
    return DoctorQueueSessionMeta(
      id: (json['id'] as String?) ?? '',
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      completedCount: (json['completed_count'] as num?)?.toInt() ?? 0,
      skippedCount: (json['skipped_count'] as num?)?.toInt() ?? 0,
      cancelledCount: (json['cancelled_count'] as num?)?.toInt() ?? 0,
      isOpen: (json['is_clinic_open'] as bool?) ?? false,
      isPaused: (json['is_paused'] as bool?) ?? false,
      isAcceptingBookings: (json['is_accepting_bookings'] as bool?) ?? true,
      version: (json['version'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoctorDashboardData {
  const DoctorDashboardData({
    required this.clinic,
    required this.session,
    required this.sessionDate,
    required this.totalBookingsToday,
    required this.activeBookingsToday,
    required this.completedCount,
    required this.waitingCount,
    required this.skippedCount,
    required this.cancelledCount,
    required this.capacityReached,
    this.myRole = ClinicRole.owner,
    this.currentPatient,
    this.nextPatient,
  });

  final ClinicInfo clinic;
  final DoctorQueueSessionMeta session;
  final ClinicRole myRole;
  final String sessionDate;
  final int totalBookingsToday;
  final int activeBookingsToday;
  final int completedCount;
  final int waitingCount;
  final int skippedCount;
  final int cancelledCount;
  final bool capacityReached;
  final DoctorQueueEntry? currentPatient;
  final DoctorQueueEntry? nextPatient;

  factory DoctorDashboardData.fromJson(Map<String, dynamic> json) {
    return DoctorDashboardData(
      clinic: ClinicInfo.fromJson(
        Map<String, dynamic>.from(json['clinic'] as Map),
      ),
      session: DoctorQueueSessionMeta.fromJson(
        Map<String, dynamic>.from(json['session'] as Map),
      ),
      myRole: ClinicRole.fromString((json['my_role'] as String?) ?? 'owner'),
      sessionDate: (json['session_date'] as String?) ?? '',
      totalBookingsToday: (json['total_bookings_today'] as num?)?.toInt() ?? 0,
      activeBookingsToday:
          (json['active_bookings_today'] as num?)?.toInt() ?? 0,
      completedCount: (json['completed_count'] as num?)?.toInt() ?? 0,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      skippedCount: (json['skipped_count'] as num?)?.toInt() ?? 0,
      cancelledCount: (json['cancelled_count'] as num?)?.toInt() ?? 0,
      capacityReached: (json['capacity_reached'] as bool?) ?? false,
      currentPatient: json['current_patient'] is Map
          ? DoctorQueueEntry.fromJson(
              Map<String, dynamic>.from(json['current_patient'] as Map),
            )
          : null,
      nextPatient: json['next_patient'] is Map
          ? DoctorQueueEntry.fromJson(
              Map<String, dynamic>.from(json['next_patient'] as Map),
            )
          : null,
    );
  }
}

class DoctorQueueListData {
  const DoctorQueueListData({
    required this.session,
    required this.entries,
    this.myRole = ClinicRole.owner,
  });

  final DoctorQueueSessionMeta session;
  final List<DoctorQueueEntry> entries;
  final ClinicRole myRole;

  List<DoctorQueueEntry> get consulting =>
      entries.where((e) => e.status == AppointmentStatus.consulting).toList();
  List<DoctorQueueEntry> get waiting =>
      entries.where((e) => e.status == AppointmentStatus.waiting).toList();
  List<DoctorQueueEntry> get skipped =>
      entries.where((e) => e.status == AppointmentStatus.skipped).toList();
  List<DoctorQueueEntry> get completed =>
      entries.where((e) => e.status == AppointmentStatus.completed).toList();
  List<DoctorQueueEntry> get cancelled =>
      entries.where((e) => e.status == AppointmentStatus.cancelled).toList();

  factory DoctorQueueListData.fromJson(Map<String, dynamic> json) {
    final entriesRaw = json['entries'];
    final list = entriesRaw is List
        ? entriesRaw
            .map(
              (item) => DoctorQueueEntry.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList()
        : <DoctorQueueEntry>[];

    return DoctorQueueListData(
      session: DoctorQueueSessionMeta.fromJson(
        Map<String, dynamic>.from(json['session'] as Map),
      ),
      myRole: ClinicRole.fromString((json['my_role'] as String?) ?? 'owner'),
      entries: list,
    );
  }
}

class ClinicStaffMember {
  const ClinicStaffMember({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.mobileNumber,
    required this.role,
    required this.isActive,
  });

  final String id;
  final String userId;
  final String fullName;
  final String mobileNumber;
  final ClinicRole role;
  final bool isActive;

  factory ClinicStaffMember.fromJson(Map<String, dynamic> json) {
    return ClinicStaffMember(
      id: (json['id'] as String?) ?? '',
      userId: (json['user_id'] as String?) ?? '',
      fullName: (json['full_name'] as String?) ?? '',
      mobileNumber: (json['mobile_number'] as String?) ?? '',
      role: ClinicRole.fromString(json['role'] as String?),
      isActive: (json['is_active'] as bool?) ?? true,
    );
  }
}

class WalkInTicket {
  const WalkInTicket({
    required this.appointmentId,
    required this.clinicId,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorName,
    required this.patientName,
    required this.queueNumber,
    required this.appointmentDate,
    required this.bookingSource,
    required this.status,
    required this.trackingToken,
    required this.trackingUrl,
    this.mobileNumber = '',
    this.age,
    this.gender,
    this.currentQueueNumber = 0,
    this.waitingCount = 0,
  });

  final String appointmentId;
  final String clinicId;
  final String clinicName;
  final String clinicCode;
  final String doctorName;
  final String patientName;
  final String mobileNumber;
  final int? age;
  final String? gender;
  final int queueNumber;
  final String appointmentDate;
  final BookingSource bookingSource;
  final AppointmentStatus status;
  final int currentQueueNumber;
  final int waitingCount;
  final String trackingToken;
  final String trackingUrl;

  factory WalkInTicket.fromJson(Map<String, dynamic> json) {
    return WalkInTicket(
      appointmentId: (json['appointment_id'] as String?) ?? '',
      clinicId: (json['clinic_id'] as String?) ?? '',
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorName: (json['doctor_name'] as String?) ?? '',
      patientName: (json['patient_name'] as String?) ?? '',
      mobileNumber: (json['mobile_number'] as String?) ?? '',
      age: (json['age'] as num?)?.toInt(),
      gender: json['gender'] as String?,
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      appointmentDate: (json['appointment_date'] as String?) ?? '',
      bookingSource:
          BookingSource.fromString(json['booking_source'] as String?),
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      trackingToken: (json['tracking_token'] as String?) ?? '',
      trackingUrl: (json['tracking_url'] as String?) ?? '',
    );
  }
}

class WalkInTrackingState {
  const WalkInTrackingState({
    required this.clinicId,
    required this.clinicName,
    required this.clinicCode,
    required this.doctorName,
    required this.specialization,
    required this.queueNumber,
    required this.appointmentDate,
    required this.bookingSource,
    required this.status,
    required this.currentQueueNumber,
    required this.isSomeoneConsulting,
    required this.waitingCount,
    required this.isClinicOpen,
    required this.isQueuePaused,
    required this.patientsAhead,
    required this.estimatedWaitMinutes,
    required this.trackingToken,
    this.updatedAt,
  });

  final String clinicId;
  final String clinicName;
  final String clinicCode;
  final String doctorName;
  final String specialization;
  final int queueNumber;
  final String appointmentDate;
  final BookingSource bookingSource;
  final AppointmentStatus status;
  final int currentQueueNumber;
  final bool isSomeoneConsulting;
  final int waitingCount;
  final bool isClinicOpen;
  final bool isQueuePaused;
  final int patientsAhead;
  final int estimatedWaitMinutes;
  final String trackingToken;
  final DateTime? updatedAt;

  factory WalkInTrackingState.fromJson(Map<String, dynamic> json) {
    return WalkInTrackingState(
      clinicId: (json['clinic_id'] as String?) ?? '',
      clinicName: (json['clinic_name'] as String?) ?? '',
      clinicCode: (json['clinic_code'] as String?) ?? '',
      doctorName: (json['doctor_name'] as String?) ?? '',
      specialization: (json['specialization'] as String?) ?? '',
      queueNumber: (json['queue_number'] as num?)?.toInt() ?? 0,
      appointmentDate: (json['appointment_date'] as String?) ?? '',
      bookingSource:
          BookingSource.fromString(json['booking_source'] as String?),
      status:
          AppointmentStatus.fromString((json['status'] as String?) ?? 'waiting'),
      currentQueueNumber: (json['current_queue_number'] as num?)?.toInt() ?? 0,
      isSomeoneConsulting: (json['is_someone_consulting'] as bool?) ?? false,
      waitingCount: (json['waiting_count'] as num?)?.toInt() ?? 0,
      isClinicOpen: (json['is_clinic_open'] as bool?) ?? false,
      isQueuePaused: (json['is_queue_paused'] as bool?) ?? false,
      patientsAhead: (json['patients_ahead'] as num?)?.toInt() ?? 0,
      estimatedWaitMinutes:
          (json['estimated_wait_minutes'] as num?)?.toInt() ?? 0,
      trackingToken: (json['tracking_token'] as String?) ?? '',
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }
}
