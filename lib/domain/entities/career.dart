int _ci(Map<String, dynamic> j, String k, [int fallback = 0]) => (j[k] as num?)?.round() ?? fallback;

/// NetWork. uygulamasındaki bir iş başvurusu.
class JobApplication {
  JobApplication({
    required this.id,
    required this.jobId,
    required this.day,
    required this.decisionDay,
    this.status = 'pending',
    this.note = '',
  });

  final String id;
  final String jobId;
  final int day;
  final int decisionDay;

  /// `pending`, `accepted`, `rejected`, `withdrawn`.
  String status;
  String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'jobId': jobId,
        'day': day,
        'decisionDay': decisionDay,
        'status': status,
        'note': note,
      };

  factory JobApplication.fromJson(Map<String, dynamic> j) => JobApplication(
        id: j['id'] as String,
        jobId: j['jobId'] as String,
        day: _ci(j, 'day'),
        decisionDay: _ci(j, 'decisionDay'),
        status: j['status'] as String? ?? 'pending',
        note: j['note'] as String? ?? '',
      );
}

/// Oyuncunun çalışma geçmişindeki bir iş kaydı.
class WorkHistoryEntry {
  WorkHistoryEntry({
    required this.id,
    required this.jobId,
    required this.title,
    required this.employer,
    required this.startDay,
    this.endDay = 0,
    this.active = true,
  });

  final String id;
  final String jobId;
  final String title;
  final String employer;
  final int startDay;
  int endDay;
  bool active;

  Map<String, dynamic> toJson() => {
        'id': id,
        'jobId': jobId,
        'title': title,
        'employer': employer,
        'startDay': startDay,
        'endDay': endDay,
        'active': active,
      };

  factory WorkHistoryEntry.fromJson(Map<String, dynamic> j) => WorkHistoryEntry(
        id: j['id'] as String,
        jobId: j['jobId'] as String,
        title: j['title'] as String? ?? '',
        employer: j['employer'] as String? ?? '',
        startDay: _ci(j, 'startDay'),
        endDay: _ci(j, 'endDay'),
        active: j['active'] as bool? ?? false,
      );
}

/// NetWork. profili, başvurular, çalışma hayatı ve maaş hesabı.
class CareerState {
  CareerState({
    this.fullName = 'Patron',
    this.headline = '',
    this.about = '',
    this.education = '',
    Map<String, int>? skills,
    this.experienceDays = 0,
    this.employedJobId,
    this.employedSinceDay = 0,
    this.salaryBankId,
    this.shiftsWorked = 0,
    this.totalEarnedKurus = 0,
    List<JobApplication>? applications,
    List<WorkHistoryEntry>? history,
  })  : skills = skills ?? {},
        applications = applications ?? [],
        history = history ?? [];

  factory CareerState.initial() => CareerState();

  String fullName;
  String headline;
  String about;
  String education;
  Map<String, int> skills;
  int experienceDays;

  /// Aktif çalışılan işin ilan kimliği; null ise işsiz.
  String? employedJobId;
  int employedSinceDay;

  /// Maaşın yatacağı banka (vadesiz hesabı açık olmalı).
  String? salaryBankId;
  int shiftsWorked;
  int totalEarnedKurus;

  List<JobApplication> applications;
  List<WorkHistoryEntry> history;

  bool get employed => employedJobId != null;
  int skillOf(String key) => skills[key] ?? 0;

  Map<String, dynamic> toJson() => {
        'fullName': fullName,
        'headline': headline,
        'about': about,
        'education': education,
        'skills': skills,
        'experienceDays': experienceDays,
        'employedJobId': employedJobId,
        'employedSinceDay': employedSinceDay,
        'salaryBankId': salaryBankId,
        'shiftsWorked': shiftsWorked,
        'totalEarnedKurus': totalEarnedKurus,
        'applications': applications.map((e) => e.toJson()).toList(),
        'history': history.map((e) => e.toJson()).toList(),
      };

  factory CareerState.fromJson(Map<String, dynamic>? j) {
    if (j == null) return CareerState.initial();
    return CareerState(
      fullName: j['fullName'] as String? ?? 'Patron',
      headline: j['headline'] as String? ?? '',
      about: j['about'] as String? ?? '',
      education: j['education'] as String? ?? '',
      skills: ((j['skills'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).round())),
      experienceDays: _ci(j, 'experienceDays'),
      employedJobId: j['employedJobId'] as String?,
      employedSinceDay: _ci(j, 'employedSinceDay'),
      salaryBankId: j['salaryBankId'] as String?,
      shiftsWorked: _ci(j, 'shiftsWorked'),
      totalEarnedKurus: _ci(j, 'totalEarnedKurus'),
      applications: ((j['applications'] as List?) ?? const [])
          .map((e) => JobApplication.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      history: ((j['history'] as List?) ?? const [])
          .map((e) => WorkHistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
